import json
import re
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import translations


def key_problems(key, item, code="ar", **options):
    return translations.entry_problems(key, item) + translations.key_problems(key, item, code, **options)


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def plural(**forms):
    return {"variations": {"plural": {form: unit(value) for form, value in forms.items()}}}


def entry(arabic=None, english=None, spanish=None, french=None, turkish=None, german=None, portuguese=None, japanese=None, chinese=None, **fields):
    localizations = {}
    if arabic is not None:
        localizations["ar"] = arabic
    if spanish is not None:
        localizations["es"] = spanish
    if french is not None:
        localizations["fr"] = french
    if turkish is not None:
        localizations["tr"] = turkish
    if german is not None:
        localizations["de"] = german
    if portuguese is not None:
        localizations["pt-BR"] = portuguese
    if japanese is not None:
        localizations["ja"] = japanese
    if chinese is not None:
        localizations["zh-Hans"] = chinese
    if english is not None:
        localizations["en"] = unit(english)
    return {**fields, "localizations": localizations}


DAYS = dict(zero="لا أيام", one="يوم", two="يومان", few="%lld أيام", many="%lld يومًا", other="%lld يوم")
SPANISH_DAYS = dict(one="%lld día", many="%lld de días", other="%lld días")
FRENCH_DAYS = dict(one="%lld jour", many="%lld de jours", other="%lld jours")
TURKISH_DAYS = dict(one="%lld gün", other="%lld gün")
GERMAN_DAYS = dict(one="%lld Tag", other="%lld Tage")
PORTUGUESE_DAYS = dict(one="%lld dia", many="%lld de dias", other="%lld dias")


