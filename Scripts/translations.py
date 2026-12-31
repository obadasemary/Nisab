#!/usr/bin/env python3
import argparse
import html
import json
import plistlib
import re
import subprocess
import sys
from collections import namedtuple
from itertools import groupby
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE_LANGUAGE = "en"
SINGLE_FORM_KEYS = {
    "cost.activeDays", "Top %lld by spend", "+%lld more",
    "duration.short.days", "duration.short.hours", "duration.short.minutes", "duration.short.pair",
}
DURATION_KEYS = {"duration.days", "duration.hours", "duration.minutes"}
ARABIC_LETTER = re.compile("[\u0621-\u064a]")
Language = namedtuple(
    "Language", "name forms forms_without_number single_form_keys alert_start is_rtl note", defaults=(None, False, "")
)
LANGUAGES = {
    "ar": Language(
        name="Arabic",
        forms={"zero": 0, "one": 1, "two": 2, "few": 3, "many": 11, "other": 100},
        forms_without_number={"zero", "one", "two"},
        single_form_keys=SINGLE_FORM_KEYS,
        alert_start=ARABIC_LETTER,
        is_rtl=True,
        note="The form for 3 is used from 3 to 10, and the form for 11 from 11 to 99.",
    ),
    "es": Language(
        name="Spanish",
        forms={"one": 1, "many": 1_000_000, "other": 2},
        forms_without_number={"one"},
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="The form for 1000000 is used for whole millions, and the form for 2 for every other number.",
    ),
    "fr": Language(
        name="French",
        forms={"one": 1, "many": 1_000_000, "other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="The form for 1 is also used for 0, the form for 1000000 for whole millions, and the form for 2 for every other number.",
    ),
    "tr": Language(
        name="Turkish",
        forms={"one": 1, "other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="The noun stays singular after a number, so both forms usually read the same.",
    ),
    "de": Language(
        name="German",
        forms={"one": 1, "other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="The form for 2 is used for every number except 1.",
    ),
    "pt-BR": Language(
        name="Brazilian Portuguese",
        forms={"one": 1, "many": 1_000_000, "other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="The form for 1 is also used for 0, the form for 1000000 for whole millions, and the form for 2 for every other number.",
    ),
    "ja": Language(
        name="Japanese",
        forms={"other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="Japanese uses the same form for every number.",
    ),
    "zh-Hans": Language(
        name="Simplified Chinese",
        forms={"other": 2},
        forms_without_number=set(),
        single_form_keys=SINGLE_FORM_KEYS | DURATION_KEYS,
        note="Chinese uses the same form for every number.",
    ),
}
PROJECT = "Nisab.xcodeproj/project.pbxproj"
ALERT_EXTENSION = "NisabNotificationService/Info.plist"
APP_CATALOG = "Nisab/Localizable.xcstrings"
ALERT_KEYS = ("ALERT_TITLE", "ALERT_BODY")
UNTRANSLATED_KEYS = {"CodexBar", "Mac", "Nisab Bridge", "iCloud"}
DIRECTION_CHARACTERS = re.compile("[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]")
PLACEHOLDER = re.compile(r"%(?:%|(?:(\d+)\$)?([-+#0']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDiuUxXoOfFeEgGaAcCsSp]))")
INTEGER = re.compile(r"[diuDU]$")


def catalog_paths():
    listed = subprocess.run(
        ["git", "ls-files", "-z", "*.xcstrings"], cwd=ROOT, check=True, capture_output=True, text=True
    ).stdout
    return [name for name in sorted(listed.split("\0")) if name]


def load(name):
    return json.loads((ROOT / name).read_text(encoding="utf-8"))


def save(name, catalog):
    path = ROOT / name
    ending = "\n" if path.read_text(encoding="utf-8").endswith("\n") else ""
    text = json.dumps(catalog, indent=2, ensure_ascii=False, separators=(",", " : "))
    path.write_text(text + ending, encoding="utf-8")


def key_order():
    return {name: list(load(name)["strings"]) for name in catalog_paths()}


def in_order(strings, order):
    keys = [key for key in order if key in strings]
    for key in sorted(strings.keys() - set(keys)):
        keys.insert(next((index for index, other in enumerate(keys) if other > key), len(keys)), key)
    return {key: strings[key] for key in keys}


def restore_order(orders):
    for name in catalog_paths():
        catalog = load(name)
        save(name, {**catalog, "strings": in_order(catalog["strings"], orders.get(name, []))})
    return 0


def units(localization):
    if "stringUnit" in localization:
        return {None: localization["stringUnit"]}
    plural = localization.get("variations", {}).get("plural", {})
    return {form: entry.get("stringUnit", {}) for form, entry in plural.items()}


def english_text(key, entry):
    values = units(entry.get("localizations", {}).get("en", {}))
    unit = values.get(None) or values.get("other") or {}
    return unit.get("value", key)


def placeholders(text):
    found = set()
    implicit = 0
    for match in PLACEHOLDER.finditer(text):
        if match.group() == "%%":
            continue
        if match.group(1):
            position = int(match.group(1))
        else:
            implicit += 1
            position = implicit
        found.add((position, match.group(2)))
    return found


def has_count(items):
    return any(INTEGER.search(kind) for _, kind in items)


def has_unknown_placeholder(text):
    return "%" in PLACEHOLDER.sub("", text)


def state_problems(unit, allow_unreviewed, where=""):
    state = unit.get("state")
    if state == "translated" or (allow_unreviewed and state == "needs_review"):
        return []
    return [f"{where}state is {state}, not translated"]


def value_problems(key, english, form, unit, language, allow_unreviewed):
    where = f"{form}: " if form else ""
    value = unit.get("value", "")
    if not value.strip():
        return [f"{where}empty {language.name} value"]
    problems = state_problems(unit, allow_unreviewed, where)
    if has_unknown_placeholder(value):
        problems.append(f"{where}contains a % that is not a known placeholder")
    if DIRECTION_CHARACTERS.search(value):
        problems.append(f"{where}contains a direction character")
    if key.startswith("alert.") and language.alert_start and not language.alert_start.match(value):
        problems.append(f"{where}does not start with an {language.name} letter")
    expected, actual = placeholders(english), placeholders(value)
    missing = expected - actual
    if form in language.forms_without_number:
        missing = {item for item in missing if not INTEGER.search(item[1])}
    if missing or actual - expected:
        shown = ", ".join(f"%{position}${kind}" for position, kind in sorted(expected)) or "none"
        problems.append(f"{where}placeholders differ from English ({shown})")
    return problems


def entry_problems(key, entry):
    problems = ["stale key"] if entry.get("extractionState") == "stale" else []
    if key not in ALERT_KEYS and entry.get("shouldTranslate") is False and key not in UNTRANSLATED_KEYS:
        problems.append("may not skip translation")
    if has_unknown_placeholder(english_text(key, entry)):
        problems.append("English contains a % that is not a known placeholder")
    return problems


def key_problems(key, entry, code, allow_unreviewed=False):
    language = LANGUAGES[code]
    localization = entry.get("localizations", {}).get(code)
    if key in ALERT_KEYS:
        unit = units(localization or {}).get(None, {})
        if unit.get("value") != "%@":
            return [f"{language.name} must be exactly %@"]
        return state_problems(unit, allow_unreviewed)
    if entry.get("shouldTranslate") is False:
        return []
    if not localization:
        return [f"no {language.name}"]
    found = units(localization)
    if not found or "substitutions" in localization:
        return [f"{language.name} has a shape this check cannot read"]
    problems = []
    english = english_text(key, entry)
    counts = has_count(placeholders(english)) and len(language.forms) > 1
    if None not in found or (counts and key not in language.single_form_keys):
        missing = [form for form in language.forms if form not in found]
        if missing:
            problems.append("missing plural forms: " + ", ".join(missing))
        unused = [form for form in found if form and form not in language.forms]
        if unused:
            problems.append(f"plural forms {language.name} does not have: " + ", ".join(unused))
    for form, unit in found.items():
        problems += value_problems(key, english, form, unit, language, allow_unreviewed)
    return problems


def catalog_problems(name, catalog, allow_unreviewed=False):
    strings = catalog["strings"]
    required = ALERT_KEYS if name == APP_CATALOG else ()
    found = [(key, "missing key") for key in required if key not in strings]
    for key, entry in strings.items():
        found += [(key, problem) for problem in entry_problems(key, entry)]
        for code in LANGUAGES:
            found += [(key, f"{code}: {problem}") for problem in key_problems(key, entry, code, allow_unreviewed)]
        unknown = set(entry.get("localizations", {})) - {SOURCE_LANGUAGE, *LANGUAGES}
        found += [(key, f"{code} is not in LANGUAGES in Scripts/translations.py") for code in sorted(unknown)]
    return found


def list_problems(name, listed, expected):
    missing, extra = sorted(expected - listed), sorted(listed - expected)
    problems = [f"{name}: missing language {code}" for code in missing]
    return problems + [f"{name}: {code} is not in LANGUAGES in Scripts/translations.py" for code in extra]


def project_problems():
    regions = re.search(r"knownRegions = \((.*?)\);", (ROOT / PROJECT).read_text(encoding="utf-8"), re.DOTALL)
    regions = {region.strip().strip('"') for region in regions.group(1).split(",") if region.strip()} if regions else set()
    extension = plistlib.loads((ROOT / ALERT_EXTENSION).read_bytes()).get("CFBundleLocalizations", [])
    codes = {SOURCE_LANGUAGE, *LANGUAGES}
    return list_problems(PROJECT, regions, codes | {"Base"}) + list_problems(ALERT_EXTENSION, set(extension), codes)


def check(allow_unreviewed):
    names = catalog_paths()
    if APP_CATALOG not in names:
        print(f"{APP_CATALOG}: missing catalog")
        return 1
    problems = project_problems()
    for problem in problems:
        print(problem)
    count = len(problems)
    for name in names:
        for key, problem in catalog_problems(name, load(name), allow_unreviewed):
            print(f"{name}: {key!r}: {problem}")
            count += 1
    print(f"{count} problems" if count else f"All text is complete in {', '.join(language.name for language in LANGUAGES.values())}.", file=sys.stderr)
    return 1 if count else 0


def approve(code):
    count = 0
    for name in catalog_paths():
        catalog = load(name)
        changed = 0
        for entry in catalog["strings"].values():
            for unit in units(entry.get("localizations", {}).get(code, {})).values():
                if unit.get("state") == "needs_review":
                    unit["state"] = "translated"
                    changed += 1
        if changed:
            save(name, catalog)
        count += changed
    print(f"Approved {count} {LANGUAGES[code].name} values")
    return 0


GROUPS = {
    "Setup": "Setup and sample data",
    "Limits": "Limits tab and one provider",
    "Cost": "Cost tab",
    "Alerts": "Alerts tab and the alerts themselves",
    "Settings": "Settings tab",
    "Widgets": "Widgets",
    "Share image": "Share image",
    "Mac helper": "Nisab Bridge on the Mac",
    "Errors": "Errors and old data",
    "VoiceOver only": "Read aloud by VoiceOver, never shown",
    "Other": "Other text",
}
PLACES = {
    "SetupChecklistView.swift": ("Setup", "First screen, before a Mac is connected"),
    "PhoneSetup.swift": ("Setup", "First screen, the hint under the steps"),
    "DemoBar.swift": ("Setup", "Bar at the top while sample data is on"),
    "LimitsView.swift": ("Limits", "Limits tab"),
    "FollowButton.swift": ("Limits", "Top of the Limits tab, starts the Live Activity"),
    "FollowSheet.swift": ("Limits", "Screen for choosing what the Live Activity shows"),
    "SyncNowHeader.swift": ("Limits", "Top of the Limits tab, or Settings for this device's sync"),
    "RemoteRepository.swift": ("Limits", "Top of the Limits tab, when a sync request fails"),
    "WindowLabel.swift": ("Limits", "Beside the bar of a limit"),
    "WindowBarView.swift": ("Limits", "Under the bar of a limit"),
    "CountdownFormatter.swift": ("Limits", "Time left, under the bar of a limit"),
    "DisplayDuration.swift": ("Limits", "Time left, in limits, alerts and widgets"),
    "PaceText.swift": ("Limits", "Pace line on a provider's card"),
    "ProviderCardView.swift": ("Limits", "Card of a provider"),
    "ProviderDetailView.swift": ("Limits", "Provider screen"),
    "QuotaPaceSection.swift": ("Limits", "Provider screen, pace chart"),
    "DetailSectionViews.swift": ("Limits", "Provider screen, credits card"),
    "CreditsCard.swift": ("Limits", "Provider screen, credits card"),
    "ResetCreditCalendarEvent.swift": ("Limits", "Reminder added to the iPhone's calendar"),
    "CostView.swift": ("Cost", "Cost tab"),
    "CostRange.swift": ("Cost", "Period buttons at the top of the Cost tab"),
    "CostPickers.swift": ("Cost", "Buttons at the top of the Cost tab"),
    "CostTabModel.swift": ("Cost", "Cost tab"),
    "CostHeadlineSection.swift": ("Cost", "Cost tab, main chart"),
    "BudgetSection.swift": ("Cost", "Cost tab, monthly budget"),
    "CostSectionViews.swift": ("Cost", "Cost tab, headings of the lists"),
    "TokenHeatmapSection.swift": ("Cost", "Cost tab, grid of days"),
    "ProviderCostDetailModel.swift": ("Cost", "Provider screen, cost part"),
    "ProviderCostSections.swift": ("Cost", "Provider screen, cost part"),
    "AlertsView.swift": ("Alerts", "Alerts tab"),
    "AlertThresholdsSection.swift": ("Alerts", "Alerts tab, choosing which alerts to get"),
    "AlertHistory.swift": ("Alerts", "Alerts tab, under quiet hours"),
    "AlertHistorySection.swift": ("Alerts", "Alerts tab, list of past alerts"),
    "AlertMessageText.swift": ("Alerts", "Notification, and the list of past alerts"),
    "SettingsView.swift": ("Settings", "Settings tab"),
    "CompatibilityText.swift": ("Settings", "Settings tab, CodexBar on the Mac"),
    "NotificationsSection.swift": ("Settings", "Settings tab, notifications"),
    "BudgetField.swift": ("Settings", "Settings tab, typing the budget"),
    "NisabWidgets.swift": ("Widgets", "Adding or editing a widget"),
    "WidgetProviderOption.swift": ("Widgets", "Choosing a provider for a widget"),
    "WidgetFace.swift": ("Widgets", "Home screen widget"),
    "WidgetProviderCard.swift": ("Widgets", "Home screen widget"),
    "WidgetContent.swift": ("Widgets", "Widget with nothing to show"),
    "WidgetCircle.swift": ("Widgets", "Round widget on the Lock Screen"),
    "FollowModel.swift": ("Widgets", "Live Activity on the Lock Screen and in the Dynamic Island"),
    "FollowLockScreenView.swift": ("Widgets", "Live Activity on the Lock Screen and in the Dynamic Island"),
    "StopFollowingIntent.swift": ("Widgets", "Name of the Stop button's action in the Live Activity"),
    "ShareToolbarButton.swift": ("Share image", "Share button"),
    "ShareCardView.swift": ("Share image", "On the image"),
    "ShareSnapshot.swift": ("Share image", "On the image"),
    "ShareRange.swift": ("Share image", "On the image, or its title when sharing"),
    "InfoPlist.xcstrings": ("Share image", "Question from iOS before saving the image"),
    "SetupText.swift": ("Mac helper", "Setup window"),
    "BridgeMenu.swift": ("Mac helper", "Menu bar"),
    "BridgeSettings.swift": ("Mac helper", "Settings window"),
    "BridgeStatus.swift": ("Mac helper", "Menu bar, or the details in the setup and Settings windows"),
    "StatusView.swift": ("Mac helper", "Details in the setup and Settings windows"),
    "BridgeModel.swift": ("Mac helper", "Details in the setup and Settings windows"),
    "BridgeUpdates.swift": ("Mac helper", "Checking for updates"),
    "BridgeUpdateChecker.swift": ("Mac helper", "Checking for updates, under Details"),
    "ProviderErrorText.swift": ("Errors", "Card of a provider that could not be read"),
    "HelperError.swift": ("Errors", "Message at the top of Limits, and in Settings"),
    "SnapshotRepository.swift": ("Errors", "Message at the top of Limits"),
    "CloudRecords.swift": ("Errors", "Message at the top of Limits"),
    "CostFreshness.swift": ("Errors", "Message at the top of the Cost tab"),
    "CostRecords.swift": ("Errors", "Message at the top of the Cost tab"),
    "NisabApp.swift": ("Setup", "Tab bar, or a message when the app opens"),
}
KEY_PLACES = {
    "CodexBar %@: some data isn't readable yet.": ("Errors", "Message at the top of Limits"),
}
Row = namedtuple("Row", "number key group english translation place")


def sources():
    listed = subprocess.run(
        ["git", "ls-files", "-z", "Nisab/*.swift", "NisabBridge/*.swift", "NisabWidgets/*.swift", "Shared/*.swift",
         "Packages/NisabCore/Sources/*.swift"],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout
    return [(name, (ROOT / name).read_text(encoding="utf-8")) for name in sorted(listed.split("\0")) if name]


def key_pattern(key):
    pattern, end = "", 0
    for match in PLACEHOLDER.finditer(key):
        pattern += re.escape(key[end:match.start()]) + ("%" if match.group() == "%%" else r"\\\(.+\)")
        end = match.end()
    return re.compile('(?<!defaultValue: )"' + pattern + re.escape(key[end:]) + '"')


def usages(catalog, key, files):
    pattern = key_pattern(key)
    folder = str(Path(catalog).parent) + "/"
    found = []
    for name, text in files:
        if name.startswith(folder):
            lines = [(number, line) for number, line in enumerate(text.splitlines()) if pattern.search(line)]
            if lines:
                found.append((Path(name).name, lines))
    return found


def is_only_spoken(entry, found):
    lines = [line for _, matches in found for _, line in matches]
    spoken = lines and all(re.search(r"accessibility(?!Hidden)|\.value\(", line) for line in lines)
    return bool(spoken) or "VoiceOver" in entry.get("comment", "")


def placement(catalog, key, entry, files):
    names = list(PLACES)
    every = usages(catalog, key, files)
    found = [item for item in every if item[0] in PLACES]
    found.sort(key=lambda item: names.index(item[0]))
    if not found and Path(catalog).name in PLACES:
        found = [(Path(catalog).name, [(0, "")])]
    group, places, position = "Other", ["Not sorted by screen yet"], (len(names), 0)
    if found:
        group = PLACES[found[0][0]][0]
        places = list(dict.fromkeys(PLACES[name][1] for name, _ in found))
        position = (names.index(found[0][0]), found[0][1][0][0])
    if key in KEY_PLACES:
        group, places = KEY_PLACES[key][0], [KEY_PLACES[key][1]]
    if is_only_spoken(entry, found or every):
        group = "VoiceOver only"
    order = (list(GROUPS).index(group), *position, catalog, key)
    return order, group, "; ".join(places) + "."


def page_rows(code):
    files = sources()
    found = []
    for name in catalog_paths():
        for key, entry in load(name)["strings"].items():
            translation = units(entry.get("localizations", {}).get(code, {}))
            has_text = any(re.search(r"[^\W\d_]", PLACEHOLDER.sub("", unit.get("value", ""))) for unit in translation.values())
            if entry.get("shouldTranslate") is False or not has_text:
                continue
            order, group, place = placement(name, key, entry, files)
            comment = entry.get("comment", "").rstrip(".")
            found.append((order, key, group, english_text(key, entry), translation, f"{place} {comment}." if comment else place))
    return [Row(number, *item[1:]) for number, item in enumerate(sorted(found, key=lambda item: item[0]), 1)]


def read_lines(path, count):
    lines = []
    for number, line in enumerate(Path(path).read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        parts = line.split("\t")
        if len(parts) != count:
            raise SystemExit(f"{path}:{number}: expected {count} values separated by tabs")
        lines.append(tuple(parts))
    return lines


def read_doubts(path):
    return [(keys.split(" | "), doubt) for keys, doubt in read_lines(path, 2)]


STYLE = """
:root{color-scheme:light dark;--back:#fff;--text:#1c1c1e;--line:#d8d8dc;--dim:#62626a;--box:#f3f3f6;--link:#0a5cc2}
@media(prefers-color-scheme:dark){:root{--back:#161618;--text:#ececf0;--line:#3a3a40;--dim:#a4a4ae;--box:#232327;--link:#7fb4ff}}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{font:16px/1.5 system-ui,sans-serif;margin:0 auto;max-width:1080px;padding:20px 16px 60px;background:var(--back);color:var(--text)}
h1{font-size:1.6em;line-height:1.25;margin:.3em 0}
h2{font-size:1.25em;margin:2.2em 0 .4em}
h3{font-size:1em;margin:1.6em 0 .2em}
a{color:var(--link)}
nav{display:flex;flex-wrap:wrap;gap:4px 16px;margin:1em 0}
table{border-collapse:collapse;width:100%;table-layout:fixed}
th,td{border-bottom:1px solid var(--line);padding:10px 12px 10px 0;text-align:left;vertical-align:top;overflow-wrap:anywhere}
th{font-size:.85em;color:var(--dim)}
.n{width:3.4em;font-weight:600;font-variant-numeric:tabular-nums}
.where{width:28%;color:var(--dim);font-size:.85em}
td.text{padding:10px 20px 10px 16px}
th.text{font-size:.85em;padding-right:20px}
.rtl{font-size:1.15em;line-height:1.7;text-align:right}
tr:target{background:var(--box)}
.v{font-size:.8em;font-weight:600;color:var(--dim);background:var(--box);border:1px solid var(--line);border-radius:4px;padding:0 .35em}
dl{margin:0;display:grid;grid-template-columns:2.4em 1fr;gap:0 10px}
dt{color:var(--dim);font-size:.8em;line-height:2.1}
dd{margin:0}
.unsure{background:var(--box);border-radius:10px;padding:4px 16px 12px;margin:1.5em 0}
.unsure h2{margin-top:.8em}
.unsure ul{list-style:none;margin:0;padding:0}
.unsure li{border-top:1px solid var(--line);padding:10px 0}
.unsure .pair{display:flex;flex-wrap:wrap;align-items:baseline;gap:2px 14px}
.unsure p{margin:2px 0 0;color:var(--dim);font-size:.9em}
@media(max-width:700px){
thead{display:none}
table,tbody{display:block}
tr{display:grid;grid-template-columns:3em 1fr;border-bottom:1px solid var(--line);padding:12px 0}
td{border:0;padding:0}
td.text{padding:4px 0}
td.text,td.where{grid-column:1/-1;width:auto}
}
"""


def intro(language):
    counts = [str(count) for count in language.forms.values()]
    shown = f"{', '.join(counts[:-1])} and {counts[-1]}" if len(counts) > 1 else counts[0]
    return f"""
<p>Read the {language.name} once. To change a text, answer with its number and the new wording. Texts you do not mention stay as they are.</p>
<p>Letters such as <bdi class="v">A</bdi> and <bdi class="v">B</bdi> stand for values the app fills in: a name, a number, a time.
Texts that count something show their form for {shown}. {language.note}</p>
"""


def marked(text, count=None):
    parts, end, implicit = [], 0, 0
    for match in PLACEHOLDER.finditer(text):
        parts.append(html.escape(text[end:match.start()]))
        end = match.end()
        if match.group() == "%%":
            parts.append("%")
            continue
        implicit += not match.group(1)
        position = int(match.group(1) or implicit)
        if count is not None and INTEGER.search(match.group(2)):
            parts.append(str(count))
        else:
            parts.append(f'<bdi class="v" dir="ltr">{chr(64 + position)}</bdi>')
    return "".join(parts) + html.escape(text[end:])


def visible(text):
    text = html.escape(text).replace("\u2068\u200f", '<bdi dir="rtl">').replace("\u2068", "<bdi>").replace("\u2069", "</bdi>")
    return DIRECTION_CHARACTERS.sub("", text)


def text_attributes(code):
    return f'class="text rtl" lang="{code}" dir="rtl"' if LANGUAGES[code].is_rtl else f'class="text" lang="{code}"'


def text_cell(translation, code):
    if None in translation:
        return marked(translation[None].get("value", ""))
    counts = LANGUAGES[code].forms
    forms = [(counts[form], translation[form].get("value", "")) for form in counts if form in translation]
    return "<dl>" + "".join(f"<dt>{count}</dt><dd>{marked(value, count)}</dd>" for count, value in forms) + "</dl>"


def table(rows, code, has_place=True):
    place = '<th class="where">Where</th>' if has_place else ""
    language = LANGUAGES[code]
    style = "text rtl" if language.is_rtl else "text"
    head = f'<thead><tr><th class="n">No.</th><th>English</th><th class="{style}">{language.name}</th>{place}</tr></thead>'
    return f"<table>{head}<tbody>{''.join(rows)}</tbody></table>"


def table_row(anchor, number, english, text, code, place=None):
    where = f'<td class="where">{html.escape(place)}</td>' if place else ""
    return (
        f'<tr id="{anchor}"><td class="n">{number}</td><td class="en">{english}</td>'
        f'<td {text_attributes(code)}>{text}</td>{where}</tr>\n'
    )


def unsure_list(rows, doubts, code):
    counts = LANGUAGES[code].forms
    form = "few" if "few" in counts else "other"
    items = []
    for keys, doubt in doubts:
        missing = [key for key in keys if key not in {row.key for row in rows}]
        if missing:
            raise SystemExit(f"No text on the page has the key {missing[0]!r}")
        pairs = {}
        for row in rows:
            if row.key in keys:
                single = row.translation.get(None)
                shown = marked(single["value"]) if single else marked(row.translation[form]["value"], counts[form])
                pairs.setdefault((marked(row.english), shown), []).append(row.number)
        lines = "".join(
            f'<div class="pair"><span>{", ".join(f"""<a href="#r{number}">{number}</a>""" for number in numbers)}</span>'
            f'<span>{english}</span><span {text_attributes(code)}>{text}</span></div>'
            for (english, text), numbers in pairs.items()
        )
        items.append(f"<li>{lines}<p>{html.escape(doubt)}</p></li>")
    return f'<section class="unsure"><h2>Please look at these first</h2><ul>{"".join(items)}</ul></section>' if items else ""


def render_page(rows, code, samples=(), doubts=()):
    language = LANGUAGES[code]
    body, links = "", ""
    for name, content in groupby(rows, key=lambda row: row.group):
        anchor = name.lower().replace(" ", "-")
        links += f'<a href="#{anchor}">{GROUPS[name]}</a>'
        lines = [table_row(f"r{row.number}", row.number, marked(row.english), text_cell(row.translation, code), code, row.place) for row in content]
        body += f'<h2 id="{anchor}">{GROUPS[name]}</h2>{table(lines, code)}'
    if samples:
        links += '<a href="#sentences">Real sentences</a>'
        body += '<h2 id="sentences">Real sentences</h2><p>Written by the app itself, with example names and numbers.</p>'
        for name, content in groupby(enumerate(samples, 1), key=lambda item: item[1][0]):
            lines = [table_row(f"s{number}", f"S{number}", visible(english), visible(text), code) for number, (_, english, text) in content]
            body += f"<h3>{html.escape(name)}</h3>{table(lines, code, has_place=False)}"
    return (
        '<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>Nisab in {language.name}</title><style>{STYLE}</style></head>"
        f"<body><h1>Nisab in {language.name}</h1>{intro(language)}{unsure_list(rows, doubts, code)}<nav>{links}</nav>{body}</body></html>\n"
    )


def page(code, samples, doubts, out):
    if samples and Path(samples).stem != code:
        raise SystemExit(f"{samples}: expected {code}.tsv, the file the package tests write for this language")
    rows = page_rows(code)
    sentences = read_lines(samples, 3) if samples else []
    text = render_page(rows, code, sentences, read_doubts(doubts) if doubts else [])
    Path(out).write_text(text, encoding="utf-8")
    print(f"Wrote {len(rows)} texts and {len(sentences)} sentences to {out}")
    return 0


def main():
    parser = argparse.ArgumentParser(description="Check and review the translations in the string catalogs")
    commands = parser.add_subparsers(dest="command", required=True)
    check_parser = commands.add_parser("check", help="list every problem and exit 1 if there is one")
    check_parser.add_argument("--allow-unreviewed", action="store_true", help="accept text the owner has not read yet")
    page_parser = commands.add_parser("page", help="write the page the owner reads")
    page_parser.add_argument("language", choices=LANGUAGES)
    page_parser.add_argument("--samples", help="real sentences, in <language>.tsv: group, English and translation, separated by tabs")
    page_parser.add_argument("--doubts", help="texts to read first: keys joined by ' | ', a tab, then the doubt")
    page_parser.add_argument("--out", required=True)
    approve_parser = commands.add_parser("approve", help="mark one language as approved; only after the owner approves")
    approve_parser.add_argument("language", choices=LANGUAGES)
    commands.add_parser("order", help="print the order of the keys in every catalog")
    restore_parser = commands.add_parser("restore-order", help="put the keys back in a printed order, with new keys in between")
    restore_parser.add_argument("file")
    arguments = parser.parse_args()
    if arguments.command == "check":
        return check(arguments.allow_unreviewed)
    if arguments.command == "page":
        return page(arguments.language, arguments.samples, arguments.doubts, arguments.out)
    if arguments.command == "order":
        print(json.dumps(key_order()))
        return 0
    if arguments.command == "restore-order":
        return restore_order(json.loads(Path(arguments.file).read_text(encoding="utf-8")))
    return approve(arguments.language)


if __name__ == "__main__":
    sys.exit(main())
