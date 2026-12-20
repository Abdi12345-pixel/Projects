<?php

namespace App\Services;

use App\Models\User;
use App\Models\UserNotification;

class VendorVerificationService
{
    public function sync(User $vendor): bool
    {
        if ($vendor->role !== 'vendor' || $vendor->vendor_verified_at !== null || ! $this->isComplete($vendor)) {
            return false;
        }

        $vendor->update(['vendor_verified_at' => now()]);
        UserNotification::create([
            'user_id' => $vendor->id,
            'title' => 'Profil vendor terverifikasi otomatis',
            'body' => 'Profil, paket, dan portfolio sudah lengkap. Profilmu kini tampil di pencarian klien.',
        ]);

        return true;
    }

    public function isComplete(User $vendor): bool
    {
        return filled($vendor->brand_name)
            && filled($vendor->city)
            && filled($vendor->specialization)
            && filled($vendor->whatsapp)
            && $vendor->packages()->exists()
            && $vendor->portfolioItems()->exists();
    }
}