class KeyProblemsTests(unittest.TestCase):
    def assertProblem(self, text, key, item, **options):
        problems = key_problems(key, item, **options)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn(text, problems[0])

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(unit("تم"))), [])
        self.assertEqual(key_problems("%lld days", entry(plural(**DAYS))), [])
        self.assertEqual(key_problems("%@ of %@", entry(unit("%2$@ ثم %1$@"), "%1$@ of %2$@")), [])
        self.assertEqual(key_problems("cost.activeDays", entry(unit("%1$lld من %2$lld"), "%1$lld of %2$lld")), [])

    def test_missing_arabic(self):
        self.assertProblem("no Arabic", "Done", entry())
        self.assertProblem("no Arabic", "Done", {})

    def test_empty_value(self):
        self.assertProblem("empty", "Done", entry(unit(" ")))
        self.assertProblem("few: empty", "%lld days", entry(plural(**{**DAYS, "few": ""})))

    def test_stale_key(self):
        self.assertProblem("stale", "Done", entry(unit("تم"), extractionState="stale"))

    def test_unreviewed_text(self):
        waiting = entry(unit("تم", "needs_review"))
        self.assertProblem("needs_review", "Done", waiting)
        self.assertEqual(key_problems("Done", waiting, allow_unreviewed=True), [])
        self.assertProblem("state is new", "Done", entry(unit("تم", "new")), allow_unreviewed=True)

    def test_text_that_is_not_translated(self):
        self.assertEqual(key_problems("Mac", {"shouldTranslate": False}), [])
        self.assertProblem("exactly %@", "ALERT_TITLE", {"shouldTranslate": False})
        self.assertProblem("exactly %@", "ALERT_BODY", entry(unit("تنبيه %@"), shouldTranslate=False))
        self.assertEqual(key_problems("ALERT_BODY", entry(unit("%@"), shouldTranslate=False)), [])

    def test_only_known_names_may_stay_untranslated(self):
        for key in ["CodexBar", "Mac", "iCloud"]:
            self.assertEqual(key_problems(key, {"shouldTranslate": False}), [])
        self.assertProblem("may not skip translation", "Done", {"shouldTranslate": False})
        self.assertProblem("may not skip translation", "Done", entry(unit("تم"), shouldTranslate=False))

    def test_alert_keys_need_a_review(self):
        waiting = entry(unit("%@", "needs_review"), shouldTranslate=False)
        self.assertProblem("needs_review", "ALERT_TITLE", waiting)
        self.assertEqual(key_problems("ALERT_TITLE", waiting, allow_unreviewed=True), [])
        self.assertProblem("state is new", "ALERT_BODY", entry(unit("%@", "new"), shouldTranslate=False), allow_unreviewed=True)

    def test_alert_keys_must_exist_in_the_app(self):
        good = {"shouldTranslate": False, "localizations": {code: unit("%@") for code in translations.LANGUAGES}}
        problems = translations.catalog_problems(translations.APP_CATALOG, {"strings": {"ALERT_TITLE": good}})
        self.assertEqual(problems, [("ALERT_BODY", "missing key")])
        both = {"strings": {"ALERT_TITLE": good, "ALERT_BODY": good}}
        self.assertEqual(translations.catalog_problems(translations.APP_CATALOG, both), [])
        self.assertEqual(translations.catalog_problems("Shared/Shared.xcstrings", {"strings": {}}), [])

    def test_every_integer_needs_plural_forms(self):
        for kind in ["d", "i", "u", "ld", "li", "lu", "lld", "lli", "llu", "hhd", "zd", "02d"]:
            self.assertProblem("missing plural forms", f"%{kind} days", entry(unit(f"%{kind} يوم")))
            self.assertProblem("missing plural forms", "days", entry(unit(f"%1${kind} يوم"), f"%1${kind} days"))
            forms = {form: value.replace("%lld", f"%{kind}") for form, value in DAYS.items()}
            self.assertEqual(key_problems(f"%{kind} days", entry(plural(**forms))), [])

    def test_unknown_placeholders(self):
        self.assertProblem("English contains a %", "100% sure", entry(unit("مؤكد")))
        self.assertProblem("not a known placeholder", "Sure", entry(unit("مؤكد 100%")))
        self.assertProblem("English contains a %", "%y days", entry(unit("أيام")))
        self.assertEqual(key_problems("100%% sure %.1f", entry(unit("مؤكد 100%% %.1f"))), [])

    def test_missing_plural_forms(self):
        self.assertProblem("zero, one, two, few, many, other", "%lld days", entry(unit("%lld يوم")))
        self.assertProblem("missing plural forms: many", "%lld days", entry(plural(**{k: v for k, v in DAYS.items() if k != "many"})))
        self.assertProblem("missing plural forms: two", "+%lld more", entry(plural(**{k: v for k, v in DAYS.items() if k != "two"})))

    def test_placeholders(self):
        self.assertProblem("placeholders", "%@ used", entry(unit("استُخدم")))
        self.assertProblem("placeholders", "Done", entry(unit("تم %@")))
        self.assertProblem("placeholders", "%@ of %@", entry(unit("%1$@ من %1$@")))
        self.assertProblem("placeholders", "+%lld more", entry(unit("و%@ غيرها")))
        self.assertProblem("few: placeholders", "%lld days", entry(plural(**{**DAYS, "few": "أيام"})))

    def test_short_forms_keep_the_other_placeholder(self):
        english = "%1$lld days, %2$@"
        full = "%1$lld يوم، %2$@"
        forms = dict(zero="%2$@", one="يوم، %2$@", two="يومان، %2$@", few=full, many=full, other=full)
        self.assertEqual(key_problems("days", entry(plural(**forms), english)), [])
        self.assertProblem("one: placeholders", "days", entry(plural(**{**forms, "one": "يوم، %@"}), english))
        self.assertProblem("two: placeholders", "days", entry(plural(**{**forms, "two": "يومان"}), english))

    def test_direction_characters(self):
        for character in "\u200e\u200f\u061c\u202b\u2068\u2069":
            self.assertProblem("direction", "Done", entry(unit("تم" + character)))

    def test_alerts_start_with_an_arabic_letter(self):
        self.assertProblem("Arabic letter", "alert.title.session", entry(unit("%@: حد الجلسة"), "%@ session"))
        self.assertProblem("Arabic letter", "alert.reset", entry(unit("Codex تجدد"), "Reset"))
        self.assertEqual(key_problems("alert.title.session", entry(unit("حد جلسة %@"), "%@ session")), [])

    def test_unknown_shape(self):
        self.assertProblem("cannot read", "Done", entry({"variations": {"device": {}}}))


