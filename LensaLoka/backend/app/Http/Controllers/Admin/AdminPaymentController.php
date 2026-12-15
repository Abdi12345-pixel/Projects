<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\PaymentEvidence;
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
        $payments = PaymentEvidence::with([
            'booking.client',
            'booking.vendor',
            'booking.package',
        ])
            ->where('verification_status', 'pending')
            ->latest()
            ->get();
        $recentPayments = PaymentEvidence::with([
            'booking.client',
            'booking.vendor',
            'booking.package',
        ])->latest()->limit(50)->get();
        $summary = [
            'pending_count' => PaymentEvidence::where('verification_status', 'pending')->count(),
            'pending_amount' => PaymentEvidence::where('verification_status', 'pending')->sum('amount'),
            'verified_count' => PaymentEvidence::where('verification_status', 'verified_simulated')->count(),
            'verified_amount' => PaymentEvidence::where('verification_status', 'verified_simulated')->sum('amount'),
            'rejected_count' => PaymentEvidence::where('verification_status', 'rejected')->count(),
        ];

        return view('admin.payments.index', compact('payments', 'recentPayments', 'summary'));
    }

    public function proof(PaymentEvidence $paymentEvidence): BinaryFileResponse
    {
        abort_unless(Storage::disk('local')->exists($paymentEvidence->proof_path), 404);

        return response()->file(Storage::disk('local')->path($paymentEvidence->proof_path));
    }

    public function approve(
        PaymentEvidence $paymentEvidence,
        BookingLifecycle $lifecycle,
    ): RedirectResponse {
        DB::transaction(function () use ($paymentEvidence, $lifecycle) {
            $payment = PaymentEvidence::whereKey($paymentEvidence->id)->lockForUpdate()->firstOrFail();
            $booking = Booking::whereKey($payment->booking_id)->lockForUpdate()->firstOrFail();

            abort_if($payment->verification_status !== 'pending', 409, 'Bukti ini sudah diproses.');

            if ($payment->stage === 'deposit') {
                abort_if($booking->status !== 'awaiting_dp', 409, 'Booking tidak lagi menunggu DP.');
                $payment->update([
                    'verification_status' => 'verified_simulated',
                    'verified_at' => now(),
                    'rejection_reason' => null,
                ]);
                $updated = $lifecycle->transition(
                    $booking,
                    'booked',
                    auth()->id(),
                    'Admin menyetujui bukti DP (simulasi).',
                    ['funds_status' => 'held', 'expires_at' => null],
                );
            } else {
                abort_if($booking->status !== 'awaiting_balance', 409, 'Booking tidak lagi menunggu pelunasan.');
                $payment->update([
                    'verification_status' => 'verified_simulated',
                    'verified_at' => now(),
                    'rejection_reason' => null,
                ]);
                $updated = $lifecycle->transition(
                    $booking,
                    'completed',
                    auth()->id(),
                    'Admin menyetujui bukti pelunasan dan serah terima (simulasi).',
                    [
                        'funds_status' => 'transferred',
                        'completed_at' => now(),
                    ],
                );
            }

            $title = $payment->stage === 'deposit' ? 'DP diverifikasi' : 'Pelunasan diverifikasi';
            $message = $payment->stage === 'deposit'
                ? 'Bukti DP disetujui admin (simulasi). Dana berstatus ditahan.'
                : 'Pelunasan disetujui admin (simulasi). File asli kini dapat diakses.';
            $lifecycle->notify($updated->client_id, $updated->id, $title, $message);
            $lifecycle->notify($updated->vendor_id, $updated->id, $title, $message);
        });

        return back()->with('status', 'Bukti pembayaran disetujui (simulasi).');
    }

    public function reject(
        Request $request,
        PaymentEvidence $paymentEvidence,
        BookingLifecycle $lifecycle,
    ): RedirectResponse {
        $validated = $request->validate([
            'reason' => ['required', 'string', 'max:1000'],
        ]);

        DB::transaction(function () use ($paymentEvidence, $lifecycle, $validated) {
            $payment = PaymentEvidence::whereKey($paymentEvidence->id)->lockForUpdate()->firstOrFail();
            $booking = Booking::whereKey($payment->booking_id)->lockForUpdate()->firstOrFail();

            abort_if($payment->verification_status !== 'pending', 409, 'Bukti ini sudah diproses.');

            $payment->update([
                'verification_status' => 'rejected',
                'verified_at' => null,
                'rejection_reason' => $validated['reason'],
            ]);

            if ($payment->stage === 'deposit' && $booking->status === 'awaiting_dp') {
                $booking->update(['expires_at' => now()->addHours(12)]);
            }

            $lifecycle->notify(
                $booking->client_id,
                $booking->id,
                'Bukti pembayaran perlu diperbaiki',
                'Alasan: '.$validated['reason'],
            );
            $lifecycle->notify(
                $booking->vendor_id,
                $booking->id,
                'Bukti pembayaran ditolak',
                'Admin menolak bukti pembayaran: '.$validated['reason'],
            );
        });

        return back()->with('status', 'Bukti pembayaran ditolak. Klien dapat mengirim ulang bukti.');
    }
}
