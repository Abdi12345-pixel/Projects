# LensaLoka Flutter app

Flutter client for the LensaLoka Laravel API. It includes account registration/login, vendor discovery and profiles, portfolios and package prices, booking calendars, vendor profile/catalog management, WhatsApp links, an order-history tracker, in-app notifications, vendor dashboard metrics, and vendor reporting.

The supplied LensaLoka logo is used in the marketplace header and as the Android/iOS launcher icon.

## Run locally

Start the backend first using the instructions in `backend\README.md`. Then:

```powershell
Set-Location D:\Projects\LensaLoka\mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```

The default API URL targets the Android emulator. For Flutter web, use `http://127.0.0.1:8000/api`; for a physical device, pass the development computer's LAN address, for example `--dart-define=API_BASE_URL=http://192.168.1.10:8000/api`. The API server must be reachable from the device.

The saved sign-in token is stored locally. Payment receipts can be selected from the device gallery; the Laravel API validates the upload and keeps it on its private local disk.

## Validate

```powershell
flutter analyze
flutter test
```