class SpanishProblemsTests(unittest.TestCase):
    def assertProblem(self, text, key, item):
        problems = key_problems(key, item, "es")
        self.assertEqual(len(problems), 1, problems)
        self.assertIn(text, problems[0])

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(spanish=unit("Listo")), "es"), [])
        self.assertEqual(key_problems("%lld days", entry(spanish=plural(**SPANISH_DAYS)), "es"), [])
        self.assertEqual(key_problems("alert.title.session", entry(None, "%@ session", unit("%@: sesión")), "es"), [])
        self.assertEqual(key_problems("duration.days", entry(None, "%lldd", unit("%lld d")), "es"), [])

    def test_missing_text_and_forms(self):
        self.assertProblem("no Spanish", "Done", entry(unit("تم")))
        self.assertProblem("one, many, other", "%lld days", entry(spanish=unit("%lld días")))
        self.assertProblem("missing plural forms: many", "%lld days", entry(spanish=plural(one="%lld día", other="%lld días")))
        self.assertProblem("does not have: two", "%lld days", entry(spanish=plural(**SPANISH_DAYS, two="%lld días")))
        self.assertProblem("many: placeholders", "%lld days", entry(spanish=plural(**{**SPANISH_DAYS, "many": "días"})))


class FrenchTests(unittest.TestCase):
    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(french=unit("Terminé")), "fr"), [])
        self.assertEqual(key_problems("%lld days", entry(french=plural(**FRENCH_DAYS)), "fr"), [])

    def test_the_form_for_zero_and_one_keeps_the_number(self):
        problems = key_problems("%lld days", entry(french=plural(**{**FRENCH_DAYS, "one": "dernier jour"})), "fr")
        self.assertEqual(len(problems), 1, problems)
        self.assertIn("one: placeholders", problems[0])

    def test_catalogs_use_french_spacing(self):
        wrong = re.compile("(?<![\u00a0\u202f])[;:?!%»]|«(?![\u00a0\u202f])|'")
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for value in translations.units(item.get("localizations", {}).get("fr", {})).values():
                    self.assertNotRegex(translations.PLACEHOLDER.sub("A", value["value"]), wrong, key)


class TurkishTests(unittest.TestCase):
    def turkish_texts(self):
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for value in translations.units(item.get("localizations", {}).get("tr", {})).values():
                    yield key, value["value"]

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(turkish=unit("Bitti")), "tr"), [])
        self.assertEqual(key_problems("%lld days", entry(turkish=plural(**TURKISH_DAYS)), "tr"), [])

    def test_only_one_and_other_exist_and_keep_the_number(self):
        for forms, text in [
            (dict(other="%lld gün"), "missing plural forms: one"),
            (dict(TURKISH_DAYS, many="%lld gün"), "does not have: many"),
            (dict(TURKISH_DAYS, one="gün"), "one: placeholders"),
        ]:
            problems = key_problems("%lld days", entry(turkish=plural(**forms)), "tr")
            self.assertEqual(len(problems), 1, problems)
            self.assertIn(text, problems[0])

    def test_no_suffix_hangs_on_a_value(self):
        hanging = re.compile(rf"(?:{translations.PLACEHOLDER.pattern})['’]")
        self.assertRegex("%1$@’den", hanging)
        for key, text in self.turkish_texts():
            self.assertNotRegex(text, hanging, key)
            self.assertNotIn("'", text, key)

    def test_the_percent_sign_never_follows_a_value(self):
        for key, text in self.turkish_texts():
            self.assertNotIn("%%", text, key)


