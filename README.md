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
- [قدم ۲ (الف): نصب روی میکروتیک](#mikrotik) ([روش ساده: ابزار trafx](#trafx-tool))
- [قدم ۲ (ب): نصب روی سرور لینوکس](#linux)
- [قدم ۳: تست و اتصال کاربر](#step3)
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
4. فقط برای OpenConnect و HTTPS: **یک دامنه یا ساب‌دامنه** (مثلاً `oc.example.com`) که رکورد A آن به آی‌پی روتر یا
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

## قدم ۲ (الف): نصب روی میکروتیک

<a id="router-prep"></a>

### آماده کردن روتر (یک بار)

**۱. پکیج container:** از [mikrotik.com/download](https://mikrotik.com/download) فایل *Extra packages* هم‌نسخه‌ی
روتر را بگیرید، `container-*.npk` را در Winbox به بخش **Files** بکشید و روتر را ریبوت کنید. بعد بررسی کنید:

```
/system package print where name=container
```

**۲. اجازه‌ی container در device-mode:**

```
/system device-mode update container=yes
```

بعد از این دستور، روتر فیزیکی منتظر می‌ماند تا **دکمه‌ی reset را یک بار بزنید** یا **برق را قطع و وصل کنید** (حداکثر
۵ دقیقه). روی CHR (سرور مجازی) کافی است از پنل سرور مجازی یک بار ری‌استارت سخت (power off / on) کنید.

**۳. DNS و اینترنت روتر** باید کار کند (ایمیج از `ghcr.io` دانلود می‌شود که از ایران باز است):

```
/ping ghcr.io count=3
```

<a id="trafx-tool"></a>

### روش ساده: ابزار trafx

ابزار یک بار دانلود می‌شود و بعد هر کار یک خط است. نصب، OpenConnect و اضافه و حذف لوکیشن بدون نصب دوباره انجام
می‌شود:

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/trafx.rsc" dst-path=trafx.rsc
/import file-name=trafx.rsc
/system scheduler add name=trafx-load start-time=startup on-event="/import file-name=trafx.rsc"
```

> هر دستور ابزار در ترمینال باید با `:global trafx;` شروع شود. بدون آن، `$trafx` بی‌صدا هیچ کاری نمی‌کند.

| کار | دستور |
|---|---|
| چک‌لیست (هیچ چیزی تغییر نمی‌کند) | `:global trafx; $trafx install 203.0.113.10 Xk29fhQe8LmvP0wz3Tn7` |
| نصب | `:global trafx; $trafx install apply 203.0.113.10 Xk29fhQe8LmvP0wz3Tn7` |
| OpenConnect با گواهی Let's Encrypt | `:global trafx; $trafx oc apply oc.example.com you@example.com` |
| اضافه کردن لوکیشن | `:global trafx; $trafx location add to-de Germany` |
| لوکیشن با ساب‌دامین خودش | `:global trafx; $trafx location add to-de Germany de-oc.example.com` |
| حذف لوکیشن | `:global trafx; $trafx location del de` |
| خروجی SOCKS5 و ورودی بدون لوکیشن | `:global trafx; $trafx exit to-uk` |
| وضعیت همه چیز | `:global trafx; $trafx list` |
| همه‌ی دستورها | `:global trafx; $trafx help` |

- **خروجی لوکیشن** یا یک routing table است یا یک اینترفیس تونل (WireGuard، GRE، ...). ابزار برای هر لوکیشن یک pool
  آزاد پیدا می‌کند.
- **ساب‌دامین:** کاربری که با ساب‌دامین یک لوکیشن وصل شود، مستقیم به همان لوکیشن می‌رود. رکورد A ساب‌دامین باید
  به IP روتر اشاره کند (در Cloudflare ابر خاکستری). ابزار این را قبل از هر تغییری چک می‌کند. همه‌ی ساب‌دامین‌ها
  در همان یک گواهی Let's Encrypt هستند. ساب‌دامین به ایمیج 0.6.0 یا جدیدتر نیاز دارد.
- **حالت لوکیشن‌ها:** `$trafx oc mode group` (پیش‌فرض): لوکیشن‌ها در منوی Group اپ هستند و ساب‌دامین اختیاری است.
  `$trafx oc mode host`: منوی Group نیست و هر لوکیشن فقط با ساب‌دامین خودش وصل می‌شود.
- اضافه و حذف لوکیشن، ساب‌دامین و تغییر حالت برنامه را ری‌استارت می‌کند: کاربرهای وصل چند ثانیه بعد دوباره وصل
  می‌شوند.
- اگر از قبل با روش پایین نصب کرده‌اید، ابزار همان نصب را می‌خواند و نصب دوباره لازم نیست.

### نصب

در **Terminal** میکروتیک (در Winbox: دکمه‌ی New Terminal) این‌ها را یکی‌یکی بزنید. فقط دو مقدار اول را با
مقدار خودتان عوض کنید:

```
:global tsPanel "203.0.113.10"
:global tsSecret "Xk29fhQe8LmvP0wz3Tn7"
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/install.rsc" dst-path=trafx-socks-install.rsc
/import trafx-socks-install.rsc
```

همین. بعد از چند دقیقه (دانلود ایمیج) SOCKS5 روی پورت 1080 آماده است. برو به [قدم ۳](#step3).

**متغیرهای اختیاری:** این‌ها را قبل از دو خط آخر نصب (fetch و import) بزنید.

| متغیر | کارش |
|---|---|
| `tsTunnel` | ترافیک کاربرها از این routing table (تونل) بیرون برود؛ اگر نگذارید، مستقیم بیرون می‌رود |
| `tsPort` | پورت پراکسی (پیش‌فرض 1080) |
| `tsPublicIP` | اگر آی‌پی عمومی خودکار درست تشخیص داده نشد |
| `tsDisk` | دیسکی که ایمیج روی آن ذخیره شود (خودکار انتخاب می‌شود) |
| `tsHttp` و `tsHttps` | HTTP و HTTPS پراکسی ([پایین‌تر](#http)) |
| `tsOcserv` و بقیه‌ی متغیرهای `tsOc` | OpenConnect ([پایین‌تر](#ocserv)) |

مثال برای هر کدام (فقط آن‌هایی را که لازم دارید بزنید):

```
:global tsTunnel "to-uk"
:global tsPort "8443"
:global tsPublicIP "198.51.100.20"
:global tsDisk "disk1"
:global tsHttp "yes"
:global tsOcserv "yes"
```

<a id="rt-list"></a>

اسم routing tableهای روتر را با این دستور ببینید:

```
/routing table print
```

اسکریپت یک bridge جدا (`br-trafx-socks`، شبکه‌ی `172.31.250.0/24`) می‌سازد و با شبکه‌های دیگر روتر تداخل ندارد.
همه‌ی چیزهایی که می‌سازد توضیح (comment) `trafx-socks` دارند. بعد از نصب، متغیرها از حافظه‌ی روتر پاک می‌شوند.

<a id="http"></a>

### HTTP و HTTPS پراکسی

این دو خط را قبل از دو خط آخر نصب (fetch و import) اضافه کنید:

```
:global tsHttp "yes"
:global tsHttps "yes"
```

- متغیر `tsHttp`: HTTP پراکسی روی همان پورت 1080، با همان کاربرها.
- متغیر `tsHttps`: HTTPS پراکسی؛ از گواهی Let's Encrypt بخش OpenConnect استفاده می‌کند، پس `tsOcserv`، `tsOcHost` و
  `tsOcEmail` (پایین) هم لازم است. کلاینت باید با **دامنه** وصل شود، نه آی‌پی.
- HTTP و HTTPS پراکسی UDP ندارند: تماس تلگرام فقط با SOCKS5 کار می‌کند (خود تلگرام HTTP پراکسی را قبول نمی‌کند).
- Chrome و Edge پراکسی HTTPS را فقط با فایل PAC قبول می‌کنند؛ Firefox و curl مستقیم.

<a id="ocserv"></a>

### OpenConnect / AnyConnect (ocserv)

همان NAS و همان secret پنل کافی است. مثال کامل: نصب SOCKS + OpenConnect با دامنه و دو لوکیشن خارج:

```
:global tsPanel "203.0.113.10"
:global tsSecret "Xk29fhQe8LmvP0wz3Tn7"
:global tsOcserv "yes"
:global tsOcHost "oc.example.com"
:global tsOcEmail "you@example.com"
:global tsOcLocations "to-uk=UK;to-de=Germany"
:global tsOcDefaultName "Iran"
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/install.rsc" dst-path=trafx-socks-install.rsc
/import trafx-socks-install.rsc
```

- **پورت:** پیش‌فرض 443 (`tsOcPort` برای عوض کردن). اگر سرویسی از خود روتر (مثل `www-ssl`، `reverse-proxy`،
  SSTP) یا قانون NAT دیگری این پورت را گرفته باشد، اسکریپت قبل از هر تغییری متوقف می‌شود و می‌گوید چه کنید.
- **گواهی (`tsOcHost` و `tsOcEmail`):** گواهی Let's Encrypt که خودکار تمدید می‌شود. رکورد A دامنه باید به IP روتر
  اشاره کند و پورت 80 روتر آزاد باشد. بدون این دو، گواهی self-signed است و کاربر هشدار امنیتی می‌بیند.
  اگر وب‌سرویس روتر روی پورت 80 است، با این دستور آن را به 8080 ببرید:

  ```
  /ip service set www port=8080
  ```

- **لوکیشن‌ها (`tsOcLocations`، اختیاری):** به شکل `خروجی=اسم`، جداشده با `;` (حداکثر ۱۰). «خروجی» یا اسم یک
  **routing table** است یا اسم یک **اینترفیس تونل نقطه‌به‌نقطه** (WireGuard، GRE، IPIP، ...) که اسکریپت برایش
  جدول و route می‌سازد. ترتیب منو همان ترتیب لیست است. کاربر در AnyConnect از منوی **Group** لوکیشن را انتخاب
  می‌کند (بعد از اتصال اول، لوکیشن‌ها در لیست اتصال‌های اپ هم اضافه می‌شوند)؛ پرچم کشور خودکار اضافه می‌شود.
  اگر می‌خواهید لوکیشن‌ها فقط در منوی Group باشند و به لیست اپ اضافه نشوند، این را هم بزنید:

  ```
  :global tsOcProfile "no"
  ```

- **`tsOcDefaultName`:** اسم ورودی بدون لوکیشن (خروج از `tsTunnel` یا مستقیم). اگر نمی‌خواهید این ورودی باشد
  و اولین لوکیشن پیش‌فرض شود، مقدار none بدهید:

  ```
  :global tsOcDefaultName "none"
  ```

### نصب دوباره، آپدیت، حذف

**نصب دوباره** (مثلاً برای اضافه کردن لوکیشن یا روشن کردن HTTP): فقط متغیرهای جدید را بزنید و دو خط آخر نصب
(fetch و import) را تکرار کنید. پنل، secret، تونل، دامنه و لوکیشن‌های قبلی از تنظیمات روتر برداشته
می‌شوند. مثلاً فقط برای روشن کردن HTTP:

```
:global tsHttp "yes"
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/install.rsc" dst-path=trafx-socks-install.rsc
/import trafx-socks-install.rsc
```

**آپدیت** به آخرین نسخه:

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/update.rsc" dst-path=trafx-socks-update.rsc
/import trafx-socks-update.rsc
```

**حذف کامل** (فقط چیزهایی که خودش ساخته پاک می‌شود؛ گواهی در پوشه‌ی `trafx-socks-data` روی دیسک می‌ماند):

```
/tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/uninstall.rsc" dst-path=trafx-socks-uninstall.rsc
/import trafx-socks-uninstall.rsc
```

### بررسی روی میکروتیک

```
/log print where message~"trafx"
```

باید این خط‌ها در لاگ دیده شود:

```
accounting-on acknowledged by panel
trafx-socks started
ocserv started
certificate ok
```

- خط اول یعنی ارتباط با پنل درست است.
- خط دوم یعنی پراکسی بالا آمده.
- دو خط آخر فقط با OpenConnect دیده می‌شوند (خط `certificate ok` فقط وقتی دامنه داده باشید).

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

**فقط SOCKS (بدون OpenConnect و دامنه):** خط OCSERV_ENABLED را این‌طور کنید:

```ini
OCSERV_ENABLED=0
```

**با OpenConnect:** این دو خط را با دامنه و ایمیل خودتان پر کنید:

```ini
OCSERV_HOST=oc.example.com
ACME_EMAIL=you@example.com
```

**HTTP و HTTPS پراکسی:** علامت # را از اول این دو خط بردارید تا این‌طور شوند (HTTPS به OpenConnect و دامنه
نیاز دارد):

```ini
HTTP_ENABLED=1
HTTPS_ENABLED=1
```

توضیح بقیه‌ی گزینه‌ها داخل همان فایل است.

ذخیره در nano: `Ctrl+O` و Enter، خروج: `Ctrl+X`.

**۴. اجرا:**

```bash
sysctl -w net.ipv4.ip_forward=1 && echo net.ipv4.ip_forward=1 > /etc/sysctl.d/90-trafx.conf
docker compose up -d
docker compose logs -f
```

در لاگ باید `accounting-on acknowledged by panel` و `trafx-socks started` (و با OpenConnect `ocserv started`)
ببینید. برای خروج از لاگ `Ctrl+C` (سرور روشن می‌ماند).

**۵. فایروال:** اگر فایروال دارید (مثلاً `ufw`) این پورت‌ها را باز کنید:

```bash
ufw allow 1080
ufw allow 443
ufw allow 80/tcp
ufw allow from 203.0.113.10 to any port 3799 proto udp
```

- پورت 1080: پراکسی
- پورت 443: OpenConnect
- پورت 80: فقط برای گرفتن گواهی
- پورت 3799: فقط از آی‌پی پنل، برای قطع کاربر و تغییر سرعت

**آپدیت:**

```bash
cd /opt/trafx && docker compose pull && docker compose up -d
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

نیاز به `tsHttp "yes"` یا `HTTP_ENABLED=1` دارد. در تنظیمات پراکسی دستگاه (Wi-Fi → Proxy → Manual) سرور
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

نام کاربری و رمز همان پنل است. اگر لوکیشن تعریف کرده‌اید، از منوی **Group** انتخاب کنید.

<a id="compat"></a>

## سازگاری با پنل‌ها

TrafX Access Server برای پنل شما یک **NAS (کلاینت RADIUS) معمولی** است، درست مثل یک میکروتیک یا سرور VPN.
هر پنل یا سرور RADIUS که این‌ها را دارد پشتیبانی می‌شود:

| کار | استاندارد | توضیح |
|---|---|---|
| ورود کاربر | RFC 2865، PAP | پورت 1812 UDP |
| ثبت مصرف (Start / Interim / Stop، Accounting-On/Off) | RFC 2866 | پورت 1813 UDP |
| قطع کاربر و تغییر سرعت (Disconnect / CoA) | RFC 5176 | پورت 3799 UDP، فقط از آی‌پی پنل، با Message-Authenticator |
| محدودیت سرعت | `Mikrotik-Rate-Limit` (VSA میکروتیک) | همان صفتی که پنل‌ها برای میکروتیک می‌فرستند، مثلاً `10M/20M` |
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
| `install and enable the container package first` | پکیج container نصب نیست ([آماده کردن روتر](#router-prep)). |
| کانتینر ساخته نمی‌شود یا خطای device-mode | `device-mode` را فعال و دکمه‌ی reset یا قطع برق را انجام نداده‌اید. |
| `routing table ... not found` | اسم `tsTunnel` اشتباه است؛ اسم درست را با [دستور لیست routing tableها](#rt-list) ببینید. |
| گواهی گرفته نمی‌شود | رکورد A دامنه به آی‌پی سرور نیست، Cloudflare Proxy روشن است، یا پورت 80 بسته یا گرفته شده است. |
| قطع کاربر از پنل کار نمی‌کند | پورت 3799 UDP از آی‌پی پنل به سرور باز نیست، یا پنل از آی‌پی دیگری درخواست می‌فرستد. |
| تلگرام وصل است ولی تماس برقرار نمی‌شود | از SOCKS5 استفاده کنید (نه HTTP) و پورت 1080 **UDP** هم باز باشد. |

اگر حل نشد، خروجی لاگ را در [تلگرام](https://t.me/trafxcloud) بفرستید. روی میکروتیک:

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
| `ghcr.io/trafxcloud/trafx-access-server:ocserv` | همان + OpenConnect (ocserv) |

amd64، arm64 و arm/v7. تگ نسخه‌دار هم هست (مثلاً `0.5.0` و `0.5.0-ocserv`).

## شرایط استفاده

استفاده رایگان است، بدون هیچ تضمینی («as is»). سورس برنامه عمومی نیست؛ این مخزن فقط اسکریپت‌های نصب و
راهنماست. بخش OpenConnect بر پایه‌ی ocserv (GPLv2، بدون تغییر) است.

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
RADIUS only: PAP authentication (RFC 2865, UDP 1812), accounting Start / Interim / Stop and Accounting-On/Off
(RFC 2866, UDP 1813), Disconnect and CoA (RFC 5176, UDP 3799, from the panel's IP only, with
Message-Authenticator), the `Mikrotik-Rate-Limit` VSA for speed (the same attribute panels send to MikroTik),
`Session-Timeout` and `Acct-Interim-Interval`.

- **SOCKS5** (TCP + UDP, incl. Telegram calls), **HTTP** and **HTTPS** proxy on one port (1080),
  and optional **OpenConnect / AnyConnect** (ocserv) on 443 with Let's Encrypt and several exit locations on
  one host name.
- One session per user and client address; exact byte counts, live rate-limit changes by CoA,
  Session-Timeout, panel Disconnect.
- Runs as a container on **MikroTik RouterOS 7** (x86_64, arm64, arm) or on **Linux with Docker**.

### Quick start

1. **Panel:** add a NAS with this server's public IP and a long random secret (type `other` in TrafX Radius,
   any generic type elsewhere). Give port 3799 if the panel asks for a disconnect port.
2. **MikroTik** (RouterOS 7, `container` package installed, `/system device-mode update container=yes` confirmed):

   ```
   :global tsPanel "203.0.113.10"
   :global tsSecret "LONG_RANDOM_SECRET"
   /tool fetch url="https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/mikrotik/install.rsc" dst-path=trafx-socks-install.rsc
   /import trafx-socks-install.rsc
   ```

   Optional globals: `tsTunnel` (routing table for user traffic), `tsPort`, `tsHttp "yes"`, `tsHttps "yes"`,
   `tsOcserv "yes"` with `tsOcHost` / `tsOcEmail` / `tsOcLocations` / `tsOcDefaultName`. Update and remove with
   `mikrotik/update.rsc` and `mikrotik/uninstall.rsc` the same way. Check with `/log print where message~"trafx"`.
3. **Linux:**

   ```bash
   mkdir -p /opt/trafx && cd /opt/trafx
   curl -fsSLO https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/docker-compose.yml
   curl -fsSL -o .env https://raw.githubusercontent.com/TrafXCloud/trafx-access-server/main/linux/env.example
   nano .env    # RADIUS_SERVER, RADIUS_SECRET, NAS_IP; OCSERV_ENABLED=0 for proxy only
   sysctl -w net.ipv4.ip_forward=1 && echo net.ipv4.ip_forward=1 > /etc/sysctl.d/90-trafx.conf
   docker compose up -d && docker compose logs -f
   ```

   Open 1080 TCP/UDP, 443 TCP/UDP, 80 TCP (certificate), and 3799 UDP from the panel only.
4. **Test:** `curl -x socks5h://USER:PASS@SERVER_IP:1080 https://ifconfig.me`, then look for the online
   session in the panel. Logs should show `accounting-on acknowledged by panel` and `trafx-socks started`.

Images: `ghcr.io/trafxcloud/trafx-access-server:latest` (proxy only) and `:ocserv` (with OpenConnect),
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
