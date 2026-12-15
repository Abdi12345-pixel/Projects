<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\PaymentEvidence;
use App\Services\BookingLifecycle;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class PaymentController extends Controller
{
    public function store(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        abort_unless($booking->client_id === $request->user()->id, 403);

        $validated = $request->validate([
            'stage' => ['required', 'in:deposit,balance'],
            'transfer_method' => ['required', 'in:bank_transfer,ewallet'],
            'proof' => ['required', 'file', 'mimes:jpg,jpeg,png,pdf', 'max:5120'],
        ]);

        $expectedStatus = $validated['stage'] === 'deposit' ? 'awaiting_dp' : 'awaiting_balance';
        if ($booking->status !== $expectedStatus) {
            return response()->json(['message' => 'Tahap pembayaran ini belum dapat diproses.'], 409);
        }

        $previousProof = null;
        try {
            $evidence = DB::transaction(function () use (
                $request,
                $booking,
                $validated,
                $expectedStatus,
                &$previousProof,
            ) {
                $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
                if ($lockedBooking->status !== $expectedStatus) {
                    abort(409, 'Tahap pembayaran ini baru saja diproses.');
                }
                if ($validated['stage'] === 'deposit'
                    && $lockedBooking->expires_at?->isPast()) {
                    abort(409, 'Batas waktu pembayaran DP telah berakhir.');
                }

                $amount = $validated['stage'] === 'deposit'
                    ? $lockedBooking->deposit_amount
                    : $lockedBooking->total_amount - $lockedBooking->deposit_amount;
                $existing = $lockedBooking->paymentEvidence()
                    ->where('stage', $validated['stage'])
                    ->lockForUpdate()
                    ->first();

                if ($existing && $existing->verification_status !== 'rejected') {
                    abort(409, 'Bukti tahap pembayaran ini sudah menunggu atau selesai diverifikasi.');
                }

                $proofPath = $request->file('proof')->store('payment-proofs', 'local');
                $attributes = [
                    'amount' => $amount,
                    'transfer_method' => $validated['transfer_method'],
                    'proof_path' => $proofPath,
                    'verification_status' => 'pending',
                    'verified_at' => null,
                    'rejection_reason' => null,
                ];

                if ($existing) {
                    $previousProof = $existing->proof_path;
                    $existing->update($attributes);

                    return $existing->fresh();
                } else {
                    return PaymentEvidence::create([
                        'booking_id' => $lockedBooking->id,
                        'stage' => $validated['stage'],
                        ...$attributes,
                    ]);
                }
            });
            if ($previousProof !== null) {
                Storage::disk('local')->delete($previousProof);
            }
        } catch (QueryException $exception) {
            report($exception);

            return response()->json(['message' => 'Bukti pembayaran sedang diproses. Coba muat ulang pesanan.'], 409);
        }

        return response()->json([
            'message' => 'Bukti tersimpan dan menunggu verifikasi admin (simulasi).',
            'booking_id' => $booking->id,
            'verification_status' => $evidence->verification_status,
        ], 201);
    }
}
