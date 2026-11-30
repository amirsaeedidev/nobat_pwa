# استقرار DateTime روی Cloudflare Worker

این پوشه زیرساخت انتشار مشترک را فراهم می‌کند. Worker با استفاده از hostname، تنظیمات عمومی سالن را از KV می‌خواند و فایل‌های وب را از binding استاتیک ارائه می‌کند.

## پیش‌نیازها

- دامنه اصلی تحت مدیریت Cloudflare
- DNS و SSL فعال
- Cloudflare Workers و KV
- خروجی وب Flutter که در پوشه ریشه `site/` قرار گرفته باشد

## آماده‌سازی

1. فایل `wrangler.toml.example` را به `wrangler.toml` کپی کن.
2. یک KV namespace با نام `TENANTS` بساز و شناسه آن را در فایل تنظیمات قرار بده.
3. برای هر سالن یک رکورد KV با کلید `tenant:<hostname>` ثبت کن.
4. مقدار KV فقط باید شامل اطلاعات عمومی مجاز باشد؛ هرگز service-role یا کلید محرمانه ثبت نکن.

نمونه مقدار KV:

```json
{
  "status": "active",
  "supabaseUrl": "https://PROJECT_REF.supabase.co",
  "publishableKey": "sb_publishable_PUBLIC_KEY",
  "businessId": "00000000-0000-4000-8000-000000000001",
  "publicSlug": "salon-a"
}
```

برای تعلیق سالن، مقدار `status` را به `suspended` تغییر بده یا رکورد آن را حذف کن.

## تست و انتشار

از ریشه مخزن:

```bash
node --test cloudflare/worker.test.mjs
flutter build web --release --output=site
```

پس از تکمیل تنظیمات Wrangler:

```bash
npx wrangler deploy --config cloudflare/wrangler.toml
```

برای production، route وایلدکارد دامنه را در تنظیمات Wrangler فعال کن و DNS را مطابق پنل Cloudflare تنظیم کن.

## دریافت تنظیمات در Flutter

نسخه وب ابتدا endpoint `/__datetime/config` را از Worker می‌خواند. در صورت نبود پاسخ معتبر، برنامه در حالت آفلاین Datamonck باقی می‌ماند و به تنظیمات build-time سالن دیگری متصل نمی‌شود. خروجی مشترک برای هر hostname تنظیمات همان سالن را دریافت می‌کند.

## محدودیت فعلی

Runtime config در Flutter بارگذاری و اعتبارسنجی می‌شود؛ اما Repositoryهای رزرو فعلی به عضویت احراز هویت‌شده وابسته‌اند. تا پیاده‌سازی API عمومی امن برای خواندن کاتالوگ و ثبت اتمیک نوبت، رزرو ناشناس را فعال نکنید.
