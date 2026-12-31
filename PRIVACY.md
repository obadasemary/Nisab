# Nisab privacy policy

Last updated: December 31, 2026 · [العربية](#سياسة-الخصوصية)

This policy covers the Nisab app for iPhone and iPad, and NisabBridge, its Mac helper.

**In short:** the developer does not collect your data. Your numbers stay on your devices and in your own private iCloud database.

## What Nisab stores

NisabBridge reads usage data that the CodexBar app produces on your Mac, and saves it to your private iCloud database:

- **Limits:** the full usage answer CodexBar gives for each AI provider. It includes percentages, reset times, plan, credits, and the account email and organization.
- **Cost:** spend and tokens by day and by model. Project names and folder paths are removed first.
- **Alerts:** the alerts that were sent, and your alert settings.
- **Your Mac:** its name, app versions, the last sync time and the last error, with email addresses removed.
- **Remote access:** three small records, described below.

The app keeps a copy on your iPhone or iPad so it works offline. Your monthly budget stays on that device. If you delete your iCloud data from the app, it also keeps a scrambled form of your iCloud account ID and the time of the deletion on that device, to know which account the deletion belongs to and to ignore older alerts.

If you follow providers in a Live Activity, your choice, its settings, the returns already announced and whether iOS ended the Live Activity stay on that device. When you follow providers, the app also keeps a scrambled form of your iCloud account ID on that device, to know which account they belong to.

If CodexBar returns data that NisabBridge can't fully read, NisabBridge keeps that answer in a file on your Mac for about 30 days, to help find the problem. It can include your account email. It is never sent anywhere unless you send it yourself.

### Remote access

Sync Now in the app asks your Mac to sync through your private iCloud database. While remote access is on, NisabBridge looks there for a new request about every 30 seconds. A request can only ask for a sync.

| Record | What it holds | Saved when |
| --- | --- | --- |
| Mac | Its name, a random ID, the NisabBridge version, whether remote access is on, the ID of the last request it took, and the time it was saved | NisabBridge starts, one of these changes, or a day has passed |
| Device | The name iOS gives the app (usually just "iPhone" or "iPad"), the kind of device, its iOS or iPadOS version, the Nisab version, an ID Apple gives the app on that device, and the time it was saved | You open Nisab, at most about once an hour unless a version changes |
| Sync request | A random ID and the time you asked | You tap Sync Now |

The Mac and device records are saved even when remote access is off.

## How it is used

Only to show your usage, to sync when you ask, and to send you alerts. Nisab has no ads, no analytics and no tracking. Your data is not sold.

## Who can see it

You, on any iPhone, iPad or Mac that uses your iCloud account. The developer has no server and cannot read your private iCloud database. Apple stores it as part of iCloud, under [Apple's privacy policy](https://www.apple.com/legal/privacy/).

While you follow a provider, its name, percentages and reset times appear on your Lock Screen and in the Dynamic Island. iOS can also show them on your Apple Watch, on your Mac and in CarPlay. Anyone who can see those screens can read them. Stop following to remove them.

NisabBridge contacts GitHub about once a day to look for its own updates, and when you check for updates, install an update or install CodexBar. An update check sends the NisabBridge version and your Mac's language, and GitHub sees your IP address, as with any web request. It sends no account, name or device ID, and accepts no cookies. It installs an update only after you agree. To stop the daily check, turn off "Check for updates automatically" in the NisabBridge settings. Links in the app and in NisabBridge, such as Privacy Policy and Support, open GitHub in your browser. GitHub then sees an ordinary web request, under [its own privacy statement](https://docs.github.com/site-policy/privacy-policies/github-privacy-statement).

CodexBar is a separate app by another developer. It connects to your AI providers under its own terms and theirs.

If you share a usage image, it goes where you send it. It shows your totals and the names of your plans and models, but no account email or organization.

If you agree to share crash data with app developers in your device settings, or send feedback through TestFlight, Apple passes it to the developer. It is used only to fix problems. If you write to support, your message is used only to answer you.

## How long it is kept

- Limits history: about 30 days.
- Alerts: about 90 days.
- Cost: up to 365 days, replaced at each sync.
- Mac and device records for remote access: until they have not been updated for 90 days. A Mac never removes its own record.
- Sync request: only the latest one is kept, until the next one replaces it or you delete it. Your Mac ignores a request older than 5 minutes.
- Everything else: until it is replaced or you delete it.

Old entries are removed while NisabBridge is running.

## Your choices

- **Turn off notifications** in the Settings app at any time.
- **Turn off remote access:** in the NisabBridge settings on your Mac, turn off "Allow remote access from your iPhone or iPad". That Mac stops looking for requests. It still syncs by itself, and your devices still show your data.
- **Stop a device from reading your data:** delete Nisab on it, or sign it out of iCloud. If you only sign it out, the copy already on it stays until you delete Nisab or clear the local cache. "Remove from List" in the NisabBridge settings is not enough. It only deletes the device record: the device can still read your data, and it comes back to the list when Nisab is opened there.
- **Stop syncing:** choose Quit Nisab Bridge in its menu on your Mac, and delete NisabBridge from Applications. It opens again at login if you only quit it.
- **Clear the copy on a device:** use Clear local cache in the app's settings. It fills again while the iCloud data exists.

### Delete everything

Follow this order, because NisabBridge and the app save new records when they are open.

1. **Stop syncing** on every Mac that has NisabBridge, as above. This deletes no data. Then wait a few minutes, so that iCloud lists the last records it saved.
2. **Delete Nisab from every device except one** iPhone or iPad, and from any Mac that runs the iPhone app. A device that still has Nisab can save its alert settings and its device record again.
3. **Delete the iCloud data:** on that last device, open Nisab, tap Settings, then Delete data from iCloud. Keep Nisab open until it says the data was deleted, which can take a few minutes. This erases every record described on this page, for all your devices. It can't be undone.
4. **Delete Nisab from the last device.** Deleting the app erases the copy on that device, your monthly budget and the app's settings.
5. **Delete the files on each Mac:** delete the folder `NisabBridge` in `~/Library/Application Support`, the folder `com.SamuraiStudios.NisabBridge` in `~/Library/Caches`, in `~/Library/Caches/CloudKit` and in `~/Library/HTTPStorages`, and the file `com.SamuraiStudios.NisabBridge.plist` in `~/Library/Preferences`. If the iPhone app ran on that Mac, also delete the folder `group.com.SamuraiStudios.Nisab` in `~/Library/Group Containers`. This erases the saved CodexBar answers, the readings kept there to work out alerts, copies of your cost data, downloaded updates, the NisabBridge settings and the Mac's random ID.

Backups you made of a device or a Mac, such as iCloud Backup or Time Machine, can still hold an older copy until you delete them.

## Children

Nisab is not made for children and does not knowingly collect data from anyone.

## Changes and contact

Changes appear on this page with a new date. Questions: nisab.support@gmail.com

---

<div dir="rtl">

# سياسة الخصوصية

آخر تحديث: 31 ديسمبر 2026

تشمل هذه السياسة تطبيق Nisab على iPhone وiPad، وتطبيق NisabBridge المساعد على Mac.

**باختصار:** لا يجمع المطوّر بياناتك. تبقى أرقامك على أجهزتك وفي قاعدة بياناتك الخاصة في iCloud.

## ما يخزّنه Nisab

يقرأ NisabBridge بيانات الاستخدام التي ينتجها تطبيق CodexBar على جهاز Mac، ويحفظها في قاعدة بياناتك الخاصة في iCloud:

- **الحدود:** كل بيانات الاستخدام التي يعطيها CodexBar عن كل خدمة، ومنها النسب ومواعيد التجدد والاشتراك والرصيد، والبريد الإلكتروني للحساب واسم المؤسسة.
- **التكلفة:** التكلفة والتوكن حسب اليوم والنموذج، بعد حذف أسماء المشاريع ومسارات المجلدات.
- **التنبيهات:** التنبيهات المُرسلة وإعداداتها.
- **جهاز Mac:** اسمه وإصدارات التطبيقات ووقت آخر مزامنة وآخر خطأ، بعد حذف عناوين البريد الإلكتروني.
- **الوصول عن بُعد:** ثلاثة سجلات صغيرة، موضّحة أدناه.

يحتفظ التطبيق بنسخة على iPhone أو iPad ليعمل من دون إنترنت. وتبقى الميزانية الشهرية على ذلك الجهاز. وإذا حذفت بيانات iCloud من التطبيق، فإنه يحتفظ أيضًا على ذلك الجهاز ببصمة رقمية لمعرّف حسابك على iCloud وبوقت الحذف، ليعرف الحساب الذي يخصه الحذف ويتجاهل التنبيهات الأقدم.

إذا تابعت خدمات في نشاط مباشر، يبقى على ذلك الجهاز اختيارك وإعداداته ومواعيد العودة التي أُعلنت وما إذا كان iOS قد أنهى النشاط المباشر. وعند متابعة خدمات، يحتفظ التطبيق أيضًا على ذلك الجهاز ببصمة رقمية لمعرّف حسابك على iCloud، ليعرف الحساب الذي تخصه.

إذا أرسل CodexBar بيانات لا يستطيع NisabBridge قراءتها كاملة، يحفظها في ملف على جهاز Mac لنحو 30 يومًا للمساعدة على معرفة السبب. قد يتضمن الملف بريد حسابك. لا يُرسل الملف إلى أي جهة إلا إذا أرسلته بنفسك.

### الوصول عن بُعد

يطلب زر «المزامنة الآن» في التطبيق من جهاز Mac أن يزامن، عبر قاعدة بياناتك الخاصة في iCloud. وما دام الوصول عن بُعد مفعّلًا، يبحث NisabBridge فيها عن طلب جديد كل 30 ثانية تقريبًا. لا يمكن للطلب أن يطلب شيئًا غير المزامنة.

| السجل | ما يتضمنه | متى يُحفظ |
| --- | --- | --- |
| جهاز Mac | اسمه، ومعرّف عشوائي، وإصدار NisabBridge، وهل الوصول عن بُعد مفعّل، ومعرّف آخر طلب استلمه، ووقت الحفظ | عند فتح NisabBridge، أو تغيّر أي من هذه البيانات، أو مرور يوم |
| جهاز iPhone أو iPad | الاسم الذي يعطيه iOS للتطبيق (غالبًا «iPhone» أو «iPad» فقط)، ونوع الجهاز، وإصدار iOS أو iPadOS، وإصدار Nisab، ومعرّف تعطيه Apple للتطبيق على ذلك الجهاز، ووقت الحفظ | عند فتح Nisab، مرة كل ساعة تقريبًا على الأكثر ما لم يتغيّر أحد الإصدارات |
| طلب المزامنة | معرّف عشوائي ووقت الطلب | عند الضغط على «المزامنة الآن» |

يُحفظ سجل جهاز Mac وسجل جهاز iPhone أو iPad حتى عند إيقاف الوصول عن بُعد.

## كيف تُستخدم البيانات

لعرض استخدامك، والمزامنة عندما تطلبها، وإرسال التنبيهات إليك فقط. لا إعلانات في Nisab ولا أدوات تحليل ولا تتبّع، ولا تُباع بياناتك.

## من يستطيع رؤيتها

أنت، على أي جهاز iPhone أو iPad أو Mac يستخدم حسابك على iCloud. ليس لدى المطوّر خادم، ولا يستطيع قراءة قاعدة بياناتك الخاصة في iCloud. تخزّنها Apple ضمن iCloud وفق [سياسة الخصوصية لدى Apple](https://www.apple.com/legal/privacy/).

أثناء متابعة خدمة، يظهر اسمها ونسب استخدامها ومواعيد إعادة تعيينها على شاشة القفل وفي Dynamic Island. وقد يعرضها iOS أيضًا على Apple Watch وعلى جهاز Mac وفي CarPlay. يستطيع قراءتها كل من يرى هذه الشاشات. أوقف المتابعة لإزالتها.

يتصل NisabBridge بموقع GitHub مرة في اليوم تقريبًا للتحقق من تحديثاته، وعندما تتحقق من التحديثات بنفسك أو تثبّت تحديثًا أو تثبّت CodexBar. يرسل التحقق من التحديثات إصدار NisabBridge ولغة جهاز Mac، ويرى GitHub عنوان IP الخاص بك كما في أي طلب ويب. ولا يرسل حسابك أو اسمك أو معرّف جهازك، ولا يقبل ملفات تعريف الارتباط (cookies). ولا يثبّت NisabBridge أي تحديث إلا بعد موافقتك. لإيقاف التحقق اليومي، أوقف «التحقق من التحديثات تلقائيًا» في إعدادات NisabBridge. وتفتح الروابط في التطبيق وفي NisabBridge، مثل سياسة الخصوصية والدعم، موقع GitHub في المتصفح. يتلقى GitHub عندها طلب ويب عاديًا وفق [بيان الخصوصية الخاص به](https://docs.github.com/site-policy/privacy-policies/github-privacy-statement).

CodexBar تطبيق منفصل لمطوّر آخر، ويتصل بخدمات الذكاء الاصطناعي وفق شروطه وشروطها.

إذا شاركت صورة استخدامك، فإنها تصل إلى من ترسلها إليه، وتعرض الإجماليات وأسماء الاشتراكات والنماذج، من دون البريد الإلكتروني للحساب أو اسم المؤسسة.

إذا وافقت في إعدادات جهازك على مشاركة بيانات الأعطال مع مطوّري التطبيقات، أو أرسلت ملاحظات عبر TestFlight، تنقلها Apple إلى المطوّر، وتُستخدم لإصلاح المشكلات فقط. وإذا راسلت الدعم، تُستخدم رسالتك للرد عليك فقط.

## مدة الاحتفاظ

- سجل الحدود: نحو 30 يومًا.
- التنبيهات: نحو 90 يومًا.
- التكلفة: حتى 365 يومًا، وتُستبدل مع كل مزامنة.
- سجلات أجهزة Mac وiPhone وiPad الخاصة بالوصول عن بُعد: حتى يمر 90 يومًا من دون تحديثها. ولا يحذف جهاز Mac سجله الخاص أبدًا.
- طلب المزامنة: يُحفظ آخر طلب فقط، حتى يستبدله الطلب التالي أو تحذفه. ويتجاهل جهاز Mac أي طلب مضى عليه أكثر من 5 دقائق.
- غير ذلك: حتى يُستبدل أو تحذفه.

تُحذف البيانات القديمة أثناء عمل NisabBridge.

## خياراتك

- **إيقاف الإشعارات** من تطبيق الإعدادات في أي وقت.
- **إيقاف الوصول عن بُعد:** في إعدادات NisabBridge على جهاز Mac، أوقف «السماح بالوصول عن بُعد من iPhone أو iPad». يتوقف جهاز Mac هذا عن البحث عن الطلبات، لكنه يستمر في المزامنة من نفسه، وتظل أجهزتك تعرض بياناتك.
- **منع جهاز من قراءة بياناتك:** احذف Nisab منه، أو سجّل الخروج من iCloud عليه. إذا سجّلت الخروج فقط، فستبقى النسخة الموجودة عليه حتى تحذف Nisab أو تمسح البيانات المؤقتة. لا يكفي زر «إزالة من القائمة» في إعدادات NisabBridge، فهو يحذف سجل الجهاز فقط: يظل الجهاز قادرًا على قراءة بياناتك، ويعود إلى القائمة عند فتح Nisab عليه.
- **إيقاف المزامنة:** اختر «إنهاء Nisab Bridge» (Quit Nisab Bridge) من قائمته على جهاز Mac، ثم احذف NisabBridge من مجلد التطبيقات، لأنه يُفتح مجددًا عند تسجيل الدخول إذا أنهيته فقط.
- **مسح النسخة الموجودة على الجهاز:** استخدم «مسح البيانات المؤقتة» في إعدادات التطبيق. وتعود هذه البيانات ما دامت بيانات iCloud موجودة.

### حذف كل البيانات

اتبع هذا الترتيب، لأن NisabBridge والتطبيق يحفظان سجلات جديدة عند فتحهما.

1. **أوقف المزامنة** على كل جهاز Mac عليه NisabBridge، كما هو موضّح أعلاه. لا تحذف هذه الخطوة أي بيانات. ثم انتظر بضع دقائق حتى تظهر آخر السجلات المحفوظة في iCloud.
2. **احذف Nisab من كل أجهزتك ما عدا جهاز iPhone أو iPad واحدًا**، ومن أي جهاز Mac يعمل عليه تطبيق iPhone. أي جهاز يبقى عليه Nisab قد يحفظ إعدادات التنبيهات وسجل الجهاز من جديد.
3. **احذف بيانات iCloud:** على ذلك الجهاز الأخير، افتح Nisab، واضغط الإعدادات، ثم «حذف البيانات من iCloud». اترك Nisab مفتوحًا حتى يخبرك بأن البيانات حُذفت، وقد يستغرق ذلك بضع دقائق. تمسح هذه الخطوة كل السجلات المذكورة في هذه الصفحة، لجميع أجهزتك، ولا يمكن التراجع عنها.
4. **احذف Nisab من الجهاز الأخير.** حذف التطبيق يمسح النسخة الموجودة على الجهاز والميزانية الشهرية وإعدادات التطبيق.
5. **احذف الملفات من كل جهاز Mac:** احذف المجلد `NisabBridge` من `~/Library/Application Support`، والمجلد `com.SamuraiStudios.NisabBridge` من `~/Library/Caches` ومن `~/Library/Caches/CloudKit` ومن `~/Library/HTTPStorages`، والملف `com.SamuraiStudios.NisabBridge.plist` من `~/Library/Preferences`. وإذا كان تطبيق iPhone يعمل على جهاز Mac هذا، فاحذف أيضًا المجلد `group.com.SamuraiStudios.Nisab` من `~/Library/Group Containers`. تمسح هذه الخطوة بيانات CodexBar المحفوظة والقراءات المحفوظة لحساب التنبيهات ونسخ بيانات التكلفة والتحديثات المنزّلة وإعدادات NisabBridge والمعرّف العشوائي لجهاز Mac.

قد تظل نسخة أقدم موجودة في النسخ الاحتياطية لأجهزتك، مثل نسخ iCloud الاحتياطي أو Time Machine، حتى تحذفها.

## الأطفال

تطبيق Nisab غير موجّه إلى الأطفال، ولا يجمع عن قصد بيانات أي شخص.

## التغييرات والتواصل

تظهر التغييرات في هذه الصفحة بتاريخ جديد. للأسئلة: nisab.support@gmail.com

</div>
