<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable(['vendor_id', 'date', 'status'])]
class CalendarSlot extends Model
{
    protected function casts(): array
    {
        return ['date' => 'date:Y-m-d'];
    }

    public function vendor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'vendor_id');
    }

    public function booking(): HasOne
    {
        return $this->hasOne(Booking::class);
    }
}
