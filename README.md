# LensaLoka

Platform marketplace fotografi dengan:

- `LensaLoka/backend` — REST API dan admin panel berbasis Laravel.
- `LensaLoka/mobile` — aplikasi client/vendor berbasis Flutter.

## Struktur project

```text
LensaLoka/
├── backend/   # Laravel API
└── mobile/    # Flutter app
```

## Menjalankan backend

Dokumentasi instalasi dan endpoint tersedia di [LensaLoka/backend/README.md](LensaLoka/backend/README.md).

```powershell
Set-Location LensaLoka/backend
Copy-Item .env.example .env
composer install
php artisan key:generate
php artisan migrate --seed
php artisan serve
```

## Menjalankan aplikasi Flutter

```powershell
Set-Location LensaLoka/mobile
flutter pub get
flutter run
```

File environment lokal seperti `.env` tidak disimpan di repository. Gunakan `.env.example` sebagai template konfigurasi.