class GermanTests(unittest.TestCase):
    CAPITALS = {
        "TRACKED TOKENS · %@", "EST. SPEND · %@", "DATA THROUGH %@", "TOP MODELS", "SUBSCRIPTIONS", "AI USAGE SNAPSHOT",
        "AGGREGATE ONLY · NO ACCOUNT DETAILS", "%lld CONNECTED", "Since %@", "share.range.days", "share.range.today",
        "Partial", "None priced", "Top %lld by spend",
    }

    def german_texts(self):
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for value in translations.units(item.get("localizations", {}).get("de", {})).values():
                    yield key, value["value"]

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(german=unit("Fertig")), "de"), [])
        self.assertEqual(key_problems("%lld days", entry(german=plural(**GERMAN_DAYS)), "de"), [])

    def test_only_one_and_other_exist_and_keep_the_number(self):
        for forms, text in [
            (dict(other="%lld Tage"), "missing plural forms: one"),
            (dict(GERMAN_DAYS, many="%lld Tage"), "does not have: many"),
            (dict(GERMAN_DAYS, one="ein Tag"), "one: placeholders"),
        ]:
            problems = key_problems("%lld days", entry(german=plural(**forms)), "de")
            self.assertEqual(len(problems), 1, problems)
            self.assertIn(text, problems[0])

    def test_the_reader_is_always_du(self):
        formal = re.compile(r"\b(?:Sie|Ihr|Ihre[mnrs]?|Ihnen)\b")
        self.assertRegex("Öffnen Sie Nisab", formal)
        for key, text in self.german_texts():
            self.assertNotRegex(text, formal, key)

    def test_no_article_stands_before_a_value(self):
        article = re.compile(
            rf"\b(?:der|die|das|dem|den|des|(?:k?ein|dein)(?:e[mnrs]?)?|zum|zur|beim|vom|im)\s(?:{translations.PLACEHOLDER.pattern})", re.IGNORECASE
        )
        self.assertRegex("Melde dich beim %@ an", article)
        for key, text in self.german_texts():
            self.assertNotRegex(text, article, key)

    def test_spacing_and_quotes(self):
        wrong = re.compile("(?<!\u00a0)…|[\"'“](?=\\w)|\\.\\.\\.")
        for key, text in self.german_texts():
            self.assertNotRegex(translations.PLACEHOLDER.sub("A", text), wrong, key)
            self.assertEqual(text.count("„"), text.count("“"), key)

    def test_capitals_have_no_sharp_s(self):
        found = set()
        for key, text in self.german_texts():
            if key in self.CAPITALS:
                found.add(key)
                self.assertNotIn("ß", text, key)
        self.assertEqual(found, self.CAPITALS)


class BrazilianPortugueseTests(unittest.TestCase):
    EUROPEAN = re.compile(
        r"\b(?:ecrãs?|ficheiros?|definições|partilh\w+|telemóve\w+|utiliza\w+|descarreg\w+|descargas|aplicaç\w+|"
        r"eliminar?|procurar|registad\w+|contacto|controlo|equipa|facto)\b|\ba \w+[aei]r…", re.IGNORECASE
    )

    def portuguese_texts(self):
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for value in translations.units(item.get("localizations", {}).get("pt-BR", {})).values():
                    yield key, value["value"]

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(portuguese=unit("OK")), "pt-BR"), [])
        self.assertEqual(key_problems("%lld days", entry(portuguese=plural(**PORTUGUESE_DAYS)), "pt-BR"), [])

    def test_every_form_exists_and_keeps_the_number(self):
        for forms, text in [
            (dict(one="%lld dia", other="%lld dias"), "missing plural forms: many"),
            (dict(PORTUGUESE_DAYS, two="%lld dias"), "does not have: two"),
            (dict(PORTUGUESE_DAYS, one="último dia"), "one: placeholders"),
        ]:
            problems = key_problems("%lld days", entry(portuguese=plural(**forms)), "pt-BR")
            self.assertEqual(len(problems), 1, problems)
            self.assertIn(text, problems[0])

    def test_the_reader_is_always_voce(self):
        informal = re.compile(r"\b(?:tu|te|ti|contigo|teus?|tuas?|podes|tens|estás|queres)\b", re.IGNORECASE)
        self.assertRegex("Abre o teu Mac", informal)
        for key, text in self.portuguese_texts():
            self.assertNotRegex(text, informal, key)

    def test_no_european_words(self):
        for text in ["Abrir Definições", "Partilhar", "A sincronizar…", "Descarregar"]:
            self.assertRegex(text, self.EUROPEAN)
        for key, text in self.portuguese_texts():
            self.assertNotRegex(text, self.EUROPEAN, key)

    def test_no_article_stands_before_a_value(self):
        article = re.compile(
            rf"\b(?:os?|as?|uns|uma?s?|d[oa]s?|n[oa]s?|aos?|às?|pel[oa]s?|seus?|suas?)\s(?:{translations.PLACEHOLDER.pattern})", re.IGNORECASE
        )
        self.assertRegex("Inicie sessão no %@", article)
        safe = {"Allow access for %@ on your Mac", "Version %@ needs %@ or later"}
        for key, text in self.portuguese_texts():
            if key not in safe:
                self.assertNotRegex(text, article, key)

    def test_no_straight_quotes_or_three_dots(self):
        for key, text in self.portuguese_texts():
            self.assertNotRegex(text, "[\"']|\\.\\.\\.", key)
            self.assertEqual(text.count("“"), text.count("”"), key)


