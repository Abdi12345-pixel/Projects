<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\User;
use App\Models\VendorReview;
use App\Services\BookingLifecycle;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class ReviewController extends Controller
{
    public function index(int $vendor): JsonResponse
    {
        $profile = User::where('role', 'vendor')->findOrFail($vendor);
        $reviews = $profile->vendorReviews()
            ->with('client:id,name')
            ->latest()
            ->limit(50)
            ->get()
            ->map(fn (VendorReview $review) => [
                'id' => $review->id,
                'rating' => $review->rating,
                'comment' => $review->comment,
                'client_name' => $review->client->name,
                'created_at' => $review->created_at?->toIso8601String(),
            ]);

        return response()->json([
            'data' => $reviews,
            'average_rating' => round((float) $profile->vendorReviews()->avg('rating'), 1),
            'reviews_count' => $profile->vendorReviews()->count(),
        ]);
    }

    public function store(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        abort_unless($booking->client_id === $request->user()->id, 403);
        abort_unless($booking->status === 'completed', 409, 'Ulasan tersedia setelah pesanan selesai.');

        $validated = $request->validate([
            'rating' => ['required', 'integer', 'between:1,5'],
            'comment' => ['nullable', 'string', 'max:1000'],
        ]);

        try {
            $review = DB::transaction(function () use ($request, $booking, $validated, $lifecycle) {
                $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
                abort_unless($lockedBooking->status === 'completed', 409, 'Ulasan tersedia setelah pesanan selesai.');
                abort_if($lockedBooking->review()->exists(), 409, 'Pesanan ini sudah diberi ulasan.');

                $review = VendorReview::create([
                    'booking_id' => $lockedBooking->id,
                    'client_id' => $request->user()->id,
                    'vendor_id' => $lockedBooking->vendor_id,
                    ...$validated,
                ]);
                $lifecycle->notify(
                    $lockedBooking->vendor_id,
                    $lockedBooking->id,
                    'Ulasan baru',
                    'Klien memberi '.$validated['rating'].' bintang untuk proyek yang selesai.',
                );

                return $review;
            });
        } catch (QueryException $exception) {
            if ($booking->review()->exists()) {
                return response()->json(['message' => 'Pesanan ini sudah diberi ulasan.'], 409);
            }

            throw $exception;
        }

        return response()->json(['data' => $review], 201);
    }
}
