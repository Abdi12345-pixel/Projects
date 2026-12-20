<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'booking_id',
    'stage',
    'amount',
    'transfer_method',
    'proof_path',
    'verification_status',
    'verified_at',
    'rejection_reason',
    'gateway_order_id',
    'gateway_transaction_id',
    'gateway_status',
    'gateway_payment_type',
    'snap_token',
    'paid_at',
])]
class PaymentEvidence extends Model
{
    protected function casts(): array
    {
        return ['verified_at' => 'datetime', 'paid_at' => 'datetime'];
    }

    public function booking(): BelongsTo
    {
        return $this->belongsTo(Booking::class);
    }
}
