"""Every sentence of the page, in both languages. `{…}` is filled in by make.py."""

CLONE = "git clone --depth 1 https://github.com/{repo}.git ~/RollCredits\n~/RollCredits/install.sh"

FA = {
    "lang": "fa", "dir": "rtl", "other_lang": "en", "other_name": "English",
    "title_tail": "دانلود و نصب",
    "lead": "یک بازی برای یاد گرفتن فیلم‌سازی با خودِ فیلم ساختن: ۳۱ شغل، ۱۰۸ درس و پنج فیلم‌نامه که از انتخاب بازیگر تا اکران دست خودت است.",
    "hero_alt": "صحنه‌ای از بازی: دو بازیگر کنار ماشین در کویر، نزدیک غروب",
    "nav_install": "نصب", "nav_new": "تازه‌ها", "nav_tested": "آزمون‌ها",
    "download_button": "دانلود برای مک", "other_devices": "نصب روی آیفون و آیپد",
    "build_line": "نسخه‌ی <bdi>{version}</bdi>، {date}، {size} مگابایت. مک با تراشه‌ی اپل و macOS 14 یا جدیدتر.",
    "no_build": "نسخه‌ی مک بعد از اولین آزمونِ کامل همین‌جا می‌آید.",
    "pictures_label": "عکس‌هایی از بازی",
    "pictures": [("alley", "شب، بعد از باران. نور، دود و خیسی زمین را خودت می‌چینی."), ("office", "هر لنز و هر دیافراگم همان کاری را می‌کند که سر صحنه می‌کند."),
                 ("lighting", "درس نورپردازی روی مک"), ("board", "فیلم خودت: هر کاری را که نخواهی، گروه انجام می‌دهد.")],
    "install_title": "نصب", "install_lead": "بازی رایگان است، حساب نمی‌خواهد و به اینترنت وصل نمی‌شود.",
    "sheets": [
        ("blue", "مک", "مک با تراشه‌ی اپل، macOS 14 یا جدیدتر", [
            "فایل را از دکمه‌ی بالای صفحه دانلود کن، بازش کن و <b>Roll Credits</b> را به پوشه‌ی Applications ببر.",
            "بازی را باز کن. macOS می‌گوید نمی‌تواند سازنده‌اش را تأیید کند، چون این نسخه با حساب پولیِ توسعه‌دهنده‌ی اپل امضا نشده است. پنجره را ببند.",
            "برو به <b>System Settings &gt; Privacy &amp; Security</b>، پایین صفحه در بخش Security دکمه‌ی <b>Open Anyway</b> را بزن و رمز مک را وارد کن. این دکمه حدود یک ساعت بعد از اولین تلاش می‌ماند.",
            "از دفعه‌ی بعد مثل هر برنامه‌ی دیگری باز می‌شود.",
        ], "فقط وقتی این کار را بکن که به این صفحه اعتماد داری. <a href=\"https://support.apple.com/guide/mac-help/mh40616/mac\">توضیح خود اپل</a>."),
        ("pink", "آیفون و آیپد", "iOS یا iPadOS 17 به بالا، یک مک با Xcode 26 یا جدیدتر و <a href=\"https://github.com/yonaskolb/XcodeGen\">XcodeGen</a>، کابل، و یک Apple Account معمولی و رایگان", [
            "در ترمینال مک این دو خط را بزن. آخرین نسخه را می‌گیرد و پروژه را در Xcode باز می‌کند:<pre>{clone}</pre>",
            "بار اول: در <b>Xcode &gt; Settings &gt; Apple Accounts</b> با Apple Account خودت وارد شو.",
            "بار اول: روی <b>RollCredits</b> در بالای ستون چپ بزن، برو به <b>Signing &amp; Capabilities</b> و در Team اسم خودت را انتخاب کن.",
            "آیفون یا آیپد را با کابل وصل کن و روی آن <b>Trust</b> را بزن.",
            "روی دستگاه، در <b>Settings &gt; Privacy &amp; Security</b>، <b>Developer Mode</b> را روشن کن. دستگاه یک بار خاموش و روشن می‌شود و بعد تأیید می‌خواهد.",
            "بالای پنجره‌ی Xcode دستگاهت را انتخاب کن و دکمه‌ی <b>Run</b> را بزن.",
            "اگر دستگاه نوشت Untrusted Developer، در <b>Settings &gt; General &gt; VPN &amp; Device Management</b> اسم خودت را بزن و <b>Trust</b> را انتخاب کن.",
        ], "با حساب رایگان، بازی <a href=\"https://developer.apple.com/support/compare-memberships/\">هفت روز</a> باز می‌شود. بعد از آن دوباره وصل کن و Run را بزن؛ پیشرفتت سر جایش می‌ماند. هر حساب رایگان هم‌زمان تا سه دستگاه را می‌پذیرد، پس اگر آیفون و آیپد خانواده بیشتر است، هر کس با Apple ID خودش نصب کند. Xcode بار اول برای هر دستگاه چند گیگابایت فایل برمی‌دارد، پس حدود ۱۲ گیگابایت جای خالی داشته باش."),
        ("yellow", "اپل تی‌وی و ویژن پرو", "tvOS 17 یا visionOS 1 به بالا، بقیه مثل آیفون", [
            "سه قدم اول آیفون را برو.",
            "در Xcode از منوی دستگاه‌ها <b>Manage Devices</b> را بزن، بعد <b>+</b> و <b>Pair Nearby Device</b>. روی تلویزیون <b>Settings &gt; Remotes and Devices &gt; Remote App and Devices</b> و روی ویژن پرو <b>Settings &gt; General &gt; Remote Devices</b> را باز کن.",
            "عددی را که دستگاه نشان می‌دهد در مک وارد کن، دستگاه را انتخاب کن و <b>Run</b> را بزن.",
        ], ""),
    ],
    "new_title": "تازه‌ها", "new_lead": "هر تغییری که در همه‌ی آزمون‌ها قبول شود، خودش به این فهرست و به دانلود بالا می‌رسد.",
    "nothing_new": "هنوز نسخه‌ای بیرون نیامده.", "small_things": "ایرادهای کوچک برطرف شد.",
    "tested_title": "چی کجا آزمون شده", "tested_lead": "آزمون‌های «همین نسخه» با هر تغییر دوباره اجرا می‌شوند. اگر یکی رد شود، دانلود قبلی سر جایش می‌ماند.",
    "col_device": "دستگاه", "col_what": "چی اجرا شد", "col_when": "کِی", "this_build": "همین نسخه",
    "untested": "همه‌ی این‌ها روی مک واقعی و دستگاه‌های شبیه‌سازی‌شده بوده. روی آیفون، آیپد، اپل تی‌وی و ویژن پروی واقعی، و با ژیروسکوپ و لرزش، هنوز امتحان نشده.",
    "footer": "<a href=\"https://github.com/{repo}\">کد بازی</a> باز است. بازیگرها از Microsoft Rocketbox و صحنه‌ها از Poly Haven؛ <a href=\"https://github.com/{repo}/blob/main/THIRD_PARTY.md\">فهرست کامل</a>.",
}

