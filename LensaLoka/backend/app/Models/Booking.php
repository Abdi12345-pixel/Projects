<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable([
    'client_id',
    'vendor_id',
    'vendor_package_id',
    'calendar_slot_id',
    'date',
    'event_location',
    'event_time',
    'expires_at',
    'revision_note',
    'total_amount',
    'deposit_amount',
    'status',
    'funds_status',
    'event_confirmed_at',
    'preview_url',
    'original_files_url',
    'preview_submitted_at',
    'approved_at',
    'completed_at',
])]
class Booking extends Model
{
    protected function casts(): array
    {
        return [
            'event_confirmed_at' => 'datetime',
            'expires_at' => 'datetime',
            'date' => 'date:Y-m-d',
            'preview_submitted_at' => 'datetime',
            'approved_at' => 'datetime',
            'completed_at' => 'datetime',
        ];
    }

    public function client(): BelongsTo
    {
        return $this->belongsTo(User::class, 'client_id');
    }

    public function vendor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'vendor_id');
    }

    public function package(): BelongsTo
    {
        return $this->belongsTo(VendorPackage::class, 'vendor_package_id');
    }

    public function calendarSlot(): BelongsTo
    {
        return $this->belongsTo(CalendarSlot::class);
    }

    public function paymentEvidence(): HasMany
    {
        return $this->hasMany(PaymentEvidence::class);
    }

    public function statusHistory(): HasMany
    {
        return $this->hasMany(BookingStatusHistory::class)->latest();
    }

    public function review(): HasOne
    {
        return $this->hasOne(VendorReview::class);
    }

    public function platformRevenue(): HasOne
    {
        return $this->hasOne(PlatformRevenue::class);
    }
}
