<?php

namespace Database\Seeders;

use App\Models\Booking;
use App\Models\BookingStatusHistory;
use App\Models\CalendarSlot;
use App\Models\PaymentEvidence;
use App\Models\PortfolioItem;
use App\Models\User;
use App\Models\UserNotification;
use App\Models\VendorPackage;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $client = User::firstOrCreate(
            ['email' => 'klien@lensaloka.test'],
            [
                'name' => 'Nadia Pratama',
                'password' => Hash::make('password'),
                'role' => 'client',
            ],
        );
        User::firstOrCreate(
            ['email' => 'admin@lensaloka.test'],
            [
                'name' => 'Admin LensaLoka',
                'password' => Hash::make('password'),
                'role' => 'admin',
            ],
        );

        $vendors = [
            [
                'email' => 'ruangcerita@lensaloka.test',
                'name' => 'Alya Putri',
                'brand_name' => 'Ruang Cerita Studio',
                'city' => 'Bandung',
                'specialization' => 'Wedding',
                'whatsapp' => '+628123456789',
                'package' => ['Wedding Intimate', 2500000, 6, 200, 1],
            ],
            [
                'email' => 'senjavisual@lensaloka.test',
                'name' => 'Bima Santoso',
                'brand_name' => 'Senja Visual',
                'city' => 'Jakarta',
                'specialization' => 'Event',
                'whatsapp' => '+628123456780',
                'package' => ['Event Highlights', 1800000, 4, 150, 1],
            ],
            [
                'email' => 'lensaakademi@lensaloka.test',
                'name' => 'Citra Maharani',
                'brand_name' => 'Lensa Akademi',
                'city' => 'Yogyakarta',
                'specialization' => 'Wisuda',
                'whatsapp' => '+628123456781',
                'package' => ['Wisuda Personal', 750000, 2, 60, 0],
            ],
        ];

        foreach ($vendors as $data) {
            $packageData = $data['package'];
            unset($data['package']);
            $vendor = User::firstOrCreate(
                ['email' => $data['email']],
                [...$data, 'password' => Hash::make('password'), 'role' => 'vendor'],
            );
            if ($vendor->vendor_verified_at === null) {
                $vendor->update(['vendor_verified_at' => now()]);
            }
            VendorPackage::firstOrCreate(
                ['user_id' => $vendor->id, 'name' => $packageData[0]],
                [
                    'price' => $packageData[1],
                    'duration_hours' => $packageData[2],
                    'photo_count' => $packageData[3],
                    'video_count' => $packageData[4],
                    'description' => 'Paket dokumentasi pilihan dari '.$vendor->brand_name.'.',
                ],
            );

            PortfolioItem::firstOrCreate(
                ['user_id' => $vendor->id, 'caption' => 'Karya pilihan '.$vendor->brand_name],
                [
                    'image_path' => 'https://images.unsplash.com/photo-1519741497674-611481863552?w=1200',
                    'category' => $vendor->specialization,
                ],
            );
        }

        $vendor = User::where('email', 'ruangcerita@lensaloka.test')->firstOrFail();
        $package = $vendor->packages()->where('name', 'Wedding Intimate')->firstOrFail();
        $sampleDate = '2026-11-22';
        $slot = CalendarSlot::firstOrCreate(
            ['vendor_id' => $vendor->id, 'date' => $sampleDate],
            ['status' => 'booked'],
        );
        $booking = Booking::firstOrCreate(
            [
                'client_id' => $client->id,
                'vendor_id' => $vendor->id,
                'date' => $sampleDate,
            ],
            [
                'vendor_package_id' => $package->id,
                'calendar_slot_id' => $slot->id,
                'total_amount' => $package->price,
                'deposit_amount' => (int) ceil($package->price * 0.3),
                'status' => 'completed',
                'funds_status' => 'transferred',
                'event_confirmed_at' => '2026-11-22 12:00:00',
                'preview_url' => 'https://example.com/demo-preview',
                'original_files_url' => 'https://example.com/demo-originals',
                'preview_submitted_at' => '2026-11-23 12:00:00',
                'approved_at' => '2026-11-24 12:00:00',
                'completed_at' => '2026-11-25 12:00:00',
            ],
        );

        foreach (['deposit', 'balance'] as $stage) {
            PaymentEvidence::firstOrCreate(
                ['booking_id' => $booking->id, 'stage' => $stage],
                [
                    'amount' => $stage === 'deposit'
                        ? $booking->deposit_amount
                        : $booking->total_amount - $booking->deposit_amount,
                    'transfer_method' => 'bank_transfer',
                    'proof_path' => 'demo/payment-proof.pdf',
                    'verification_status' => 'verified_simulated',
                    'verified_at' => now(),
                ],
            );
        }

        $history = [
            [null, 'pending_vendor', 'Permintaan booking demo dibuat.'],
            ['pending_vendor', 'awaiting_dp', 'Vendor menerima booking demo.'],
            ['awaiting_dp', 'booked', 'DP diverifikasi (simulasi).'],
            ['booked', 'event_confirmed', 'Hari H dikonfirmasi.'],
            ['event_confirmed', 'preview_submitted', 'Preview dikirim.'],
            ['preview_submitted', 'awaiting_balance', 'Hasil disetujui.'],
            ['awaiting_balance', 'completed', 'Pelunasan diverifikasi (simulasi).'],
        ];
        foreach ($history as [$from, $to, $note]) {
            BookingStatusHistory::firstOrCreate(
                ['booking_id' => $booking->id, 'to_status' => $to],
                [
                    'actor_id' => null,
                    'from_status' => $from,
                    'note' => $note,
                ],
            );
        }

        UserNotification::firstOrCreate(
            [
                'user_id' => $client->id,
                'booking_id' => $booking->id,
                'title' => 'Pesanan contoh selesai',
            ],
            ['body' => 'Progres booking demo berhasil melewati semua milestone.'],
        );
    }
}
