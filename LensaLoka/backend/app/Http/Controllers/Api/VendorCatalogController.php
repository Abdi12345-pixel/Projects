<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;
use App\Services\VendorVerificationService;

class VendorCatalogController extends Controller
{
    public function createPackage(Request $request, VendorVerificationService $verification): JsonResponse
    {
        $package = $request->user()->packages()->create($this->validatePackage($request));
        $verification->sync($request->user()->fresh());

        return response()->json(['data' => $package], 201);
    }

    public function updatePackage(Request $request, int $package, VendorVerificationService $verification): JsonResponse
    {
        $vendorPackage = $request->user()->packages()->findOrFail($package);
        $vendorPackage->update($this->validatePackage($request));
        $verification->sync($request->user()->fresh());

        return response()->json(['data' => $vendorPackage->fresh()]);
    }

    public function deletePackage(Request $request, int $package): JsonResponse
    {
        $request->user()->packages()->findOrFail($package)->delete();

        return response()->json(['message' => 'Paket berhasil dihapus.']);
    }

    public function createPortfolioItem(Request $request, VendorVerificationService $verification): JsonResponse
    {
        $validated = $request->validate([
            'image' => ['required', 'image', 'max:5120'],
            'caption' => ['nullable', 'string', 'max:160'],
            'category' => ['required', Rule::in(config('lensaloka.categories'))],
        ]);

        $item = $request->user()->portfolioItems()->create([
            'image_path' => $request->file('image')->store('portfolio', 'public'),
            'caption' => $validated['caption'] ?? null,
            'category' => $validated['category'],
        ]);
        $verification->sync($request->user()->fresh());

        return response()->json([
            'data' => [
                'id' => $item->id,
                'image_url' => $request->getSchemeAndHttpHost().'/storage/'.$item->image_path,
                'caption' => $item->caption,
                'category' => $item->category,
            ],
        ], 201);
    }

    public function deletePortfolioItem(Request $request, int $portfolioItem): JsonResponse
    {
        $item = $request->user()->portfolioItems()->findOrFail($portfolioItem);
        Storage::disk('public')->delete($item->image_path);
        $item->delete();

        return response()->json(['message' => 'Karya berhasil dihapus.']);
    }

    private function validatePackage(Request $request): array
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'description' => ['nullable', 'string', 'max:2000'],
            'price' => ['required', 'integer', 'min:1'],
            'duration_hours' => ['required', 'integer', 'between:1,24'],
            'photo_count' => ['nullable', 'integer', 'min:0', 'max:1000'],
            'video_count' => ['nullable', 'integer', 'min:0', 'max:100'],
        ]);

        $validated['photo_count'] = $validated['photo_count'] ?? 0;
        $validated['video_count'] = $validated['video_count'] ?? 0;

        return $validated;
    }
}