EN = {
    "lang": "en", "dir": "ltr", "other_lang": "fa", "other_name": "فارسی",
    "title_tail": "download and install",
    "lead": "Learn filmmaking by making films: 31 jobs, 108 lessons, and five scripts that are yours from casting to release.",
    "hero_alt": "A scene from the game: two actors by a car in the desert, close to sunset",
    "nav_install": "Install", "nav_new": "What’s new", "nav_tested": "Tests",
    "download_button": "Download for Mac", "other_devices": "Install on iPhone and iPad",
    "build_line": "Version {version}, {date}, {size} MB. For a Mac with Apple silicon and macOS 14 or later.",
    "no_build": "The Mac version appears here after the first complete test.",
    "pictures_label": "Pictures from the game",
    "pictures": [("alley", "Night, after the rain. The light, the smoke and the wet ground are yours to set."), ("office", "Every lens and every stop does what it does on a real set."),
                 ("lighting", "A lighting lesson on a Mac"), ("board", "Your own film: the company does every job you leave open.")],
    "install_title": "Install", "install_lead": "The game is free, needs no account and never goes online.",
    "sheets": [
        ("blue", "Mac", "Apple silicon, macOS 14 or later", [
            "Download the file with the button above, open it, and move <b>Roll Credits</b> to your Applications folder.",
            "Open the game. macOS says it cannot verify who made it, because this version is not signed with a paid Apple developer account. Close that window.",
            "Go to <b>System Settings &gt; Privacy &amp; Security</b>, scroll to Security, click <b>Open Anyway</b> and enter your Mac’s password. The button stays for about an hour after the first try.",
            "From then on it opens like any other app.",
        ], "Do this only if you trust this page. <a href=\"https://support.apple.com/guide/mac-help/mh40616/mac\">What Apple says about it</a>."),
        ("pink", "iPhone and iPad", "iOS or iPadOS 17 or later, a Mac with Xcode 26 or later and <a href=\"https://github.com/yonaskolb/XcodeGen\">XcodeGen</a>, a cable, and an ordinary free Apple Account", [
            "Enter these two lines in Terminal on the Mac. They fetch the newest version and open the project in Xcode:<pre>{clone}</pre>",
            "First time: sign in with your Apple Account under <b>Xcode &gt; Settings &gt; Apple Accounts</b>.",
            "First time: click <b>RollCredits</b> at the top of the left column, go to <b>Signing &amp; Capabilities</b> and choose yourself under Team.",
            "Connect the iPhone or iPad with a cable and tap <b>Trust</b> on it.",
            "On the device, turn on <b>Developer Mode</b> under <b>Settings &gt; Privacy &amp; Security</b>. It restarts once and then asks you to confirm.",
            "Pick your device at the top of the Xcode window and press <b>Run</b>.",
            "If the device says Untrusted Developer, tap your name under <b>Settings &gt; General &gt; VPN &amp; Device Management</b> and choose <b>Trust</b>.",
        ], "With a free account the game opens for <a href=\"https://developer.apple.com/support/compare-memberships/\">seven days</a>. Then connect the device and press Run again; your progress stays. One free account takes up to three devices at a time, so a family with more than that uses an Apple ID for each person. The first time, Xcode copies several GB from each device, so keep about 12 GB free."),
        ("yellow", "Apple TV and Vision Pro", "tvOS 17 or visionOS 1 or later, the rest as for iPhone", [
            "Take the first three steps for iPhone.",
            "In Xcode’s device menu choose <b>Manage Devices</b>, then <b>+</b> and <b>Pair Nearby Device</b>. On the TV open <b>Settings &gt; Remotes and Devices &gt; Remote App and Devices</b>, on Vision Pro <b>Settings &gt; General &gt; Remote Devices</b>.",
            "Enter the number that the device shows on the Mac, pick the device and press <b>Run</b>.",
        ], ""),
    ],
    "new_title": "What’s new", "new_lead": "Every change that passes all tests arrives in this list, and in the download above, by itself.",
    "nothing_new": "No version is out yet.", "small_things": "Small things were put right.",
    "tested_title": "What was tested where", "tested_lead": "Rows that say “this version” run again with every change. If one fails, the last good download stays.",
    "col_device": "Device", "col_what": "What ran", "col_when": "When", "this_build": "This version",
    "untested": "All of this ran on real Macs and on simulated devices. It has not been tried on a real iPhone, iPad, Apple TV or Vision Pro, nor with the gyroscope or haptics.",
    "footer": "<a href=\"https://github.com/{repo}\">The code</a> is open. Actors from Microsoft Rocketbox, sets from Poly Haven; <a href=\"https://github.com/{repo}/blob/main/THIRD_PARTY.md\">the full list</a>.",
}
