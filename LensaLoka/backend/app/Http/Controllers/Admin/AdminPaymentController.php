<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\PaymentEvidence;
use App\Models\PlatformRevenue;
use App\Services\BookingLifecycle;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\View\View;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class AdminPaymentController extends Controller
{
    public function index(): View
    {
        $recentPayments = PaymentEvidence::with(['booking.client', 'booking.vendor', 'booking.package'])
            ->latest()->limit(50)->get();
        $recentRevenue = PlatformRevenue::with(['booking.vendor', 'user'])
            ->latest('occurred_at')->limit(50)->get();
        $summary = [
            'payment_count' => PaymentEvidence::count(),
            'paid_amount' => PaymentEvidence::whereIn('verification_status', ['verified', 'verified_simulated'])->sum('amount'),
            'pending_count' => PaymentEvidence::where('verification_status', 'pending')->count(),
            'revenue_total' => PlatformRevenue::where('status', 'earned')->sum('amount'),
            'commission_total' => PlatformRevenue::where('type', 'transaction_commission')->where('status', 'earned')->sum('amount'),
            'premium_total' => PlatformRevenue::where('type', 'premium_subscription')->where('status', 'earned')->sum('amount'),
        ];

        return view('admin.payments.index', compact('recentPayments', 'recentRevenue', 'summary'));
    }

    public function proof(PaymentEvidence $paymentEvidence): BinaryFileResponse
    {
        abort_unless($paymentEvidence->proof_path && Storage::disk('local')->exists($paymentEvidence->proof_path), 404);
        return response()->file(Storage::disk('local')->path($paymentEvidence->proof_path));
    }

    public function approve(PaymentEvidence $paymentEvidence, BookingLifecycle $lifecycle): RedirectResponse
    {
        DB::transaction(function () use ($paymentEvidence, $lifecycle) {
            $payment = PaymentEvidence::whereKey($paymentEvidence->id)->lockForUpdate()->firstOrFail();
            $booking = Booking::whereKey($payment->booking_id)->lockForUpdate()->firstOrFail();
            abort_if($payment->verification_status !== 'pending', 409, 'Bukti ini sudah diproses.');
            $payment->update(['verification_status' => 'verified_simulated', 'verified_at' => now(), 'rejection_reason' => null]);
            if ($payment->stage === 'deposit') {
                abort_if($booking->status !== 'awaiting_dp', 409, 'Booking tidak lagi menunggu DP.');
                $updated = $lifecycle->transition($booking, 'booked', auth()->id(), 'Bukti DP legacy disetujui.', ['funds_status' => 'held', 'expires_at' => null]);
            } else {
                abort_if($booking->status !== 'awaiting_balance', 409, 'Booking tidak lagi menunggu pelunasan.');
                $updated = $lifecycle->transition($booking, 'completed', auth()->id(), 'Bukti pelunasan legacy disetujui.', ['funds_status' => 'transferred', 'completed_at' => now()]);
            }
            $lifecycle->notify($updated->client_id, $updated->id, 'Pembayaran diproses', 'Pembayaran booking telah diproses.');
        });
        return back()->with('status', 'Pembayaran legacy diproses.');
    }

    public function reject(Request $request, PaymentEvidence $paymentEvidence, BookingLifecycle $lifecycle): RedirectResponse
    {
        $validated = $request->validate(['reason' => ['required', 'string', 'max:1000']]);
        $paymentEvidence->update(['verification_status' => 'rejected', 'verified_at' => null, 'rejection_reason' => $validated['reason']]);
        return back()->with('status', 'Bukti legacy ditolak.');
    }
}
