<?php

namespace App\Console\Commands;

use App\Models\Booking;
use App\Services\BookingLifecycle;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class ExpireUnpaidBookings extends Command
{
    protected $signature = 'bookings:expire-unpaid';

    protected $description = 'Release booking dates when a response or DP deadline expires';

    public function handle(BookingLifecycle $lifecycle): int
    {
        Booking::query()
            ->whereIn('status', ['pending_vendor', 'awaiting_dp'])
            ->whereNotNull('expires_at')
            ->where('expires_at', '<=', now())
            ->orderBy('id')
            ->chunkById(100, function ($bookings) use ($lifecycle): void {
                foreach ($bookings as $booking) {
                    DB::transaction(function () use ($booking, $lifecycle): void {
                        $locked = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
                        if (! in_array($locked->status, ['pending_vendor', 'awaiting_dp'], true)
                            || $locked->expires_at?->isFuture()) {
                            return;
                        }

                        if ($locked->status === 'awaiting_dp'
                            && $locked->paymentEvidence()
                                ->where('stage', 'deposit')
                                ->where('verification_status', 'pending')
                                ->exists()) {
                            return;
                        }

                        $expired = $lifecycle->transition(
                            $locked,
                            'expired',
                            null,
                            'Booking otomatis dibatalkan setelah batas waktu respons atau DP.',
                            ['expires_at' => null],
                        );
                        $lifecycle->releaseSlot($expired);
                        $lifecycle->notify(
                            $expired->client_id,
                            $expired->id,
                            'Booking kedaluwarsa',
                            'Batas waktu respons atau pembayaran DP telah berakhir.',
                        );
                        $lifecycle->notify(
                            $expired->vendor_id,
                            $expired->id,
                            'Booking kedaluwarsa',
                            'Tanggal kembali tersedia karena batas waktu pesanan berakhir.',
                        );
                    });
                }
            });

        $this->info('Booking kedaluwarsa sudah diproses.');

        return self::SUCCESS;
    }
}
