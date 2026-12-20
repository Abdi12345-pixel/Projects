# LensaLoka MVP

Laravel REST API for the LensaLoka Flutter MVP.

## Requirements and setup

- PHP 8.3 or newer (Laravel 13 requirement)
- Composer

From PowerShell, first ensure your PHP 8.3 installation is ahead of older PHP versions in `PATH`, then run:

```powershell
Set-Location D:\Projects\LensaLoka\backend
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
composer install
php artisan key:generate
php artisan migrate --seed
php artisan storage:link
php artisan serve --host 0.0.0.0
```

A fresh `.env` copied from `.env.example` uses SQLite at `database\database.sqlite`; if the project already has an `.env`, keep its configured database driver. Uploaded portfolio images are stored on Laravel's public disk; payment proofs are stored on the private local disk.

Seeded development accounts use the password `password`:

| Role | Email |
| --- | --- |
| Client | `klien@lensaloka.test` |
| Vendor | `ruangcerita@lensaloka.test` |
| Vendor | `senjavisual@lensaloka.test` |
| Vendor | `lensaakademi@lensaloka.test` |
| Admin | `admin@lensaloka.test` |

## Main API routes

- `POST /api/auth/register`, `POST /api/auth/login`, `POST /api/auth/forgot-password`, `POST /api/auth/logout`, `GET /api/me`
- `GET /api/vendors`, `GET /api/vendors/{id}`, `GET /api/vendors/{id}/calendar`
- `PUT /api/vendor/profile`, `POST /api/vendor/packages`, `PUT|DELETE /api/vendor/packages/{id}`
- `POST /api/vendor/portfolio`, `DELETE /api/vendor/portfolio/{id}`
- `POST /api/vendor/calendar/blocks`, `DELETE /api/vendor/calendar/blocks/{date}`
- `POST /api/vendors/{id}/bookings`, `POST /api/bookings/{id}/accept|reject`, `GET /api/bookings`, `GET /api/bookings/{id}`
- `POST /api/bookings/{id}/payments`, `POST /api/bookings/{id}/confirm-event`
- `POST /api/bookings/{id}/preview`, `/approve-preview`, `/request-revision`, `/review`
- `GET /api/notifications`, `POST /api/notifications/{id}/read`, `/read-all`
- `GET /api/vendors/{id}/reviews`
- `POST /api/reports` (authenticated users can report a vendor)

Protected mobile routes use Laravel Sanctum bearer tokens. Booking dates are locked transactionally against the unique vendor/date calendar slot. If a vendor rejects a request or a pending request/DP expires, the slot is released for another booking.

Password recovery starts in the mobile app with `POST /api/auth/forgot-password`. The user receives a time-limited email link to set a new password in the browser; this revokes existing API sessions. The example environment uses `MAIL_MAILER=log`, so local reset emails are written to `storage\logs\laravel.log`. Configure the `MAIL_*` settings and set `APP_URL` to a publicly reachable backend URL to deliver usable links outside local development.

The deposit defaults to 30% and can be changed with `LENSALOKA_DEPOSIT_PERCENT`. Uploaded payment proofs remain private. Admins review them at `http://127.0.0.1:8000/admin/login`; the demo account is `admin@lensaloka.test` / `password`. The admin panel includes payment summaries/history, client/vendor records, vendor verification, portfolio moderation, and a user-report queue. New vendors remain hidden from search and cannot be booked until an admin verifies their completed profile. Approvals update booking state as `verified_simulated`; this is manual demo verification, not bank verification, a payment gateway, or real escrow.

Bookings awaiting a vendor response expire after 12 hours. Once accepted, the client has 24 hours to submit a DP proof. Rejected DP proofs can be replaced; pending proofs are not auto-expired while the admin is reviewing them. Run Laravel's scheduler during local demos to process expirations:

```powershell
php artisan schedule:work
```

In-app notifications and booking status history are stored in the database. Vendors also have a mobile dashboard for pending/active orders, completed-order revenue, upcoming schedules, and recent ratings/reviews. Clients can report vendors from the vendor profile; admins can close reports from the web panel. Push notifications (FCM) are not configured.

The API and public portfolio images allow cross-origin requests for local Flutter web development. Replace the wildcard `allowed_origins` in `config\cors.php` with the production app origins before deployment.

## Testing with Postman

Postman is used to send requests to the Laravel API; it does not replace the Laravel backend or Flutter app.

1. Start the API with `php artisan serve --host 127.0.0.1`.
2. In Postman, import `postman\LensaLoka Local.postman_collection.json` and `postman\LensaLoka Local.postman_environment.json`.
3. Select the **LensaLoka Local** environment. Its `baseUrl` is `http://127.0.0.1:8000/api`.
4. Run **Autentikasi → Login Klien (akun seed)** and **Login Vendor (akun seed)**. Their bearer tokens are saved in the selected environment automatically. The seeded password is `password`.
5. Run **Jelajah Vendor → Daftar Vendor (simpan ID pertama)** to match the vendor ID from login and save that vendor's first package ID for later requests.
6. Check **Kalender Vendor** and set the environment's `bookingDate` and `blockedDate` to future dates that are free. Update `month` to the month being checked (`YYYY-MM`).
7. Use **Booking dan Milestone** in order: create booking as the client, accept it as the vendor, submit the DP proof, approve it in the admin web panel, confirm Hari H and submit the preview as the vendor, approve it as the client, then submit and approve the balance proof.

For the payment and portfolio upload requests, choose a local file in the `proof` or `image` form-data field before sending. Payment proof accepts JPG, PNG, or PDF up to 5 MB. Payment verification and fund release remain simulations only.

## End-to-end demo

1. Sign in on Flutter as the client `klien@lensaloka.test` / `password` and explore vendors; alternatively register a new client or vendor in the app.
2. Sign in as `ruangcerita@lensaloka.test` / `password` on another device/session, then accept the client's booking under **Pesanan masuk**.
3. Return to the client, upload the DP proof, then review it in the admin web panel. The vendor can confirm Hari H only after the admin approves the proof.
4. As the vendor, submit preview and original-file links. As the client, approve the preview or request a revision.
5. Upload the balance proof as the client, approve it in the admin panel, then return to the client to access the original-file link and leave a review.

The seeder includes a completed sample booking to demonstrate history, milestones, and notifications. It is safe to rerun for the demo accounts and sample data.

Newly registered vendors can complete their profile and packages before an admin approves them under **Pengguna**. Authenticated users can submit a report from a vendor profile; admins review it under **Pengaduan**.

## Tests

```powershell
php artisan test
```
