<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['user_id', 'image_path', 'caption', 'category'])]
class PortfolioItem extends Model
{
    public function vendor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }
}
