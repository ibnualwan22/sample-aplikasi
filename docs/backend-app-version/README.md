# Endpoint Versi Minimum Aplikasi SIAKAD

Endpoint opsional ini dipakai oleh `AppUpdateService` di aplikasi Flutter (`GET /api/mobile/app-version`) sebagai pendamping Google Play `in_app_update`.

## Pemasangan di Repo SIAKAD (Next.js App Router)
1. Salin `route.ts` ke `src/app/api/mobile/app-version/route.ts` di repo SIAKAD.
2. Pastikan route `/api/mobile/app-version` bersifat publik (tanpa wajib cookie login, sama seperti `/api/mobile/agenda`).
3. Atur environment variable di server SIAKAD:
   - `MOBILE_MIN_VERSION_CODE` -> **hanya naikkan setelah versi tersebut berstatus Live 100% di Play Store Production**.
   - `MOBILE_LATEST_VERSION_CODE` -> versi build terbaru di Play Store.
   - `MOBILE_FORCE_UPDATE` -> `true` (blokir sampai update) atau `false` (tawaran opsional).

## Pencegahan Loop Update
- Aplikasi Flutter membaca `versionCode` asli dari `PackageInfoCompat.getLongVersionCode()` di `MainActivity.kt` (bukan konstanta manual), dan membandingkannya sebagai integer (`installedVersionCode < minVersionCode`).
- Endpoint mengembalikan `Cache-Control: no-store` agar proxy/CDN tidak menyimpan respons lama.
