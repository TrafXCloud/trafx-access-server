# TrafX Access Server

**ساخت [TrafX Cloud](https://trafx.cloud)** · تلگرام: [@trafxcloud](https://t.me/trafxcloud) · [English](#english)

سرور دسترسی (پراکسی و VPN) که ورود کاربرها را از **پنل RADIUS** شما می‌گیرد: کاربر با همان نام کاربری و رمزی که
در پنل دارد وصل می‌شود، و ورود، ثبت حجم مصرفی، محدودیت سرعت، زمان و قطع کاربر همه از پنل کنترل می‌شود.
روی **میکروتیک (کانتینر RouterOS 7)** یا **سرور لینوکس (Docker)** نصب می‌شود. **رایگان و بدون لایسنس.**

> **با هر پنلی که RADIUS دارد کار می‌کند.** این سرور فقط از RADIUS استاندارد (RFC 2865، 2866، 5176) استفاده
> می‌کند و به پنل خاصی وابسته نیست: TrafX Radius، پنل‌های بر پایه‌ی FreeRADIUS و هر پنل دیگری که بتوانید در آن یک
> NAS (کلاینت RADIUS) تعریف کنید. جزئیات در [سازگاری با پنل‌ها](#compat).

## فهرست

- [این سرور چه می‌دهد](#features)
- [قبل از شروع: چه چیزهایی لازم است](#requirements)
- [قدم ۱: تعریف NAS در پنل](#step1)
- [قدم ۲ (الف): نصب روی میکروتیک، قدم به قدم](#mikrotik)
  - [OpenConnect](#ocserv) · [لوکیشن‌ها](#locations) · [ساب‌دامین هر لوکیشن](#subdomains) · [IKEv2](#ikev2) · [انتخاب سرویس‌ها و گواهی](#services) · [کارهای دیگر](#mt-more) · [آپدیت، برگشت و حذف](#mt-update)
- [قدم ۲ (ب): نصب روی سرور لینوکس](#linux)
- [قدم ۳: تست و اتصال کاربر](#step3)
- [چک‌لیست آخر](#final)
- [سازگاری با پنل‌ها](#compat)
- [مشکلات رایج](#troubleshooting)
- [ایمیج‌ها و شرایط استفاده](#images)
- [حمایت مالی](#donate)

<a id="features"></a>

## این سرور چه می‌دهد

| سرویس | پورت | به چه درد می‌خورد |
|---|---|---|
| SOCKS5 | 1080 TCP + UDP | تلگرام (حتی تماس صوتی و تصویری)، مرورگر، هر برنامه‌ای که SOCKS دارد |
| HTTP پراکسی | همان 1080 | پراکسی ویندوز، مک، iOS، اندروید و مرورگرها (اختیاری) |
| HTTPS پراکسی | همان 1080 | مثل HTTP ولی رمزنگاری‌شده؛ رمز کاربر در مسیر دیده نمی‌شود (اختیاری، دامنه لازم است) |
| OpenConnect / AnyConnect | 443 TCP + UDP | VPN کامل (همه‌ی ترافیک گوشی یا کامپیوتر)، چند لوکیشن روی یک دامنه (اختیاری) |
| IKEv2 | 500 و 4500 UDP | VPN خود گوشی و ویندوز، بدون نصب برنامه: آیفون، مک، اندروید ۱۱ به بالا، ویندوز (اختیاری، دامنه لازم است) |

سه سرویس اصلی (SOCKS5، OpenConnect و IKEv2) را می‌شود **تکی، دوتایی یا هر سه با هم** اجرا کرد: [انتخاب سرویس‌ها](#services).

- یک کاربر با چند برنامه و چند اتصال از یک IP = **یک نشست** در پنل؛ پس محدودیت «تعداد کاربر همزمان» پنل درست کار می‌کند.
- حجم دقیق، محدودیت سرعت (**Mikrotik-Rate-Limit**، با تغییر لحظه‌ای از پنل)، **Session-Timeout** و **قطع کاربر از پنل**.
- کاربر به شبکه‌ی داخلی سرور و پورت 25 (ارسال ایمیل اسپم) دسترسی ندارد؛ رمز اشتباه و تلاش زیاد محدود می‌شود.
- ترافیک کاربرها می‌تواند از یک تونل (GRE، WireGuard، L2TP، ...) بیرون برود یا مستقیم؛ در OpenConnect هر لوکیشن از تونل خودش.

<a id="requirements"></a>

## قبل از شروع: چه چیزهایی لازم است

1. **یک پنل RADIUS** (هر پنلی، [سازگاری](#compat)) و **آی‌پی آن**. سرور شما باید بتواند به پورت‌های
   UDP 1812 و 1813 پنل وصل شود.
2. **یکی از این دو:**
   - میکروتیک با RouterOS 7 (CHR یا روتر با پردازنده‌ی x86_64، arm64 یا arm)، یا
   - یک سرور لینوکس (Ubuntu پیشنهاد می‌شود) با دسترسی root.
3. **آی‌پی عمومی** همان روتر یا سرور.
4. فقط برای OpenConnect، IKEv2 و HTTPS: **یک دامنه یا ساب‌دامنه** (مثلاً `oc.example.com`) که رکورد A آن به آی‌پی روتر یا
   سرور اشاره کند. در Cloudflare حتماً ابر نارنجی (Proxy) را خاموش کنید.

در مثال‌های این راهنما این مقدارها را فرض کرده‌ایم؛ مقدارهای خودتان را جایگزین کنید:

| چیز | مقدار مثال |
|---|---|
| آی‌پی پنل | `203.0.113.10` |
| آی‌پی عمومی روتر یا سرور | `198.51.100.20` |
| secret (رمز مشترک پنل و سرور) | `Xk29fhQe8LmvP0wz3Tn7` |
| دامنه‌ی OpenConnect | `oc.example.com` |
| یک کاربر پنل | نام کاربری `ali`، رمز `1234abcd` |

<a id="step1"></a>

## قدم ۱: تعریف NAS در پنل

در پنل یک **NAS** (در بعضی پنل‌ها «سرور»، «روتر» یا «RADIUS Client») بسازید:

| فیلد | مقدار | مثال |
|---|---|---|
| IP | آی‌پی عمومی روتر یا سرور | `198.51.100.20` |
| Secret | یک رمز بلند و تصادفی (حداقل ۸ کاراکتر، بهتر ۲۰ کاراکتر، بدون فاصله و علامت `"`) | `Xk29fhQe8LmvP0wz3Tn7` |
| نوع | در TrafX Radius: `other`؛ در پنل‌های دیگر: `other` یا `mikrotik` یا هر گزینه‌ی عمومی | |

- اگر در پنل سرویس کاربرها به NAS خاص محدود است، این NAS را هم به سرویس اضافه کنید، وگرنه کاربر رد می‌شود.
- اگر پنل برای «قطع کاربر» پورت می‌خواهد، **3799** بدهید.
- برای ساختن یک secret تصادفی، این دستور را روی لینوکس یا مک بزنید:

```bash
openssl rand -hex 16
```

<a id="mikrotik"></a>

## قدم ۲ (الف): نصب روی میکروتیک، قدم به قدم

این بخش برای کسی نوشته شده که تا حالا با ترمینال میکروتیک کار نکرده است. قدم‌ها را به ترتیب و یکی‌یکی انجام
دهید. هر جا نوشته «خروجی باید این باشد»، قبل از رفتن به قدم بعد آن را با خروجی خودتان مقایسه کنید.

**خلاصه‌ی کار:** ابزار `trafx` را یک بار روی روتر بارگذاری می‌کنید. بعد هر کاری (نصب، OpenConnect، اضافه و
حذف لوکیشن) فقط یک خط دستور است.

<a id="mt-terminal"></a>

### ۲-۱. باز کردن ترمینال میکروتیک

1. برنامه‌ی **Winbox** را از [mikrotik.com/download](https://mikrotik.com/download) بگیرید و با نام کاربری
   مدیر روتر وصل شوید.
2. در منوی سمت چپ روی **New Terminal** بزنید. یک پنجره‌ی سیاه باز می‌شود که آخر آن چیزی شبیه این است:

   ```
   [admin@MikroTik] >
   ```

3. **هر خط دستور را جدا کپی کنید**، در ترمینال با کلیک راست و **Paste** (یا `Ctrl+V`) بگذارید و **Enter** را
   بزنید. صبر کنید تا دوباره `[admin@MikroTik] >` بیاید، بعد خط بعدی را بزنید.

> اگر SSH بلد هستید، با SSH هم می‌شود. دستورها همین‌ها هستند.

<a id="router-prep"></a>

### ۲-۲. چک کردن روتر (یک بار)

**نسخه و حافظه.** این را بزنید:

```
/system resource print
```

در خروجی این سه خط را نگاه کنید:

| خط | باید این باشد |
|---|---|
| `version` | با **7** شروع شود (مثلاً `7.24.6`). نسخه‌ی 6 کانتینر ندارد؛ اول RouterOS را به 7 ارتقا دهید. |
| `total-memory` | حداقل **512MiB**. 1GiB بهتر است. |
| `architecture-name` | یکی از `x86_64` (CHR و سرور مجازی)، `arm64` یا `arm`. روی `mipsbe`، `mmips` و `smips` کانتینر کار نمی‌کند. |

**بکاپ.** قبل از هر تغییر یک بکاپ بگیرید. اگر چیزی خراب شد، این فایل همه‌ی تنظیمات قبلی را دارد:

```
/export file=before-trafx
```

<a id="mt-tool"></a>

### ۲-۳. بارگذاری ابزار trafx

این سه خط را یکی‌یکی بزنید:

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/trafx.rsc" dst-path=trafx.rsc
```

```
/import file-name=trafx.rsc
```

```
/system scheduler add name=trafx-load start-time=startup on-event="/import file-name=trafx.rsc"
```

**خروجی باید این باشد:**

```
trafx loaded. In the terminal: :global trafx; $trafx help
```

- خط سوم باعث می‌شود ابزار بعد از هر ری‌استارت روتر خودش دوباره بارگذاری شود.
- اگر خط اول خطا داد (`failure`)، DNS یا اینترنت خود روتر کار نمی‌کند. این را بزنید و ببینید جواب می‌دهد:

  ```
  /ping github.com count=3
  ```

> **مهم:** هر دستور ابزار باید با `:global trafx;` شروع شود، مثل همه‌ی مثال‌های پایین. بدون آن، `$trafx`
> **بی‌صدا هیچ کاری نمی‌کند** و هیچ پیامی هم نمی‌دهد.

<a id="mt-container"></a>

### ۲-۴. روشن کردن کانتینر (یک بار)

**پکیج container.** این را بزنید:

```
:global trafx; $trafx install
```

- اگر پکیج نصب نباشد، ابزار **دستور دقیق دانلود را برای روتر شما چاپ می‌کند**. همان دو خطی را که چاپ کرده
  بزنید (`/tool fetch ...` و `/system reboot`). روتر ری‌استارت می‌شود. بعد دوباره با Winbox وصل شوید و ترمینال
  را باز کنید.
- اگر پکیج نصب باشد، یک چک‌لیست می‌بینید. برو سراغ خط بعد.

**اجازه‌ی کانتینر (device-mode).** این را بزنید:

```
/system device-mode update container=yes
```

حالا روتر **۵ دقیقه** منتظر تأیید شما می‌ماند:

| نوع روتر | کاری که باید بکنید |
|---|---|
| روتر سخت‌افزاری (hAP، RB، CCR، ...) | دکمه‌ی **reset** را **یک بار کوتاه** بزنید، یا برق روتر را قطع و وصل کنید. **دکمه را نگه ندارید**؛ نگه داشتن طولانی تنظیمات روتر را پاک می‌کند. |
| CHR (سرور مجازی) | از پنل شرکت سرور، VM را **کامل خاموش** کنید (Power off) و دوباره روشن کنید (Start). ری‌استارت معمولی کافی نیست. |

بعد از بالا آمدن روتر، این را بزنید:

```
/system device-mode print
```

**خروجی باید این خط را داشته باشد:**

```
container: yes
```

<a id="mt-install"></a>

### ۲-۵. نصب (SOCKS5)

اول [قدم ۱](#step1) (تعریف NAS در پنل) را انجام داده باشید. آی‌پی پنل و secret را لازم دارید.

**چک‌لیست (هیچ چیزی تغییر نمی‌کند).** آی‌پی پنل و secret خودتان را به جای مثال بگذارید:

```
:global trafx; $trafx install 203.0.113.10 Xk29fhQe8LmvP0wz3Tn7
```

هر خط یکی از این سه را دارد:

| کلمه | معنی |
|---|---|
| `OK` | درست است. |
| `ADD` | موقع نصب ساخته می‌شود. |
| `WARN` | مشکلی هست که **اول باید درست شود**. توضیح و راه حل در همان خط آمده است. |

**نصب.** اگر هیچ `WARN` نبود، همان دستور را با کلمه‌ی `apply` بزنید:

```
:global trafx; $trafx install apply 203.0.113.10 Xk29fhQe8LmvP0wz3Tn7
```

دانلود برنامه ۲ تا ۵ دقیقه طول می‌کشد. در این مدت ترمینال را نبندید. **خروجی آخر باید این باشد:**

```
trafx-socks: running. Log: /log print where message~"trafx"
trafx-socks: SOCKS5 198.51.100.20:1080 (TCP+UDP)
```

**بررسی.** این را بزنید:

```
:global trafx; $trafx list
```

باید `program: running` ببینید و جلوی `last panel answer` عبارت `accounting-on acknowledged by panel` آمده
باشد. یعنی پنل سرور را شناخته است. اگر این خط نبود، [مشکلات رایج](#troubleshooting) را ببینید.

<a id="mt-firewall"></a>

**فایروال روتر.** ابزار پورت‌ها را با NAT به برنامه می‌فرستد، ولی به قانون‌های فایروال شما دست نمی‌زند. ببینید
قانونی هست که ترافیک عبوری را می‌بندد:

```
/ip firewall filter print where chain=forward and action=drop
```

اگر چیزی نشان نداد، یا فقط قانون‌های پیش‌فرض میکروتیک را نشان داد (`drop invalid` و
`drop all from WAN not DSTNATed`)، کاری لازم نیست. اگر قانون دیگری دارید که همه چیز را می‌بندد، این دو خط را
بزنید تا قبل از آن اجازه داده شود:

```
/ip firewall filter add chain=forward action=accept connection-nat-state=dstnat comment="allow trafx in" place-before=[:pick [/ip firewall filter find where chain=forward] 0]
```

```
/ip firewall filter add chain=forward action=accept in-interface=br-trafx-socks comment="allow trafx out" place-before=[:pick [/ip firewall filter find where chain=forward] 0]
```

خط اول همه‌ی پورت‌هایی را که روی روتر با NAT فوروارد شده‌اند باز می‌کند، نه فقط پورت‌های این برنامه را.

**SOCKS5 آماده است.** برای تست برو به [قدم ۳](#step3). قدم‌های بعدی اختیاری هستند.

<a id="ocserv"></a>

### ۲-۶. OpenConnect / AnyConnect (اختیاری)

VPN کامل برای گوشی و کامپیوتر، با همان کاربرهای پنل. لازم دارید:

1. **یک دامنه یا ساب‌دامنه**، مثلاً `oc.example.com`. در DNS دامنه یک **رکورد A** بسازید که به آی‌پی عمومی
   روتر اشاره کند. اگر از Cloudflare استفاده می‌کنید، **ابر نارنجی را خاموش کنید** (DNS only، ابر خاکستری).
2. **پورت 443 و 80 روتر آزاد باشند.** این را بزنید:

   ```
   /ip service print where !disabled and (port=443 or port=80)
   ```

   اگر چیزی نشان داد، آن سرویس را به پورت دیگری ببرید. مثال برای `www` (صفحه‌ی وب روتر) و `www-ssl`:

   ```
   /ip service set www port=8080
   ```

   ```
   /ip service set www-ssl port=8443
   ```

**روشن کردن.** دامنه و ایمیل خودتان را بگذارید. ایمیل فقط برای گواهی Let's Encrypt است:

```
:global trafx; $trafx oc apply oc.example.com you@example.com
```

- ابزار اول چک می‌کند دامنه واقعاً به آی‌پی روتر اشاره کند. اگر نکند، **هیچ چیزی تغییر نمی‌کند** و پیام خطا
  دلیلش را می‌گوید.
- دانلود و گرفتن گواهی چند دقیقه طول می‌کشد. بعد لاگ گواهی را ببینید؛ باید `certificate ok` و اسم دامنه‌ی شما
  آمده باشد:

  ```
  /log print where message~"certificate"
  ```

- گواهی خودکار تمدید می‌شود. برای همین پورت 80 باید همیشه آزاد و باز بماند.

<a id="locations"></a>

### ۲-۷. لوکیشن‌ها: خروج از کشورهای مختلف (اختیاری)

هر **لوکیشن** یعنی کاربرهای OpenConnect از یک تونل خاص بیرون بروند، مثلاً تونل آلمان. کاربر در اپ از منوی
**Group** کشور را انتخاب می‌کند.

**پیش‌نیاز:** تونل را از قبل روی روتر ساخته باشید (GRE، WireGuard، L2TP، ...). ابزار تونل نمی‌سازد. خروجی هر
لوکیشن یکی از این دو است:

- **اسم یک routing table** که route پیش‌فرض آن به تونل می‌رود. اسم‌ها را با این دستور ببینید:

  ```
  /routing table print
  ```

- **اسم خود اینترفیس تونل** (برای تونل نقطه‌به‌نقطه مثل GRE یا WireGuard). ابزار جدول و route را خودش می‌سازد.
  اسم اینترفیس‌ها را با این دستور ببینید:

  ```
  /interface print
  ```

**اضافه کردن.** اول خروجی، بعد اسمی که کاربر می‌بیند:

```
:global trafx; $trafx location add to-de Germany
```

```
:global trafx; $trafx location add wg-uk "United Kingdom"
```

- اسمی که فاصله دارد را داخل `" "` بنویسید.
- پرچم کشور خودکار کنار اسم می‌آید.
- بعد از اضافه کردن، برنامه ری‌استارت می‌شود. کاربرهای وصل چند ثانیه قطع و دوباره وصل می‌شوند.

**حذف.** شناسه‌ی لوکیشن (ستون اول در `$trafx list`):

```
:global trafx; $trafx location del de
```

**اسم ورودی بدون لوکیشن.** کاربری که کشور انتخاب نکند، از اینترنت خود روتر بیرون می‌رود. اسمش در منو پیش‌فرض
`Default` است. مثلاً برای `Iran`:

```
:global trafx; $trafx location default Iran
```

اگر نمی‌خواهید چنین ورودی‌ای باشد و اولین لوکیشن پیش‌فرض شود، به جای اسم `none` بنویسید.

<a id="subdomains"></a>

### ۲-۸. ساب‌دامین جدا برای هر لوکیشن (اختیاری)

هر لوکیشن می‌تواند آدرس خودش را داشته باشد، مثلاً `de.example.com`. کاربری که با این آدرس وصل شود، **بدون
انتخاب از منو مستقیم به آلمان می‌رود**. برای مشتری‌هایی که از قبل آدرس هر کشور را دارند، همین کافی است.

1. برای هر ساب‌دامین یک **رکورد A** به آی‌پی روتر بسازید (در Cloudflare ابر خاکستری).
2. OpenConnect با دامنه و ایمیل روشن باشد ([۲-۶](#ocserv)).
3. ساب‌دامین را به لوکیشن بدهید:

   ```
   :global trafx; $trafx location host de de.example.com
   ```

   یا موقع ساختن لوکیشن، آدرس را آخر خط بنویسید:

   ```
   :global trafx; $trafx location add to-de Germany de.example.com
   ```

- ابزار قبل از هر تغییری چک می‌کند ساب‌دامین به آی‌پی روتر اشاره کند. اگر نکند، چیزی عوض نمی‌شود.
- گواهی هر آدرس خودکار گرفته و تمدید می‌شود ([جدا یا مشترک](#certs)).
- برداشتن ساب‌دامین: `$trafx location host de none`.
- ساب‌دامین به برنامه‌ی **نسخه‌ی 0.6.0 یا جدیدتر** نیاز دارد. نسخه در خط `program` در خروجی `$trafx list`
  آمده است. برای گرفتن آخرین نسخه: `$trafx update`.

**دو حالت برای لوکیشن‌ها:**

| حالت | دستور | کاربر چه می‌بیند |
|---|---|---|
| **group** (پیش‌فرض) | `:global trafx; $trafx oc mode group` | با دامنه‌ی اصلی منوی کشورها را می‌بیند. با ساب‌دامین هر کشور مستقیم به همان کشور می‌رود. |
| **host** | `:global trafx; $trafx oc mode host` | منوی کشورها نیست. هر کشور فقط با ساب‌دامین خودش وصل می‌شود. دامنه‌ی اصلی همان ورودی بدون لوکیشن است. |

در حالت `host` همه‌ی لوکیشن‌ها باید ساب‌دامین داشته باشند. ابزار تا وقتی این‌طور نباشد اجازه‌ی تغییر حالت را
نمی‌دهد.

<a id="ikev2"></a>

### ۲-۹. IKEv2: VPN خود گوشی و ویندوز (اختیاری، نسخه‌ی 0.7.0 به بعد)

کاربر برنامه‌ای نصب نمی‌کند؛ با VPN داخلی آیفون، مک، اندروید ۱۱ به بالا و ویندوز و همان نام کاربری و رمز پنل وصل
می‌شود. OpenConnect لازم نیست روشن باشد. لازم دارید:

1. **یک دامنه یا ساب‌دامنه**، مثلاً `ike.example.com`، با رکورد A به آی‌پی عمومی روتر (Cloudflare: ابر خاکستری).
2. **پنلی که EAP-MSCHAPv2 را بپذیرد.** TrafX Radius و FreeRADIUS با ماژول EAP این را دارند.
3. **پورت 80 آزاد** برای گواهی، مثل [۲-۶](#ocserv).
4. **IPsec خود روتر خاموش باشد**، چون همان پورت‌ها (UDP 500 و 4500) را می‌خواهد. این دو را بزنید:

   ```
   /ip ipsec peer print where !disabled
   ```

   ```
   /interface l2tp-server server print
   ```

   اولی نباید چیزی نشان بدهد. در دومی، اگر `enabled: yes` است، `use-ipsec` باید `no` باشد. تونل‌های GRE یا
   WireGuard بدون IPsec مشکلی ندارند.

**روشن کردن.** دامنه و ایمیل خودتان را بگذارید:

```
:global trafx; $trafx ikev2 apply ike.example.com you@example.com
```

ابزار قبل از هر تغییری دامنه، پورت‌ها و IPsec روتر را چک می‌کند. اگر مشکلی باشد، چیزی عوض نمی‌شود و دلیلش را
می‌نویسد.

**بررسی.** چند دقیقه بعد این را بزنید:

```
/log print where message~"IKEv2|certificate"
```

باید `certificate ok: ike.example.com` و `IKEv2 ready` را ببینید. در `$trafx list` هم خط
`IKEv2: ike.example.com (UDP 500, 4500)` می‌آید. حالا [دستگاه را وصل کنید](#ikev2-clients).

**خروج از یک تونل.** کاربرهای IKEv2 از اول همان خروجی ورودی بدون لوکیشن OpenConnect (یا SOCKS5) را می‌گیرند. برای
عوض کردن، اسم جدول را بدهید؛ `none` یعنی مستقیم:

```
:global trafx; $trafx ikev2 exit to-uk
```

**سرعت.** سرعتی که پنل برای هر کاربر گذاشته خودش اعمال می‌شود و تغییرش در پنل همان لحظه، بدون قطع شدن کاربر،
اثر می‌کند. خاموش کردن (روشن کردن با `on`):

```
:global trafx; $trafx ikev2 speed off
```

**لوکیشن.** منوی کشور و ساب‌دامین هر کشور فقط برای OpenConnect است؛ همه‌ی کاربرهای IKEv2 یک خروجی دارند.

<a id="services"></a>

### ۲-۱۰. انتخاب سرویس‌ها: تکی، دوتایی یا هر سه (نسخه‌ی 0.7.0 به بعد)

[نصب](#mt-install) همیشه با SOCKS5 شروع می‌شود. بعد هر سرویسی را که می‌خواهید روشن و هر کدام را که نمی‌خواهید
خاموش کنید. هر سرویس دامنه‌ی خودش را دارد و رکورد A آن باید به آی‌پی روتر باشد (Cloudflare: ابر خاکستری).

**فقط SOCKS5:** بعد از نصب کار دیگری لازم نیست.

**فقط OpenConnect (سیسکو):**

```
:global trafx; $trafx oc apply oc.example.com you@example.com
```

```
:global trafx; $trafx socks off
```

**فقط IKEv2:**

```
:global trafx; $trafx ikev2 apply ike.example.com you@example.com
```

```
:global trafx; $trafx socks off
```

**هر سه با هم:** دو دستور `apply` بالا را بزنید و `socks off` را نزنید. برای دو سرویس هم فقط همان دو را روشن
نگه دارید.

**خاموش کردن:**

```
:global trafx; $trafx oc off
```

```
:global trafx; $trafx ikev2 off
```

- تنظیمات سرویس خاموش (دامنه، لوکیشن‌ها، پورت، خروجی) می‌ماند. برای روشن کردن دوباره: `$trafx socks on`،
  `$trafx oc apply` یا `$trafx ikev2 apply` بدون چیز دیگری.
- `socks off` پراکسی HTTP و HTTPS را هم خاموش می‌کند، چون روی همان پورت هستند.
- هر روشن و خاموش کردن برنامه را ری‌استارت می‌کند و کاربرهای سرویس‌های دیگر چند ثانیه قطع می‌شوند.
- آخرین سرویس روشن را نمی‌شود خاموش کرد؛ برای حذف، `$trafx uninstall`.

<a id="certs"></a>

**گواهی‌ها:** در نصب جدید **هر دامنه گواهی جدای خودش** را از Let's Encrypt می‌گیرد: دامنه‌ها کنار هم دیده
نمی‌شوند و خراب شدن DNS یکی، تمدید بقیه را متوقف نمی‌کند. نصبی که از قبل یک گواهی برای همه‌ی دامنه‌ها دارد همان را
نگه می‌دارد تا این را بزنید:

```
:global trafx; $trafx cert separate
```

گواهی‌ها یکی‌یکی ساخته می‌شوند و تا آن موقع گواهی قبلی کار می‌کند. برگشت: `$trafx cert shared`. اگر پنل xui روی
همین روتر از گواهی این برنامه استفاده می‌کند، دامنه‌اش در گواهی دامنه‌ی اصلی OpenConnect می‌ماند.

<a id="mt-more"></a>

### ۲-۱۱. کارهای دیگر

| کار | دستور |
|---|---|
| وضعیت همه چیز (برنامه، پنل، گواهی، up یا DOWN بودن هر لوکیشن) | `:global trafx; $trafx list` |
| ترافیک SOCKS5 و ورودی بدون لوکیشن از یک تونل بیرون برود | `:global trafx; $trafx exit to-uk` |
| برگشت به خروج مستقیم | `:global trafx; $trafx exit none` |
| فقط SOCKS5 / HTTP / HTTPS از یک تونل؛ ورودی بدون لوکیشن خروجی خودش را نگه می‌دارد | `:global trafx; $trafx socks exit to-de` |
| ورودی بدون لوکیشن مستقیم (از اینترنت خود روتر)، هر جا SOCKS5 برود | `:global trafx; $trafx oc exit none` |
| ورودی بدون لوکیشن از یک تونل جدا | `:global trafx; $trafx oc exit to-uk` |
| ورودی بدون لوکیشن دوباره مثل SOCKS5 | `:global trafx; $trafx oc exit socks` |
| عوض کردن پورت پراکسی (پیش‌فرض 1080؛ کاربرها باید پورت را در برنامه عوض کنند) | `:global trafx; $trafx socks port 2080` |
| HTTP پراکسی روی همان پورت 1080 | `:global trafx; $trafx http on` |
| HTTPS پراکسی با دامنه‌ی OpenConnect | `:global trafx; $trafx https on` |
| HTTPS پراکسی با دامنه‌ی خودش | `:global trafx; $trafx https on px.example.com you@example.com` |
| محدودیت سرعت پنل برای کاربرهای OpenConnect (مصرف منصفانه هم) | `:global trafx; $trafx oc speed on` |
| برداشتن محدودیت سرعت OpenConnect | `:global trafx; $trafx oc speed off` |
| برداشتن محدودیت سرعت IKEv2 (پیش‌فرض روشن است؛ برگشت با `on`) | `:global trafx; $trafx ikev2 speed off` |
| سایت‌های ایرانی مستقیم بروند، نه از تونل لوکیشن (لیست آدرس IR باید روی روتر باشد) | `:global trafx; $trafx direct IR` |
| برداشتن این قانون (همه‌ی ترافیک لوکیشن از تونل) | `:global trafx; $trafx direct none` |
| کاربرهای IKEv2 از یک تونل | `:global trafx; $trafx ikev2 exit to-uk` |
| آپدیت، برگشت به نسخه‌ی قبلی و حذف | [۲-۱۲](#mt-update) |
| همه‌ی دستورها | `:global trafx; $trafx help` |

- **محدودیت سرعت OpenConnect** (نسخه‌ی 0.6.0 به بعد، پیش‌فرض خاموش): بعد از `$trafx oc speed on` هر کاربر
  همان سرعتی را می‌گیرد که پنل برایش تعریف کرده، و مصرف منصفانه هم کار می‌کند. وقتی پنل سرعت یک کاربر را
  عوض کند (مثلاً بعد از رسیدن به سقف مصرف منصفانه)، آن کاربر **یک بار قطع می‌شود** و با اتصال دوباره سرعت جدید
  را می‌گیرد. بقیه‌ی کاربرها قطع نمی‌شوند. (SOCKS5 و IKEv2 بدون قطع شدن سرعت جدید را می‌گیرند.)
- **سایت‌های ایرانی مستقیم** (`$trafx direct IR`): مقصدهایی که در لیست آدرس `IR` روتر هستند از اینترنت خود روتر
  می‌روند و بقیه از تونل لوکیشن. روی همه‌ی خروجی‌ها اعمال می‌شود (لوکیشن‌ها، SOCKS5 و ورودی بدون لوکیشن)،
  همان لحظه و بدون قطع شدن کاربرها، و لوکیشن‌هایی که بعداً اضافه کنید هم آن را می‌گیرند.
  ابزار خود لیست را نمی‌سازد؛ لیست باید از قبل روی روتر باشد. تعداد آدرس‌هایش:
  `/ip firewall address-list print count-only where list=IR`. اگر روی روتر دیگری دارید، آنجا
  `/ip firewall address-list export where list=IR file=ir-list` بزنید، فایل `ir-list.rsc` را به این روتر
  ببرید و `/import ir-list.rsc` بزنید. اسم لیست هر چیزی می‌تواند باشد (`$trafx direct <اسم لیست>`).
- `$trafx list` اگر مشکلی ببیند، `WARNING` می‌دهد و دستور رفع آن را هم می‌نویسد.
- ابزار فقط چیزهایی را تغییر می‌دهد که خودش ساخته است (توضیح `trafx-socks`). تونل‌ها، جدول‌ها و قانون‌های
  دیگر شما دست نمی‌خورند.

<a id="mt-update"></a>

### ۲-۱۲. آپدیت، برگشت به نسخه‌ی قبلی و حذف

**آپدیت.** اول خود ابزار و بعد برنامه. تنظیمات، لوکیشن‌ها و گواهی می‌مانند، ولی همه‌ی کاربرهای وصل قطع می‌شوند؛
ساعت خلوت انجام دهید:

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/trafx.rsc" dst-path=trafx.rsc
```

```
/import file-name=trafx.rsc
```

```
:global trafx; $trafx update
```

```
:global trafx; $trafx list
```

**برگشت به یک نسخه‌ی مشخص.** اسم کامل ایمیج را بدهید. نسخه‌ی قبل از 0.7.0 سرویس IKEv2 و گواهی جدا ندارد؛ اگر
آن‌ها را روشن کرده‌اید، قبل از برگشت `$trafx ikev2 off` و `$trafx cert shared` را بزنید:

```
:global trafx; $trafx update ghcr.io/trafxcloud/trafx-access-server:0.6.1-ocserv
```

اگر فقط SOCKS5 دارید، همان تگ بدون `-ocserv` است (`0.6.1`).

**حذف.** اولی فقط لیست می‌کند و دومی حذف:

```
:global trafx; $trafx uninstall
```

```
:global trafx; $trafx uninstall apply
```

حذف کامل، پوشه‌ی گواهی (`trafx-socks-data`) را نگه می‌دارد تا نصب دوباره گواهی جدید نخواهد. اگر دیگر ابزار را هم
نمی‌خواهید، بارگذاری خودکارش را بردارید:

```
/system scheduler remove [find where name=trafx-load]
```

<a id="mt-old"></a>

<details>
<summary><b>روش قدیمی نصب (با متغیرهای <code>:global ts...</code>)</b>: برای کسانی که از قبل این‌طور نصب کرده‌اند</summary>

ابزار `trafx` نصبی را که با این روش انجام شده می‌خواند و نصب دوباره لازم نیست. این روش هنوز کار می‌کند:

```
:global tsPanel "203.0.113.10"
:global tsSecret "Xk29fhQe8LmvP0wz3Tn7"
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/install.rsc" dst-path=trafx-socks-install.rsc
/import trafx-socks-install.rsc
```

متغیرهای اختیاری را قبل از دو خط آخر بزنید:

| متغیر | کارش |
|---|---|
| `tsTunnel` | ترافیک کاربرها از این routing table بیرون برود |
| `tsPort` | پورت پراکسی (پیش‌فرض 1080؛ نصب دوباره پورت فعلی را نگه می‌دارد) |
| `tsPublicIP` | اگر آی‌پی عمومی خودکار درست تشخیص داده نشد |
| `tsDisk` | دیسکی که ایمیج روی آن ذخیره شود |
| `tsHttp` و `tsHttps` | HTTP و HTTPS پراکسی (`"yes"`) |
| `tsSocks` | `"no"` = بدون SOCKS5 / HTTP / HTTPS، مثلاً فقط OpenConnect |
| `tsOcserv`، `tsOcHost`، `tsOcEmail`، `tsOcPort`، `tsOcPool` | OpenConnect |
| `tsOcLocations` | لوکیشن‌ها به شکل `"to-uk=UK;to-de=Germany"` |
| `tsOcDefaultName` | اسم ورودی بدون لوکیشن (`"none"` = بدون آن) |
| `tsOcProfile` | `"no"` = لوکیشن‌ها به لیست اپ اضافه نشوند |
| `tsOcMode` | `"host"` = حالت host |
| `tsOcSpeed` | `"yes"` = محدودیت سرعت پنل برای OpenConnect |

IKEv2 متغیر ندارد؛ بعد از نصب با ابزار روشن می‌شود ([۲-۹](#ikev2)).

آپدیت و حذف:

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/update.rsc" dst-path=trafx-socks-update.rsc
/import trafx-socks-update.rsc
```

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/uninstall.rsc" dst-path=trafx-socks-uninstall.rsc
/import trafx-socks-uninstall.rsc
```

</details>

<a id="linux"></a>

## قدم ۲ (ب): نصب روی سرور لینوکس (Docker)

**۱. نصب Docker** (اگر ندارید). روی Ubuntu:

```bash
apt update && apt install -y docker.io docker-compose-v2
```

(روی سرورهای ایران `download.docker.com` و Docker Hub بسته است؛ همین پکیج Ubuntu کار می‌کند. ایمیج‌های ما روی
`ghcr.io` هستند که از ایران باز است.)

**۲. دانلود فایل‌ها:**

```bash
mkdir -p /opt/trafx && cd /opt/trafx
curl -fsSLO https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/docker-compose.yml
curl -fsSL -o .env https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/env.example
```

**۳. تنظیم فایل `.env`:** فایل را با این دستور باز کنید:

```bash
nano .env
```

حداقل این سه خط را با مقدارهای خودتان پر کنید:

```ini
RADIUS_SERVER=203.0.113.10
RADIUS_SECRET=Xk29fhQe8LmvP0wz3Tn7
NAS_IP=198.51.100.20
```

**کدام سرویس‌ها:** هر سرویس با یک خط روشن (1) یا خاموش (0) می‌شود و هر ترکیبی ممکن است. مثلاً فقط SOCKS5:

```ini
SOCKS_ENABLED=1
OCSERV_ENABLED=0
IKEV2_ENABLED=0
```

در فایل نمونه SOCKS5 و OpenConnect روشن‌اند. اگر OpenConnect نمی‌خواهید، حتماً `OCSERV_ENABLED=0` بگذارید.

**با OpenConnect:** این دو خط را با دامنه و ایمیل خودتان پر کنید:

```ini
OCSERV_HOST=oc.example.com
ACME_EMAIL=you@example.com
```

**با IKEv2** (نسخه‌ی 0.7.0 به بعد؛ با یا بدون OpenConnect):

```ini
IKEV2_ENABLED=1
IKEV2_HOST=ike.example.com
ACME_EMAIL=you@example.com
```

برنامه‌ی IPsec دیگری (strongSwan، Libreswan یا L2TP/IPsec) نباید روی همین سرور روشن باشد، چون پورت‌های UDP 500 و
4500 را می‌گیرد. این دستور نباید چیزی نشان بدهد:

```bash
ss -ulnp | grep -E ':(500|4500) '
```

سرعت پنل برای هر کاربر IKEv2 خودش اعمال می‌شود و تغییرش همان لحظه اثر می‌کند. اگر به محدودیت نیاز ندارید و سرور
برای هر اتصال بیش از حدود ۱۵۰ مگابیت می‌دهد، `IKEV2_SPEED_LIMIT=0` سرعت یک اتصال تنها را بالاتر می‌برد.

**HTTP و HTTPS پراکسی** (HTTPS دامنه و `ACME_EMAIL` لازم دارد؛ بدون `HTTPS_HOST` از دامنه‌ی OpenConnect استفاده
می‌کند):

```ini
HTTP_ENABLED=1
HTTPS_ENABLED=1
HTTPS_HOST=px.example.com
```

**گواهی:** با `ACME_SEPARATE=1` (در فایل نمونه روشن است) هر دامنه گواهی جدای خودش را می‌گیرد. در نصب قدیمی که این
خط را ندارد، یک گواهی برای همه می‌ماند تا آن را اضافه کنید.

توضیح بقیه‌ی گزینه‌ها داخل همان فایل است.

ذخیره در nano: `Ctrl+O` و Enter، خروج: `Ctrl+X`.

**۴. اجرا:**

```bash
sysctl -w net.ipv4.ip_forward=1 && echo net.ipv4.ip_forward=1 > /etc/sysctl.d/90-trafx.conf
docker compose up -d
docker compose logs -f
```

در لاگ این‌ها را باید ببینید:

| خط لاگ | معنی |
|---|---|
| `accounting-on acknowledged by panel` | پنل سرور را شناخته است |
| `trafx-socks started` | برنامه بالا آمده است |
| `ocserv started` | OpenConnect روشن است |
| `IKEv2 ready` | IKEv2 روشن است |
| `certificate ok: ...` | گواهی دامنه گرفته شده است (چند دقیقه طول می‌کشد) |

برای خروج از لاگ `Ctrl+C` (سرور روشن می‌ماند). بعد از هر تغییر در `.env` دوباره `docker compose up -d` بزنید؛
کاربرهای وصل قطع می‌شوند.

**۵. فایروال:** اگر فایروال دارید (مثلاً `ufw`) این پورت‌ها را باز کنید:

```bash
ufw allow 1080
ufw allow 443
ufw allow 80/tcp
ufw allow 500/udp
ufw allow 4500/udp
ufw allow from 203.0.113.10 to any port 3799 proto udp
```

- پورت 1080: پراکسی
- پورت 443: OpenConnect
- پورت 500 و 4500: IKEv2
- پورت 80: فقط برای گرفتن گواهی
- پورت 3799: فقط از آی‌پی پنل، برای قطع کاربر و تغییر سرعت

فقط پورت سرویس‌هایی را که روشن کرده‌اید باز کنید. اگر شرکت سرور فایروال جدا دارد (Security Group)، آنجا هم همین
پورت‌ها را باز کنید.

**آپدیت** (تنظیمات و گواهی می‌مانند، کاربرهای وصل قطع می‌شوند):

```bash
cd /opt/trafx && docker compose pull && docker compose up -d
```

**برگشت به یک نسخه‌ی مشخص:** این خط را به `.env` اضافه کنید و `docker compose up -d` بزنید. برای برگشت به آخرین
نسخه، خط را پاک کنید:

```ini
TRAFX_IMAGE=ghcr.io/trafxcloud/trafx-access-server:0.7.0-ocserv
```

**بکاپ:** فایل `.env` و پوشه‌ی `data` (گواهی‌ها) در `/opt/trafx` کافی است. هر دو محرمانه‌اند.

**خاموش کردن و حذف:** پوشه‌ی `/opt/trafx` می‌ماند؛ اگر لازم ندارید خودتان پاکش کنید:

```bash
cd /opt/trafx && docker compose down
```

**لوکیشن جدا برای OpenConnect:** در فایل `.env` خط OCSERV_LOCATIONS را پر کنید. فیلد چهارم هر لوکیشن اسم
اینترفیس تونلی است که روی سرور ساخته‌اید. مثال با دو تونل WireGuard:

```ini
OCSERV_LOCATIONS=uk:UK:10.21.0.0/16:wg-uk;de:Germany:10.22.0.0/16:wg-de
```

برای تونل لایه‌ی ۲ (L2TP-ether، EoIP، VXLAN) بعد از اسم اینترفیس، علامت @ و آدرس طرف مقابل را بنویسید:

```ini
OCSERV_LOCATIONS=fi:Finland:10.21.0.0/16:l2tp-fi@172.31.98.2
```

**محدودیت سرعت پنل برای OpenConnect** (مصرف منصفانه هم): در `.env` خط `OCSERV_SPEED_LIMIT=1` را بگذارید و
`docker compose up -d` بزنید. وقتی پنل سرعت کاربری را عوض کند، آن کاربر یک بار قطع می‌شود و با اتصال دوباره
سرعت جدید را می‌گیرد.

<a id="step3"></a>

## قدم ۳: تست و اتصال کاربر

اول یک کاربر تستی در پنل بسازید (مثال: `ali` / `1234abcd`) که سرویس فعال و حجم دارد.

### تست سریع از یک کامپیوتر دیگر

```bash
curl -x socks5h://ali:1234abcd@198.51.100.20:1080 https://ifconfig.me
```

باید آی‌پی خروجی سرور (یا تونل) را چاپ کند، و در پنل یک نشست آنلاین برای `ali` دیده شود.

### تلگرام (SOCKS5، با تماس)

**Settings → Data and Storage → Proxy Settings → Add Proxy → SOCKS5**

| فیلد | مقدار |
|---|---|
| Server | `198.51.100.20` |
| Port | `1080` |
| Username | `ali` |
| Password | `1234abcd` |

برای تماس صوتی و تصویری گزینه‌ی **Use proxy for calls** را هم روشن کنید.

### مرورگر Firefox (SOCKS5)

**Settings → Network Settings → Manual proxy configuration**: در SOCKS Host آی‌پی سرور و پورت 1080، گزینه‌ی
**SOCKS v5** و **Proxy DNS when using SOCKS v5**. هنگام باز کردن اولین سایت نام کاربری و رمز پرسیده می‌شود.

### ویندوز، مک، اندروید و آیفون (HTTP پراکسی)

اول HTTP پراکسی را روشن کنید: روی میکروتیک `$trafx http on`، روی لینوکس `HTTP_ENABLED=1`. در تنظیمات پراکسی دستگاه (Wi-Fi → Proxy → Manual) سرور
`198.51.100.20` و پورت `1080` را بدهید؛ نام کاربری و رمز را دستگاه یا مرورگر می‌پرسد.

برای برنامه‌هایی که خودشان پراکسی می‌گیرند، نشانی کامل این است:

```
http://ali:1234abcd@198.51.100.20:1080
```

و با HTTPS:

```
https://ali:1234abcd@oc.example.com:1080
```

### AnyConnect / OpenConnect (VPN کامل)

اپ **Cisco Secure Client (AnyConnect)** یا **OpenConnect** را نصب کنید، اتصال جدید بسازید و این آدرس را بدهید:

```
oc.example.com
```

اگر پورت را عوض کرده‌اید، پورت را هم بعد از دونقطه بنویسید:

```
oc.example.com:4443
```

نام کاربری و رمز همان پنل است.

- اگر لوکیشن تعریف کرده‌اید، کشور را از منوی **Group** انتخاب کنید. بعد از اولین اتصال، اپ همه‌ی لوکیشن‌ها را با
  پرچم به لیست اتصال‌هایش هم اضافه می‌کند.
- اگر لوکیشن ساب‌دامین دارد ([۲-۸](#subdomains))، کاربر می‌تواند به جای دامنه‌ی اصلی همان ساب‌دامین را بدهد،
  مثلاً `de.example.com`. آن وقت منو نمی‌بیند و مستقیم به همان کشور وصل می‌شود.

<a id="ikev2-clients"></a>

### IKEv2 (VPN خود دستگاه، بدون نصب برنامه)

| دستگاه | تنظیم |
|---|---|
| آیفون، آیپد، مک | نوع `IKEv2`؛ Server و Remote ID هر دو `ike.example.com`؛ Local ID خالی؛ Username و رمز پنل |
| اندروید ۱۱ به بالا | نوع `IKEv2/IPSec MSCHAPv2`؛ Server address `ike.example.com`؛ IPSec identifier نام کاربری؛ نام کاربری و رمز پنل |
| ویندوز | VPN type `IKEv2`؛ Server name `ike.example.com`؛ Sign-in info `User name and password` |

همیشه نام دامنه را بنویسید، نه آی‌پی. پنل باید EAP-MSCHAPv2 را بپذیرد.

- **آیفون:** Settings → General → VPN & Device Management → VPN → Add VPN Configuration. در User Authentication گزینه‌ی
  Username را انتخاب کنید.
- **اندروید:** Settings → Network & internet → VPN → علامت `+`. اسم منوها در هر گوشی کمی فرق دارد.
- **ویندوز:** Settings → Network & internet → VPN → Add VPN. یا در PowerShell:

  ```powershell
  Add-VpnConnection -Name "TrafX" -ServerAddress ike.example.com -TunnelType Ikev2 -AuthenticationMethod Eap -EncryptionLevel Required -RememberCredential
  ```

<a id="final"></a>

## چک‌لیست آخر

قبل از دادن سرویس به مشتری این‌ها را یک بار ببینید:

- [ ] در لاگ `accounting-on acknowledged by panel` آمده است.
- [ ] کاربر تستی با هر سرویسی که روشن کرده‌اید وصل می‌شود و سایت باز می‌کند.
- [ ] آی‌پی خروجی همان است که می‌خواهید (مثلاً در `ifconfig.me`).
- [ ] در پنل، نشست آنلاین و مصرف کاربر دیده می‌شود.
- [ ] «قطع کاربر» از پنل، کاربر را واقعاً قطع می‌کند.
- [ ] کاربری که در پنل محدودیت سرعت دارد همان سرعت را می‌گیرد (OpenConnect: محدودیت باید روشن شده باشد).
- [ ] برای هر دامنه `certificate ok` در لاگ آمده است.
- [ ] روی میکروتیک، بعد از یک ری‌استارت روتر، `$trafx list` هنوز کار می‌کند.

<a id="compat"></a>

## سازگاری با پنل‌ها

TrafX Access Server برای پنل شما یک **NAS (کلاینت RADIUS) معمولی** است، درست مثل یک میکروتیک یا سرور VPN.
هر پنل یا سرور RADIUS که این‌ها را دارد پشتیبانی می‌شود:

| کار | استاندارد | توضیح |
|---|---|---|
| ورود کاربر | RFC 2865، PAP | پورت 1812 UDP |
| ورود با IKEv2 | RFC 3579، EAP-MSCHAPv2 | فقط برای IKEv2؛ پنل باید رمز را طوری نگه دارد که MSCHAPv2 ممکن باشد (متن ساده یا NT hash) |
| ثبت مصرف (Start / Interim / Stop، Accounting-On/Off) | RFC 2866 | پورت 1813 UDP |
| قطع کاربر و تغییر سرعت (Disconnect / CoA) | RFC 5176 | پورت 3799 UDP، فقط از آی‌پی پنل، با Message-Authenticator |
| محدودیت سرعت | `Mikrotik-Rate-Limit` (VSA میکروتیک) | همان صفتی که پنل‌ها برای میکروتیک می‌فرستند، مثلاً `10M/20M`. برای OpenConnect باید روشن شود: `$trafx oc speed on` (لینوکس: `OCSERV_SPEED_LIMIT=1`)؛ برای SOCKS5 و IKEv2 از اول روشن است |
| زمان و فاصله‌ی ثبت مصرف | `Session-Timeout`، `Acct-Interim-Interval` | اگر پنل Interim نفرستد، ۵ دقیقه |

- اگر پنل شما برای میکروتیک سرعت می‌گذارد، برای این سرور هم بدون تغییر کار می‌کند.
- پورت‌های غیرپیش‌فرض پنل در لینوکس با `RADIUS_AUTH_PORT` و `RADIUS_ACCT_PORT` در `.env` تنظیم می‌شوند.
- چند سرور دسترسی روی یک پنل: برای هر کدام یک NAS با آی‌پی خودش بسازید.

<a id="troubleshooting"></a>

## مشکلات رایج

| مشکل | علت و راه‌حل |
|---|---|
| در لاگ `accounting-on` جواب نمی‌گیرد | NAS در پنل با آی‌پی **عمومی** همین سرور ساخته نشده، secret دو طرف یکی نیست، یا فایروال بین سرور و پنل پورت 1812/1813 UDP را بسته است. |
| کاربر رد می‌شود ولی رمز درست است | سرویس کاربر به NAS محدود است و این NAS در آن نیست؛ یا حجم/زمان کاربر تمام شده. پیام رد در لاگ (`auth: rejected`) آمده است. |
| دستور `$trafx` هیچ خروجی‌ای ندارد | خط را با `:global trafx;` شروع نکرده‌اید، یا ابزار بارگذاری نشده است. [۲-۳](#mt-tool) را دوباره انجام دهید. |
| `install and enable the container package first` یا پیام نصب پکیج container | پکیج container نصب نیست ([۲-۴](#mt-container)). |
| کانتینر ساخته نمی‌شود یا خطای device-mode | تأیید device-mode (دکمه‌ی reset یا خاموش و روشن کردن کامل) انجام نشده است ([۲-۴](#mt-container)). |
| `routing table ... not found` یا `is neither a routing table nor an interface` | اسم خروجی اشتباه است. اسم درست را با `/routing table print` یا `/interface print` ببینید. |
| `uses port 443` یا `uses port 80` | یک سرویس روتر این پورت را گرفته است. آن را به پورت دیگری ببرید ([۲-۶](#ocserv)). |
| `does not resolve` یا `points to ..., not to this router` | رکورد A دامنه یا ساب‌دامین هنوز به آی‌پی روتر نیست، یا ابر Cloudflare نارنجی است. چند دقیقه بعد از درست کردن DNS دوباره بزنید. |
| لوکیشن در `$trafx list` حالت `DOWN` دارد | تونل آن کشور قطع است یا route پیش‌فرض جدول آن فعال نیست. کاربرهای آن لوکیشن اینترنت ندارند تا تونل وصل شود. |
| گواهی گرفته نمی‌شود | رکورد A دامنه به آی‌پی سرور نیست، Cloudflare Proxy روشن است، یا پورت 80 بسته یا گرفته شده است. |
| قطع کاربر از پنل کار نمی‌کند | پورت 3799 UDP از آی‌پی پنل به سرور باز نیست، یا پنل از آی‌پی دیگری درخواست می‌فرستد. |
| کاربر OpenConnect محدودیت سرعت ندارد | `$trafx oc speed on` زده نشده (در `$trafx list` خط `speed limit`)، برنامه قدیمی‌تر از 0.6.0 است (`$trafx update`)، یا پنل برای آن کاربر سرعتی نمی‌فرستد. با هر ورود در لاگ خط `speed limit ... user=...` می‌آید. |
| `/log print where message~"trafx"` چیزی نشان نمی‌دهد | لاگ کانتینر خاموش است: `/container set [find name=trafx-socks] logging=yes` و بعد `$trafx update`. نسخه در خط `trafx-socks started version=...` است. |
| سایت‌های ایرانی هنوز از تونل می‌روند | `$trafx direct IR` زده نشده یا لیست `IR` خالی است (`$trafx list` خط `direct`). |
| `the router's own IPsec / IKEv2 is in use` یا `L2TP server uses IPsec` | IPsec خود روتر روشن است و همان پورت‌ها را می‌خواهد ([۲-۹](#ikev2)). |
| IKEv2 وصل نمی‌شود و در لاگ هیچ `is initiating an IKE_SA` نمی‌آید | بسته به سرور نمی‌رسد: پورت UDP 500 یا 4500 بسته است، یا دامنه به آی‌پی دیگری اشاره می‌کند. |
| IKEv2 به سرور می‌رسد ولی وصل نمی‌شود | گواهی هنوز نیامده (`certificate ok` در لاگ)، به جای دامنه آی‌پی نوشته شده، Remote ID با دامنه یکی نیست، یا پنل EAP-MSCHAPv2 را نمی‌پذیرد. |
| کاربر IKEv2 محدودیت سرعت ندارد | در لاگ خط `speed limit` با `svc=ikev2` را ببینید: اگر `up_bps=0` است، پنل سرعتی نفرستاده. اگر `IKEv2 speed limit NOT working` آمده، لاگ را برای ما بفرستید. |
| کاربر از بیرون اصلاً به روتر وصل نمی‌شود | فایروال روتر ترافیک عبوری را می‌بندد ([فایروال](#mt-firewall)). |
| کاربر وصل است ولی به جای تونل از اینترنت خود روتر بیرون می‌رود | قانون `fasttrack` روتر ممکن است بسته‌ها را از کنار مسیر تونل رد کند. برای امتحان خاموشش کنید: `/ip firewall filter disable [find where action=fasttrack-connection]` (بار پردازنده کمی بیشتر می‌شود). |
| تلگرام وصل است ولی تماس برقرار نمی‌شود | از SOCKS5 استفاده کنید (نه HTTP) و پورت 1080 **UDP** هم باز باشد. |

اگر حل نشد، خروجی لاگ را در [تلگرام](https://t.me/trafxcloud) بفرستید. **قبل از فرستادن هر خروجی، secret پنل را
بپوشانید** (مثلاً با `***`)؛ مخصوصاً خروجی `/container print detail` و `/container envs print` که secret را نشان
می‌دهند. روی میکروتیک:

```
/log print where message~"trafx"
```

روی لینوکس:

```bash
docker compose logs --tail 100
```

<a id="images"></a>

## ایمیج‌ها

| ایمیج | محتوا |
|---|---|
| `ghcr.io/trafxcloud/trafx-access-server:latest` | SOCKS5 + HTTP/HTTPS (حدود ۵ مگ) |
| `ghcr.io/trafxcloud/trafx-access-server:ocserv` | همان + OpenConnect (ocserv) و IKEv2 (strongSwan) |

amd64، arm64 و arm/v7. تگ نسخه‌دار هم هست (مثلاً `0.7.0` و `0.7.0-ocserv`). ساب‌دامین برای هر لوکیشن، حالت
`host` و محدودیت سرعت OpenConnect از نسخه‌ی 0.6.0 به بعد است. از 0.6.1 خاموش شدن کانتینر (stop یا آپدیت)
تمیز است: کاربرها قطع می‌شوند و پایان جلسه‌شان به پنل گزارش می‌شود. IKEv2، روشن و خاموش کردن جدای هر سرویس و گواهی
جدای هر دامنه از نسخه‌ی 0.7.0 به بعد است. نصب قدیمی‌تر: ابزار را دوباره بارگذاری کنید
([۲-۳](#mt-tool)) و `$trafx update` بزنید؛ تنظیمات می‌ماند.

## شرایط استفاده

استفاده رایگان است، بدون هیچ تضمینی («as is»). سورس برنامه عمومی نیست؛ این مخزن فقط اسکریپت‌های نصب و
راهنماست. بخش OpenConnect بر پایه‌ی ocserv و بخش IKEv2 بر پایه‌ی strongSwan است (هر دو GPLv2، بدون تغییر).

پشتیبانی و پنل TrafX Radius: [trafx.cloud](https://trafx.cloud) · [t.me/trafxcloud](https://t.me/trafxcloud)

<a id="donate"></a>

## ❤️ حمایت مالی

TrafX Access Server رایگان است و برای ساده‌تر کردن اتصال امن و مدیریت دسترسی ساخته شده است.

اگر این پروژه برایتان مفید بوده و دوست دارید از ادامه‌ی توسعه‌ی آن حمایت کنید، می‌توانید به‌صورت داوطلبانه
کمک مالی (رمزارز) بفرستید. حمایت شما به نگهداری پروژه، بهتر شدن امکانات فعلی و ساخت امکانات جدید کمک می‌کند.

تتر (USDT) روی شبکه‌ی TRC20:

```
TMqSDBmotKjVrx3sdPYHswF98pd2mzwP4Q
```

تتر (USDT) روی شبکه‌ی BEP20:

```
0x42A49E14dc723f7C6ba9EC007F1B78683F5C91E6
```

هر مبلغی، کم یا زیاد، با قدردانی پذیرفته می‌شود. از حمایت شما ممنونیم!

---

<a id="english"></a>

## English

**TrafX Access Server** by [TrafX Cloud](https://trafx.cloud) ([Telegram](https://t.me/trafxcloud)) is a free
proxy / VPN access server that authenticates against **any RADIUS panel**. Users log in with their panel
username and password; login, accounting, rate limits, session time and disconnects all come from the panel.

**Works with any RADIUS server, not only TrafX Radius.** It is a plain NAS (RADIUS client) using standard
RADIUS only: PAP authentication (RFC 2865, UDP 1812; EAP-MSCHAPv2 for IKEv2), accounting Start / Interim / Stop and Accounting-On/Off
(RFC 2866, UDP 1813), Disconnect and CoA (RFC 5176, UDP 3799, from the panel's IP only, with
Message-Authenticator), the `Mikrotik-Rate-Limit` VSA for speed (the same attribute panels send to MikroTik),
`Session-Timeout` and `Acct-Interim-Interval`.

- **SOCKS5** (TCP + UDP, incl. Telegram calls), **HTTP** and **HTTPS** proxy on one port (1080),
  and optional **OpenConnect / AnyConnect** (ocserv) on 443 with Let's Encrypt and several exit locations on
  one host name.
- Optional **IKEv2** (strongSwan) on UDP 500 + 4500 for the built-in VPN of iOS, macOS, Android 11+ and Windows.
- SOCKS5, OpenConnect and IKEv2 run alone or together, each with its own host name and certificate.
- One session per user and client address; exact byte counts, live rate-limit changes by CoA,
  Session-Timeout, panel Disconnect.
- Runs as a container on **MikroTik RouterOS 7** (x86_64, arm64, arm) or on **Linux with Docker**.

### Quick start

1. **Panel:** add a NAS with this server's public IP and a long random secret (type `other` in TrafX Radius,
   any generic type elsewhere). Give port 3799 if the panel asks for a disconnect port.
2. **MikroTik** (RouterOS 7, `container` package installed, `/system device-mode update container=yes` confirmed).
   Load the `trafx` tool once, then every task is one line (start each line with `:global trafx;`):

   ```
   /tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/trafx.rsc" dst-path=trafx.rsc
   /import file-name=trafx.rsc
   /system scheduler add name=trafx-load start-time=startup on-event="/import file-name=trafx.rsc"
   :global trafx; $trafx install 203.0.113.10 LONG_RANDOM_SECRET
   :global trafx; $trafx install apply 203.0.113.10 LONG_RANDOM_SECRET
   :global trafx; $trafx oc apply oc.example.com you@example.com
   :global trafx; $trafx location add to-de Germany de.example.com
   :global trafx; $trafx ikev2 apply ike.example.com you@example.com
   :global trafx; $trafx list
   ```

   `install` without `apply` is a checklist that changes nothing. A location's exit is a routing table or a
   tunnel interface; the optional host name sends users straight to that location (image 0.6.0+).
   `$trafx oc mode host` drops the Group menu so each location is reached only by its own host name.
   `$trafx oc speed on` gives OpenConnect users the panel's speed, fair use included (image 0.6.0+; off by
   default; a speed change by the panel disconnects that user once, the reconnect gets the new speed).
   `$trafx direct IR` sends destinations in the router's address list IR out its own internet instead of the
   location tunnels (`$trafx direct none` to undo).
   `$trafx socks exit <table|none>` moves only SOCKS5 / HTTP / HTTPS; `$trafx oc exit <table|none|socks>` gives the
   entry without a location its own exit (kept after a re-install). `$trafx socks port <port>` changes the proxy port.
   `$trafx ikev2 apply <host> <email>` turns on IKEv2 (image 0.7.0+); the router's own IPsec / IKEv2 and L2TP with
   IPsec must be off, and TCP 80 free for the certificate. Users get the panel's speed, and a change works at once
   (`$trafx ikev2 speed on|off`); `$trafx ikev2 exit <table|none>` sets where they go out.
   Services you do not want: `$trafx socks off`, `$trafx oc off`, `$trafx ikev2 off` (settings are kept).
   `$trafx cert separate|shared`: a certificate per host name (new installs) or one with all names.
   The tool does not touch your firewall filter: with a drop-all rule in the forward chain, accept
   `connection-nat-state=dstnat` and `in-interface=br-trafx-socks` before it.
   **Update:** fetch and import `trafx.rsc` again, then `$trafx update`; all users are disconnected once.
   `$trafx help` lists every command (exit, http/https, update, uninstall).
3. **Linux:**

   ```bash
   mkdir -p /opt/trafx && cd /opt/trafx
   curl -fsSLO https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/docker-compose.yml
   curl -fsSL -o .env https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/env.example
   nano .env    # RADIUS_SERVER, RADIUS_SECRET, NAS_IP; OCSERV_ENABLED=0 for proxy only
                # IKEv2: IKEV2_ENABLED=1, IKEV2_HOST, ACME_EMAIL
   sysctl -w net.ipv4.ip_forward=1 && echo net.ipv4.ip_forward=1 > /etc/sysctl.d/90-trafx.conf
   docker compose up -d && docker compose logs -f
   ```

   Open 1080 TCP/UDP, 443 TCP/UDP, 500 + 4500 UDP (IKEv2), 80 TCP (certificate), and 3799 UDP from the panel only.
   Update: `docker compose pull && docker compose up -d`. A fixed version: `TRAFX_IMAGE=...` in `.env`.
4. **Test:** `curl -x socks5h://USER:PASS@SERVER_IP:1080 https://ifconfig.me`, then look for the online
   session in the panel. Logs should show `accounting-on acknowledged by panel` and `trafx-socks started`.
5. **IKEv2 devices:** type IKEv2 (Android: IKEv2/IPSec MSCHAPv2, IPSec identifier = user name); server and remote ID
   are the host name, never the IP; panel user name and password.

Images: `ghcr.io/trafxcloud/trafx-access-server:latest` (proxy only) and `:ocserv` (with OpenConnect and IKEv2),
amd64 / arm64 / arm/v7.

Free to use, provided as is, no warranty. The source code is not public; this repository holds the install
scripts and documentation only.

### ❤️ Support TrafX Access Server

TrafX Access Server is a free project developed to make secure connectivity and access management easier.

If you find this project useful and would like to support its continued development, you can make a voluntary crypto donation.

Your support helps us maintain the project, improve existing features, and develop new capabilities.

#### Crypto Donations

| Cryptocurrency | Network | Wallet Address |
|---|---|---|
| USDT | TRC20 | `TMqSDBmotKjVrx3sdPYHswF98pd2mzwP4Q` |
| USDT | BEP20 | `0x42A49E14dc723f7C6ba9EC007F1B78683F5C91E6` |

Every contribution, regardless of size, is appreciated.

Thank you for supporting TrafX Access Server!
