<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'user_id',
    'name',
    'description',
    'price',
    'duration_hours',
    'photo_count',
    'video_count',
])]
class VendorPackage extends Model
{
    public function vendor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }
}
