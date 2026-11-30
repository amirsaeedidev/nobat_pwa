# معماری انتشار دوگانه DateTime

DateTime از یک نسخه مشترک کد وب پشتیبانی خواهد کرد و دو مسیر انتشار خواهد داشت:

1. Cloudflare Worker + Static Assets + KV tenant registry
2. هاست معمولی (cPanel/Apache یا Static Hosting) با تنظیمات runtime مخصوص هر سالن

هر سالن یک زیردامنه و یک پروژه Supabase مستقل دارد. هیچ دیتابیس مشترکی بین سالن‌ها وجود ندارد.

## قرارداد تنظیمات عمومی مشتری

فیلدهای مجاز برای runtime config:

- `supabaseUrl`: آدرس HTTPS پروژه Supabase همان سالن
- `publishableKey`: کلید publishable یا anon عمومی
- `businessId`: شناسه مجموعه در همان پروژه
- `publicSlug`: شناسه عمومی فرم

اطلاعات محرمانه، service-role key، رمز مدیر یا کلید سرویس ثالث نباید در config عمومی قرار بگیرد.

## تفاوت دو روش

### Cloudflare Worker

- کد وب یک‌بار deploy می‌شود.
- Worker از hostname درخواست، رکورد `tenant:<hostname>` را در KV پیدا می‌کند.
- endpoint `/__datetime/config` فقط تنظیمات عمومی همان hostname را برمی‌گرداند.
- درخواست‌های ناشناخته یا سالن‌های تعلیق‌شده رد می‌شوند.

### هاست معمولی

- همان خروجی Flutter روی document root قرار می‌گیرد.
- برای هر مشتری، فایل `datetime-config.json` مختص همان سالن نصب می‌شود.
- برای به‌روزرسانی برنامه، همان artifact جدید روی هاست مشتری منتشر می‌شود.

## وضعیت پیاده‌سازی

این commit فقط foundation انتشار، قالب Worker، نمونه config، تنظیمات Apache و تست‌های واحد Worker را اضافه می‌کند. اتصال Flutter به runtime config، ساخت public-only booking entrypoint، tenant provisioning دستی، تنظیمات فرم وب، پرداخت/رسید و cache invalidation مراحل بعدی هستند. این مرحله را به‌تنهایی نباید انتشار نهایی رزرو تلقی کرد.
