<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Models\VendorPackage;
use App\Services\VendorVerificationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Support\Carbon;

class VendorController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $filters = $request->validate([
            'search' => ['nullable', 'string', 'max:120'],
            'category' => ['nullable', Rule::in(config('lensaloka.categories'))],
            'city' => ['nullable', 'string', 'max:120'],
            'sort' => ['nullable', Rule::in(['price_asc', 'rating_desc'])],
        ]);
        $vendors = User::query()
            ->where('role', 'vendor')
            ->whereNotNull('vendor_verified_at')
            ->whereNotNull('brand_name')
            ->whereNotNull('city')
            ->when($filters['category'] ?? null, fn ($query, $category) => $query->where('specialization', $category))
            ->when($filters['city'] ?? null, fn ($query, $city) => $query->where('city', 'like', '%'.$city.'%'))
            ->when($filters['search'] ?? null, function ($query, $search) {
                $search = '%'.$search.'%';
                $query->where(function ($query) use ($search) {
                    $query->where('brand_name', 'like', $search)
                        ->orWhere('city', 'like', $search)
                        ->orWhere('specialization', 'like', $search);
                });
            })
            // Marketplace cards only need a single cover image. The detail
            // endpoint below still returns the complete portfolio.
            ->with([
                'packages',
                'portfolioItems' => fn ($query) => $query->oldest()->limit(1),
            ])
            ->withCount('portfolioItems')
            ->withCount('vendorReviews')
            ->withAvg('vendorReviews as average_rating', 'rating')
            ->withMin('packages as lowest_package_price', 'price')
            ->when(
                ($filters['sort'] ?? null) === 'price_asc',
                fn ($query) => $query->orderBy('lowest_package_price'),
            )
            ->when(
                ($filters['sort'] ?? null) === 'rating_desc',
                fn ($query) => $query->orderByDesc('average_rating'),
            )
            ->orderByRaw('CASE WHEN premium_until IS NOT NULL AND premium_until > ? THEN 0 ELSE 1 END', [Carbon::now()])
            ->orderByDesc('premium_until')
            ->orderBy('brand_name')
            ->get()
            ->map(fn (User $vendor) => $this->vendorData($vendor));

        return response()->json([
            'categories' => config('lensaloka.categories'),
            'data' => $vendors,
        ]);
    }

    public function show(int $vendor): JsonResponse
    {
        $profile = User::where('role', 'vendor')
            ->with(['packages', 'portfolioItems'])
            ->withCount('vendorReviews')
            ->withAvg('vendorReviews as average_rating', 'rating')
            ->findOrFail($vendor);

        return response()->json(['data' => $this->vendorData($profile)]);
    }

    public function updateProfile(Request $request, VendorVerificationService $verification): JsonResponse
    {
        $validated = $request->validate([
            'brand_name' => ['required', 'string', 'max:120'],
            'city' => ['required', 'string', 'max:120'],
            'specialization' => ['required', Rule::in(config('lensaloka.categories'))],
            'whatsapp' => ['required', 'regex:/^\+?[0-9]{8,15}$/'],
        ]);

        $request->user()->update($validated);
        $verification->sync($request->user()->fresh());

        return response()->json(['user' => $request->user()->only([
            'id',
            'name',
            'email',
            'role',
            'vendor_verified_at',
            'brand_name',
            'city',
            'specialization',
            'whatsapp',
        ])]);
    }

    private function vendorData(User $vendor): array
    {
        return [
            'id' => $vendor->id,
            'name' => $vendor->name,
            'brand_name' => $vendor->brand_name,
            'city' => $vendor->city,
            'specialization' => $vendor->specialization,
            'whatsapp' => $vendor->whatsapp,
            'vendor_verified_at' => $vendor->vendor_verified_at?->toIso8601String(),
            'premium_until' => $vendor->premium_until?->toIso8601String(),
            'premium_active' => $vendor->premium_until?->isFuture() ?? false,
            'average_rating' => round((float) ($vendor->average_rating ?? 0), 1),
            'reviews_count' => $vendor->vendor_reviews_count ?? 0,
            'portfolio_count' => $vendor->portfolio_items_count ?? $vendor->portfolioItems->count(),
            'packages' => $vendor->packages->map(fn (VendorPackage $package) => [
                'id' => $package->id,
                'name' => $package->name,
                'description' => $package->description,
                'price' => $package->price,
                'duration_hours' => $package->duration_hours,
                'photo_count' => $package->photo_count,
                'video_count' => $package->video_count,
            ]),
            'portfolio' => $vendor->portfolioItems->map(fn ($item) => [
                'id' => $item->id,
                'image_url' => $this->imageUrl($item->image_path),
                'caption' => $item->caption,
                'category' => $item->category,
            ]),
        ];
    }

    private function imageUrl(string $path): string
    {
        if (str_starts_with($path, 'https://') || str_starts_with($path, 'http://')) {
            return $path;
        }

        if (str_starts_with($path, 'demo/')) {
            return '/api/media/'.$path;
        }

        return '/api/media/storage/'.$path;
    }
}
