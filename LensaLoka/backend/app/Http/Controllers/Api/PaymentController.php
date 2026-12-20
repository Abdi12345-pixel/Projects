<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\PaymentEvidence;
use App\Models\PlatformRevenue;
use App\Models\PremiumSubscription;
use App\Services\BookingLifecycle;
use App\Services\MidtransService;
use App\Services\RevenueService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class PaymentController extends Controller
{
    public function createPremiumPayment(Request $request, MidtransService $midtrans): JsonResponse
    {
        abort_unless($request->user()->role === 'vendor', 403);
        $amount = (int) config('lensaloka.premium_monthly_amount', 99000);
        $orderId = 'LENSALOKA-PREMIUM-'.$request->user()->id.'-'.Str::upper(Str::random(8));
        $origin = $request->headers->get('Origin');
        $originHost = $origin ? parse_url($origin, PHP_URL_HOST) : null;
        $finishBase = in_array($originHost, ['localhost', '127.0.0.1'], true)
            ? $origin
            : config('services.midtrans.finish_url');
        $finishUrl = rtrim((string) $finishBase, '/').
            '/?premium=success';

        $snap = $midtrans->createSnapTransaction([
            'transaction_details' => ['order_id' => $orderId, 'gross_amount' => $amount],
            'customer_details' => [
                'first_name' => $request->user()->name,
                'email' => $request->user()->email,
            ],
            'item_details' => [[
                'id' => 'premium-vendor-30-days',
                'price' => $amount,
                'quantity' => 1,
                'name' => 'Premium Vendor 30 hari',
            ]],
            'callbacks' => ['finish' => $finishUrl],
        ]);

        $subscription = PremiumSubscription::create([
            'user_id' => $request->user()->id,
            'order_id' => $orderId,
            'amount' => $amount,
            'status' => 'pending',
        ]);

        return response()->json([
            'data' => [
                'subscription_id' => $subscription->id,
                'order_id' => $orderId,
                'redirect_url' => $snap['redirect_url'] ?? null,
            ],
        ], 201);
    }

    public function createGatewayPayment(
        Request $request,
        Booking $booking,
        MidtransService $midtrans,
    ): JsonResponse {
        abort_unless($booking->client_id === $request->user()->id, 403);
        $validated = $request->validate(['stage' => ['required', 'in:deposit,balance']]);
        $expectedStatus = $validated['stage'] === 'deposit' ? 'awaiting_dp' : 'awaiting_balance';
        abort_unless($booking->status === $expectedStatus, 409, 'Tahap pembayaran ini belum dapat diproses.');
        if ($validated['stage'] === 'deposit' && $booking->expires_at?->isPast()) {
            abort(409, 'Batas waktu pembayaran DP telah berakhir.');
        }

        $amount = $validated['stage'] === 'deposit'
            ? $booking->deposit_amount
            : $booking->total_amount - $booking->deposit_amount;
        $existing = $booking->paymentEvidence()->where('stage', $validated['stage'])->first();
        if ($existing && $existing->verification_status === 'pending' && $existing->snap_token) {
            $redirectBase = config('services.midtrans.is_production')
                ? 'https://app.midtrans.com/snap/v4/redirection/'
                : 'https://app.sandbox.midtrans.com/snap/v4/redirection/';

            return response()->json([
                'data' => [
                    'payment_id' => $existing->id,
                    'order_id' => $existing->gateway_order_id,
                    'token' => $existing->snap_token,
                    'redirect_url' => $redirectBase.$existing->snap_token,
                ],
            ]);
        }
        abort_if($existing && $existing->verification_status === 'verified', 409, 'Pembayaran ini sudah selesai.');

        $orderId = 'LENSALOKA-'.$booking->id.'-'.Str::upper(Str::random(8));
        $origin = $request->headers->get('Origin');
        $originHost = $origin ? parse_url($origin, PHP_URL_HOST) : null;
        $finishBase = in_array($originHost, ['localhost', '127.0.0.1'], true)
            ? $origin
            : config('services.midtrans.finish_url');
        $finishUrl = rtrim((string) $finishBase, '/')
            .'/?payment=success&booking_id='.$booking->id;
        $snap = $midtrans->createSnapTransaction([
            'transaction_details' => ['order_id' => $orderId, 'gross_amount' => $amount],
            'customer_details' => ['first_name' => $booking->client->name, 'email' => $booking->client->email],
            'item_details' => [[
                'id' => $booking->package->id,
                'price' => $amount,
                'quantity' => 1,
                'name' => ucfirst($validated['stage']).' booking #'.$booking->id,
            ]],
            'callbacks' => ['finish' => $finishUrl],
        ]);

        $attributes = [
            'amount' => $amount,
            'transfer_method' => 'midtrans',
            'proof_path' => '',
            'verification_status' => 'pending',
            'gateway_order_id' => $orderId,
            'gateway_status' => 'pending',
            'snap_token' => $snap['token'] ?? null,
        ];
        if ($existing) {
            $existing->update($attributes);
            $payment = $existing->fresh();
        } else {
            $payment = $booking->paymentEvidence()->create(['stage' => $validated['stage'], ...$attributes]);
        }

        return response()->json([
            'data' => ['payment_id' => $payment->id, 'order_id' => $orderId, 'token' => $snap['token'] ?? null, 'redirect_url' => $snap['redirect_url'] ?? null],
        ], 201);
    }

    public function syncPremiumPayment(Request $request, MidtransService $midtrans): JsonResponse
    {
        abort_unless($request->user()->role === 'vendor', 403);
        $subscription = PremiumSubscription::where('user_id', $request->user()->id)
            ->where('status', 'pending')
            ->latest()
            ->first();
        if (! $subscription) {
            return response()->json(['message' => 'Belum ada pembayaran premium yang menunggu.'], 404);
        }

        $data = $midtrans->getTransactionStatus($subscription->order_id);
        $status = $data['transaction_status'] ?? 'pending';
        if (in_array($status, ['settlement', 'capture'], true)) {
            DB::transaction(function () use ($subscription) {
                $locked = PremiumSubscription::whereKey($subscription->id)->lockForUpdate()->firstOrFail();
                if ($locked->status === 'paid') return;
                $now = now();
                $endsAt = $now->copy()->addDays(30);
                $locked->update(['status' => 'paid', 'paid_at' => $now, 'starts_at' => $now, 'ends_at' => $endsAt]);
                $user = $locked->user()->lockForUpdate()->firstOrFail();
                $user->update(['premium_plan' => 'monthly', 'premium_until' => $endsAt]);
                PlatformRevenue::firstOrCreate(
                    ['reference' => $locked->order_id],
                    ['user_id' => $user->id, 'type' => 'premium_subscription', 'amount' => $locked->amount, 'status' => 'earned', 'occurred_at' => $now],
                );
            });
        } else {
            $subscription->update(['status' => $status]);
        }

        return response()->json(['message' => 'Status premium disinkronkan.', 'gateway_status' => $status]);
    }

    public function syncGatewayPayment(
        Request $request,
        Booking $booking,
        MidtransService $midtrans,
        BookingLifecycle $lifecycle,
        RevenueService $revenue,
    ): JsonResponse {
        abort_unless($booking->client_id === $request->user()->id, 403);
        $payment = $booking->paymentEvidence()
            ->where('transfer_method', 'midtrans')
            ->latest()
            ->first();
        if (! $payment) {
            return response()->json(['message' => 'Belum ada transaksi Midtrans.'], 404);
        }

        $data = $midtrans->getTransactionStatus($payment->gateway_order_id);
        $status = $data['transaction_status'] ?? 'pending';
        DB::transaction(function () use ($payment, $data, $status, $lifecycle, $revenue) {
            $locked = PaymentEvidence::whereKey($payment->id)->lockForUpdate()->firstOrFail();
            $locked->update([
                'gateway_status' => $status,
                'gateway_transaction_id' => $data['transaction_id'] ?? null,
                'gateway_payment_type' => $data['payment_type'] ?? null,
                'verification_status' => in_array($status, ['settlement', 'capture'], true) ? 'verified' : ($status === 'pending' ? 'pending' : 'rejected'),
                'verified_at' => in_array($status, ['settlement', 'capture'], true) ? now() : null,
                'paid_at' => in_array($status, ['settlement', 'capture'], true) ? now() : null,
            ]);
            if (! in_array($status, ['settlement', 'capture'], true)) return;
            $lockedBooking = Booking::whereKey($locked->booking_id)->lockForUpdate()->firstOrFail();
            if ($locked->stage === 'deposit' && $lockedBooking->status === 'awaiting_dp') {
                $updated = $lifecycle->transition($lockedBooking, 'booked', null, 'DP dikonfirmasi oleh Midtrans.', ['funds_status' => 'held', 'expires_at' => null]);
            } elseif ($locked->stage === 'balance' && $lockedBooking->status === 'awaiting_balance') {
                $updated = $lifecycle->transition($lockedBooking, 'completed', null, 'Pelunasan dikonfirmasi oleh Midtrans.', ['funds_status' => 'transferred', 'completed_at' => now()]);
            } else return;
            $lifecycle->notify($updated->client_id, $updated->id, 'Pembayaran berhasil', 'Pembayaran telah dikonfirmasi otomatis oleh Midtrans.');
            $lifecycle->notify($updated->vendor_id, $updated->id, 'Pembayaran diterima', 'Pembayaran booking telah dikonfirmasi otomatis oleh Midtrans.');
            $revenue->recordBookingCommission($updated);
        });

        return response()->json(['message' => 'Status pembayaran disinkronkan.', 'gateway_status' => $status]);
    }

    public function midtransNotification(
        Request $request,
        MidtransService $midtrans,
        BookingLifecycle $lifecycle,
        RevenueService $revenue,
    ): JsonResponse
    {
        $data = $request->validate([
            'order_id' => ['required', 'string'], 'status_code' => ['required', 'string'],
            'gross_amount' => ['required', 'string'], 'signature_key' => ['required', 'string'],
            'transaction_status' => ['required', 'string'],
            'transaction_id' => ['nullable', 'string'], 'payment_type' => ['nullable', 'string'],
        ]);
        abort_unless($midtrans->isValidSignature($data['order_id'], $data['status_code'], $data['gross_amount'], $data['signature_key']), 403);
        $payment = PaymentEvidence::where('gateway_order_id', $data['order_id'])->first();
        if (! $payment) {
            $subscription = PremiumSubscription::where('order_id', $data['order_id'])->first();
            if (! $subscription) return response()->json(['message' => 'Order tidak ditemukan.'], 404);

            if (in_array($data['transaction_status'], ['settlement', 'capture'], true)) {
                DB::transaction(function () use ($subscription, $data) {
                    $locked = PremiumSubscription::whereKey($subscription->id)->lockForUpdate()->firstOrFail();
                    if ($locked->status === 'paid') return;
                    $now = now();
                    $endsAt = $now->copy()->addDays(30);
                    $locked->update(['status' => 'paid', 'paid_at' => $now, 'starts_at' => $now, 'ends_at' => $endsAt]);
                    $user = $locked->user()->lockForUpdate()->firstOrFail();
                    $user->update(['premium_plan' => 'monthly', 'premium_until' => $endsAt]);
                    PlatformRevenue::firstOrCreate(
                        ['reference' => $locked->order_id],
                        [
                            'user_id' => $user->id,
                            'type' => 'premium_subscription',
                            'amount' => $locked->amount,
                            'status' => 'earned',
                            'occurred_at' => $now,
                        ],
                    );
                });
            } else {
                $subscription->update(['status' => $data['transaction_status']]);
            }

            return response()->json(['message' => 'Notifikasi premium diproses.']);
        }

        DB::transaction(function () use ($payment, $data, $lifecycle, $revenue) {
            $locked = PaymentEvidence::whereKey($payment->id)->lockForUpdate()->firstOrFail();
            $status = $data['transaction_status'];
            $locked->update([
                'gateway_status' => $status,
                'gateway_transaction_id' => $data['transaction_id'] ?? null,
                'gateway_payment_type' => $data['payment_type'] ?? null,
                'verification_status' => in_array($status, ['settlement', 'capture'], true) ? 'verified' : ($status === 'pending' ? 'pending' : 'rejected'),
                'verified_at' => in_array($status, ['settlement', 'capture'], true) ? now() : null,
                'paid_at' => in_array($status, ['settlement', 'capture'], true) ? now() : null,
            ]);
            if (! in_array($status, ['settlement', 'capture'], true)) return;
            $booking = Booking::whereKey($locked->booking_id)->lockForUpdate()->firstOrFail();
            if ($locked->stage === 'deposit' && $booking->status === 'awaiting_dp') {
                $updated = $lifecycle->transition($booking, 'booked', null, 'DP dibayar melalui Midtrans.', ['funds_status' => 'held', 'expires_at' => null]);
            } elseif ($locked->stage === 'balance' && $booking->status === 'awaiting_balance') {
                $updated = $lifecycle->transition($booking, 'completed', null, 'Pelunasan dibayar melalui Midtrans.', ['funds_status' => 'transferred', 'completed_at' => now()]);
            } else return;
            $lifecycle->notify($updated->client_id, $updated->id, 'Pembayaran berhasil', 'Pembayaran Anda telah dikonfirmasi Midtrans.');
            $lifecycle->notify($updated->vendor_id, $updated->id, 'Pembayaran diterima', 'Pembayaran booking telah dikonfirmasi Midtrans.');
            $revenue->recordBookingCommission($updated);
        });
        return response()->json(['message' => 'Notifikasi diproses.']);
    }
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