class JapaneseTests(unittest.TestCase):
    LETTER = "[\u3041-\u30ff\u4e00-\u9fff]"
    SPACE = re.compile(rf"{LETTER} [A-Za-z0-9%$]|[A-Za-z0-9@%] {LETTER}|{LETTER} {LETTER}")
    PUNCTUATION = re.compile(r"[\"'!(),;：！？「」]|\.\.\.")
    ENDING = re.compile(r"(?:ます|です|ません|ました|でした|ください|使用済み|%@)$")
    OTHER_WORDS = re.compile("プロバイダ(?!ー)|上限|再試行|再起動|トライ|ログイン(?!時|項目)|コンピュータ|あなた")

    def japanese_texts(self):
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for form, value in translations.units(item.get("localizations", {}).get("ja", {})).items():
                    self.assertIn(form, (None, "other"), key)
                    yield key, value["value"]

    def test_good_text_passes(self):
        self.assertEqual(key_problems("Done", entry(japanese=unit("完了")), "ja"), [])
        self.assertEqual(key_problems("%lld days", entry(japanese=unit("%lld日")), "ja"), [])
        self.assertEqual(key_problems("%lld days", entry(japanese=plural(other="%lld日")), "ja"), [])

    def test_only_one_form_exists_and_it_keeps_the_number(self):
        for text, problem in [
            (plural(one="%lld日", other="%lld日"), "does not have: one"),
            (plural(other="日"), "other: placeholders"),
            (unit("日"), "placeholders"),
        ]:
            problems = key_problems("%lld days", entry(japanese=text), "ja")
            self.assertEqual(len(problems), 1, problems)
            self.assertIn(problem, problems[0])

    def test_other_languages_still_need_all_their_forms(self):
        for code, language in translations.LANGUAGES.items():
            if len(language.forms) > 1:
                item = {"localizations": {code: unit("%lld")}}
                self.assertIn("missing plural forms: " + ", ".join(language.forms), key_problems("%lld days", item, code))

    def test_no_space_beside_japanese_letters(self):
        for text in ["Nisab を開く", "%@ 使用済み", "あと %@"]:
            self.assertRegex(text, self.SPACE)
        for key, text in self.japanese_texts():
            self.assertNotRegex(text, self.SPACE, key)

    def test_punctuation_is_the_kind_apple_uses(self):
        for key, text in self.japanese_texts():
            self.assertNotRegex(text, self.PUNCTUATION, key)
            self.assertNotRegex(text, ":(?! )", key)
            for opening, closing in ["“”", "（）"]:
                self.assertEqual(text.count(opening), text.count(closing), key)

    def test_sentences_are_polite_and_end_with_a_full_stop(self):
        for key, text in self.japanese_texts():
            *sentences, rest = re.split("。\\s*", text)
            if sentences:
                self.assertRegex(rest, "^$|しています…$", key)
            for sentence in sentences:
                self.assertRegex(sentence, self.ENDING, key)

    def test_one_word_for_each_idea(self):
        for key, text in self.japanese_texts():
            self.assertNotRegex(text, self.OTHER_WORDS, key)


