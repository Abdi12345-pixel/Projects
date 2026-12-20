<?php

namespace App\Http\Controllers\Api;

use Illuminate\Support\Facades\Storage;

class MediaController
{
    public function show(string $disk, string $path)
    {
        abort_unless(in_array($disk, ['demo', 'storage'], true), 404);

        $file = $disk === 'demo'
            ? public_path('demo/'.$path)
            : Storage::disk('public')->path($path);

        abort_unless(is_file($file), 404);

        return response()->file($file);
    }
}
