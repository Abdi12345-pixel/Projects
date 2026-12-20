<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\PlatformRevenue;

class RevenueService
{
    public function recordBookingCommission(Booking $booking): ?PlatformRevenue
    {
        if ($booking->status !== 'completed') return null;

        $percent = (int) config('lensaloka.transaction_commission_percent', 5);
        $amount = (int) floor($booking->total_amount * $percent / 100);

        return PlatformRevenue::firstOrCreate([
            'booking_id' => $booking->id,
            'user_id' => $booking->vendor_id,
            'type' => 'transaction_commission',
            'amount' => $amount,
            'reference' => 'BOOKING-'.$booking->id,
            'status' => 'earned',
            'occurred_at' => now(),
        ]);
    }
}