class SimplifiedChineseTests(unittest.TestCase):
    LETTER = "[\u4e00-\u9fff]"
    SPACE = re.compile(rf"{LETTER} [A-Za-z0-9%$]|[A-Za-z0-9@%] {LETTER}|{LETTER} {LETTER}")
    PUNCTUATION = re.compile(r"[\"'!(),;:?「」『』]|\.\.\.")
    TRADITIONAL = re.compile("[個這請開關設備時間後機讀寫費會話額覽裡載連網還為與無顯選擇應點數據號報]")
    OTHER_WORDS = re.compile("您|令牌|词元|上限|限制|供应商|刷新时间|重启|登陆|登出|帐户|账号|软件|菜单列|程式|网路|设定|讯息|预设|档案")

    def chinese_texts(self):
        for name in translations.catalog_paths():
            for key, item in translations.load(name)["strings"].items():
                for form, value in translations.units(item.get("localizations", {}).get("zh-Hans", {})).items():
                    self.assertIn(form, (None, "other"), key)
                    yield key, value["value"]

    def test_only_one_form_exists_and_it_keeps_the_number(self):
        self.assertEqual(key_problems("%lld days", entry(chinese=unit("%lld天")), "zh-Hans"), [])
        for text, problem in [
            (plural(one="%lld天", other="%lld天"), "does not have: one"),
            (plural(other="天"), "other: placeholders"),
            (unit("天"), "placeholders"),
        ]:
            problems = key_problems("%lld days", entry(chinese=text), "zh-Hans")
            self.assertEqual(len(problems), 1, problems)
            self.assertIn(problem, problems[0])

    def test_no_space_beside_chinese_letters(self):
        for text in ["打开 Nisab", "%@ 已使用", "已使用 %@"]:
            self.assertRegex(text, self.SPACE)
        for key, text in self.chinese_texts():
            self.assertNotRegex(text, self.SPACE, key)

    def test_punctuation_is_the_kind_apple_uses(self):
        for key, text in self.chinese_texts():
            self.assertNotRegex(text, self.PUNCTUATION, key)
            for opening, closing in ["“”", "（）"]:
                self.assertEqual(text.count(opening), text.count(closing), key)

    def test_characters_are_simplified(self):
        self.assertRegex("請開啟設定", self.TRADITIONAL)
        for key, text in self.chinese_texts():
            self.assertNotRegex(text, "[\u3041-\u30ff]", key)
            self.assertNotRegex(text, self.TRADITIONAL, key)

    def test_one_word_for_each_idea(self):
        for key, text in self.chinese_texts():
            self.assertNotRegex(text, self.OTHER_WORDS, key)


class LanguageListTests(unittest.TestCase):
    def test_every_language_is_checked(self):
        problems = dict.fromkeys(problem for _, problem in translations.catalog_problems("Test", {"strings": {"Done": entry()}}))
        self.assertEqual(list(problems), [f"{code}: no {language.name}" for code, language in translations.LANGUAGES.items()])

    def test_a_language_without_plural_forms_needs_one_text(self):
        single = translations.Language("Test", {"other": 2}, set(), set())
        with mock.patch.object(translations, "LANGUAGES", {"xx": single}):
            item = {"localizations": {"xx": unit("%lld 日")}}
            self.assertEqual(translations.catalog_problems("Test", {"strings": {"%lld days": item}}), [])

    def test_the_project_lists_the_same_languages(self):
        self.assertEqual(translations.project_problems(), [])
        with mock.patch.dict(translations.LANGUAGES, {"xx": translations.LANGUAGES["es"]}):
            self.assertEqual(len(translations.project_problems()), 2)
        with mock.patch.dict(translations.LANGUAGES):
            del translations.LANGUAGES["es"]
            self.assertEqual(len(translations.project_problems()), 2)
            waiting = {"strings": {"Done": entry(unit("تم"), spanish=unit("Listo"))}}
            problems = [problem for _, problem in translations.catalog_problems("Test", waiting)]
            self.assertIn("es is not in LANGUAGES in Scripts/translations.py", problems)


class ApproveTests(unittest.TestCase):
    def test_approves_only_waiting_arabic(self):
        name = "Test.xcstrings"
        waiting = plural(**DAYS)
        waiting["variations"]["plural"]["few"]["stringUnit"]["state"] = "needs_review"
        strings = {
            "Done": entry(unit("تم", "needs_review"), "Done", unit("Listo", "needs_review")),
            "New": entry(unit("جديد", "new")),
            "Days": entry(waiting),
            "None": {},
        }
        strings["Done"]["localizations"]["en"]["stringUnit"]["state"] = "needs_review"
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / name
            path.write_text(json.dumps({"strings": strings}), encoding="utf-8")
            with mock.patch.object(translations, "ROOT", Path(folder)), \
                    mock.patch.object(translations, "catalog_paths", return_value=[name]), \
                    mock.patch("builtins.print") as printed:
                self.assertEqual(translations.approve("ar"), 0)
            saved = json.loads(path.read_text(encoding="utf-8"))["strings"]
        printed.assert_called_once_with("Approved 2 Arabic values")
        strings["Done"]["localizations"]["ar"]["stringUnit"]["state"] = "translated"
        waiting["variations"]["plural"]["few"]["stringUnit"]["state"] = "translated"
        self.assertEqual(saved, strings)


def row(number=1, key="Done", english="Done", translation=None, group="Cost", place="Cost tab"):
    return translations.Row(number, key, group, english, translation or translations.units(unit("تم")), place)


class PageTests(unittest.TestCase):
    def test_finds_text_with_values_in_the_code(self):
        self.assertTrue(translations.key_pattern("%@ of %@").search('localized: "\\(spent) of \\(limit)", locale'))
        self.assertTrue(translations.key_pattern("%d%% of %@").search('"\\(share)% of \\(total)"'))
        self.assertFalse(translations.key_pattern("Day").search('"Daily"'))
        self.assertFalse(translations.key_pattern("Done").search('"setup.state.done", defaultValue: "Done"'))

    def test_page_escapes_text_and_shows_every_form_with_a_number(self):
        text = translations.render_page([row(english="<b>%lld days</b>", translation=translations.units(plural(**DAYS)))], "ar")
        self.assertIn('&lt;b&gt;<bdi class="v" dir="ltr">A</bdi> days&lt;/b&gt;', text)
        for form in ["لا أيام", "يوم", "يومان", "3 أيام", "11 يومًا", "100 يوم"]:
            self.assertIn(f"<dd>{form}</dd>", text)
        self.assertNotIn("%", text.split("</style>")[1])

    def test_values_keep_their_letter_in_both_languages(self):
        self.assertEqual(translations.marked("%@ of %@"), translations.marked("%1$@ of %2$@"))
        self.assertIn(">B</bdi> ثم", translations.marked("%2$@ ثم %1$@"))
        self.assertEqual(translations.marked("100%%"), "100%")

    def test_hidden_direction_marks_become_markup(self):
        sample = ("Alerts", "A & B", "\u200fحد \u2068A & B\u2069")
        text = translations.render_page([], "ar", [sample])
        self.assertIn("حد <bdi>A &amp; B</bdi>", text)
        self.assertIn('id="s1"', text)
        self.assertIsNone(translations.DIRECTION_CHARACTERS.search(text))

    def test_a_list_of_names_keeps_its_order(self):
        names = "\u2068\u200f\u2068Claude\u2069، \u2068Codex\u2069\u2069"
        self.assertEqual(translations.visible(names), '<bdi dir="rtl"><bdi>Claude</bdi>، <bdi>Codex</bdi></bdi>')

    def test_unsure_rows_come_first_and_link_to_their_numbers(self):
        rows = [row(7, "Day", "Day"), row(9, "Today", "Today"), row(12)]
        text = translations.render_page(rows, "ar", [], [(["Day", "Today"], "Same word")])
        self.assertIn('href="#r7"', text)
        self.assertIn('href="#r9"', text)
        self.assertNotIn('href="#r12"', text)
        self.assertLess(text.index("Same word"), text.index('id="r7"'))
        with self.assertRaises(SystemExit):
            translations.render_page(rows, "ar", [], [(["Gone"], "Doubt")])

    def test_reads_lines_with_tabs(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "lines.tsv"
            path.write_text("Day | Today\tSame word\n\n", encoding="utf-8")
            self.assertEqual(translations.read_doubts(path), [(["Day", "Today"], "Same word")])
            with self.assertRaises(SystemExit):
                translations.read_lines(path, 3)

    def test_sentences_must_be_in_the_language_of_the_page(self):
        with tempfile.TemporaryDirectory() as folder:
            samples, out = Path(folder) / "es.tsv", Path(folder) / "page.html"
            samples.write_text("Alerts\tDone\tListo\n", encoding="utf-8")
            with self.assertRaises(SystemExit):
                translations.page("ar", samples, None, out)
            self.assertFalse(out.exists())
            with mock.patch("builtins.print"):
                self.assertEqual(translations.page("es", samples, None, out), 0)

    def test_every_text_has_one_number_and_a_place_in_plain_words(self):
        rows = translations.page_rows("ar")
        self.assertEqual([item.number for item in rows], list(range(1, len(rows) + 1)))
        keys = {item.key for item in rows}
        self.assertFalse(keys & {"ALERT_TITLE", "ALERT_BODY", "CodexBar", "iCloud", "Mac", "duration.short.pair"})
        self.assertTrue({"OK", "alert.used", "NSPhotoLibraryAddUsageDescription", "%lld CONNECTED"} <= keys)
        groups = [item.group for item in rows]
        self.assertEqual(sorted(groups, key=list(translations.GROUPS).index), groups)
        self.assertEqual(set(groups) - {"Other"}, set(translations.GROUPS) - {"Other"})
        for item in rows:
            self.assertTrue(item.place, item.key)
            self.assertNotRegex(item.place, r"\.swift|\.xcstrings")

    def test_a_text_without_a_place_goes_to_the_general_group(self):
        catalog = "Shared/Shared.xcstrings"
        new = ("Shared/NewView.swift", 'Text("New text", tableName: "Shared")')
        placed = ("Shared/WidgetFace.swift", 'Text("Placed text", tableName: "Shared")')
        found = {
            key: translations.placement(catalog, key, {}, [new, placed]) for key in ["New text", "Text no file shows", "Placed text"]
        }
        self.assertEqual([found[key][1] for key in found], ["Other", "Other", "Widgets"])
        self.assertNotIn(".swift", found["New text"][2])
        self.assertEqual([key for key in sorted(found, key=lambda key: found[key][0])][0], "Placed text")
        with mock.patch.object(translations, "PLACES", {}):
            rows = translations.page_rows("ar")
        self.assertIn("Other", {item.group for item in rows})
        self.assertIn(translations.GROUPS["Other"], translations.render_page(rows, "ar"))

    def test_page_is_one_file_with_arabic_from_the_right(self):
        text = translations.render_page(translations.page_rows("ar"), "ar")
        self.assertNotRegex(text, r"https?:|src=|url\(|@import|<link|<script")
        self.assertIn('class="text rtl" lang="ar" dir="rtl"', text)
        self.assertIn("prefers-color-scheme:dark", text)
        self.assertIsNone(translations.DIRECTION_CHARACTERS.search(text))

    def test_every_language_has_a_page(self):
        for code, language in translations.LANGUAGES.items():
            text = translations.render_page([row()], code)
            self.assertIn(f"<h1>Nisab in {language.name}</h1>", text)
            self.assertEqual('dir="rtl"' in text, language.is_rtl)

    def test_catalogs_keep_their_format(self):
        for name in translations.catalog_paths():
            text = (translations.ROOT / name).read_text(encoding="utf-8")
            written = json.dumps(translations.load(name), indent=2, ensure_ascii=False, separators=(",", " : "))
            self.assertEqual(written, text.rstrip("\n"), name)


class OrderTests(unittest.TestCase):
    def test_new_keys_go_between_the_keys_that_keep_their_order(self):
        strings = {key: {} for key in ["A", "B", "b", "c", "z"]}
        self.assertEqual(list(translations.in_order(strings, ["b", "gone", "A", "c"])), ["B", "b", "A", "c", "z"])

    def test_a_sync_that_only_reorders_leaves_the_file_as_it_was(self):
        strings = {"b": {}, "a": {"comment": "First"}, "%@": {}}
        name = "Test.xcstrings"
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / name
            with mock.patch.object(translations, "ROOT", Path(folder)), \
                    mock.patch.object(translations, "catalog_paths", return_value=[name]):
                path.write_text("\n", encoding="utf-8")
                translations.save(name, {"sourceLanguage": "en", "strings": strings, "version": "1.0"})
                before = path.read_text(encoding="utf-8")
                orders = translations.key_order()
                synced = {"sourceLanguage": "en", "strings": dict(sorted(strings.items())), "version": "1.0"}
                path.write_text(json.dumps(synced, indent=2, separators=(",", " : ")).replace("{}", "{\n\n    }") + "\n", encoding="utf-8")
                self.assertNotEqual(path.read_text(encoding="utf-8"), before)
                translations.restore_order(orders)
                self.assertEqual(path.read_text(encoding="utf-8"), before)


if __name__ == "__main__":
    unittest.main()
