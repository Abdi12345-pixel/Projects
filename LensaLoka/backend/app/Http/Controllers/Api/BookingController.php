<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\CalendarSlot;
use App\Models\User;
use App\Models\VendorPackage;
use App\Services\BookingLifecycle;
use Carbon\Carbon;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class BookingController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $query = $user->role === 'vendor'
            ? $user->vendorBookings()
            : $user->clientBookings();

        $bookings = $query->with([
            'client',
            'vendor',
            'package',
            'calendarSlot',
            'paymentEvidence',
            'statusHistory',
            'review',
        ])
            ->latest()
            ->get()
            ->map(fn (Booking $booking) => $this->bookingData($booking, $user));

        return response()->json(['data' => $bookings]);
    }

    public function store(Request $request, int $vendor, BookingLifecycle $lifecycle): JsonResponse
    {
        $profile = User::where('role', 'vendor')->findOrFail($vendor);
        abort_unless($profile->vendor_verified_at !== null, 409, 'Vendor belum diverifikasi admin.');
        $validated = $request->validate([
            'package_id' => [
                'required',
                Rule::exists('vendor_packages', 'id')->where('user_id', $profile->id),
            ],
            'date' => ['required', 'date_format:Y-m-d', 'after_or_equal:today'],
            'event_location' => ['required', 'string', 'min:5', 'max:500'],
            'event_time' => ['required', 'date_format:H:i'],
        ]);

        $eventAt = Carbon::createFromFormat(
            'Y-m-d H:i',
            $validated['date'].' '.$validated['event_time'],
            config('app.timezone'),
        );
        if ($eventAt->isPast()) {
            return response()->json(['message' => 'Tanggal dan jam acara harus berada di masa depan.'], 422);
        }

        $package = VendorPackage::where('user_id', $profile->id)->findOrFail($validated['package_id']);

        try {
            $booking = DB::transaction(function () use ($request, $profile, $package, $validated, $lifecycle) {
                $slot = CalendarSlot::where('vendor_id', $profile->id)
                    ->whereDate('date', $validated['date'])
                    ->lockForUpdate()
                    ->first();

                if ($slot && in_array($slot->status, ['blocked', 'booked'], true)) {
                    abort(409, 'Tanggal ini tidak tersedia.');
                }

                $slot ??= CalendarSlot::create([
                    'vendor_id' => $profile->id,
                    'date' => $validated['date'],
                    'status' => 'booked',
                ]);
                if ($slot->status !== 'booked') {
                    $slot->update(['status' => 'booked']);
                }
                $depositAmount = (int) ceil(
                    $package->price * (config('lensaloka.deposit_percent') / 100)
                );

                $booking = Booking::create([
                    'client_id' => $request->user()->id,
                    'vendor_id' => $profile->id,
                    'vendor_package_id' => $package->id,
                    'calendar_slot_id' => $slot->id,
                    'date' => $validated['date'],
                    'event_location' => trim($validated['event_location']),
                    'event_time' => $validated['event_time'],
                    'expires_at' => now()->addHours(12),
                    'total_amount' => $package->price,
                    'deposit_amount' => $depositAmount,
                    'status' => 'pending_vendor',
                    'funds_status' => 'not_received',
                ]);
                $lifecycle->recordInitial($booking, $request->user()->id);
                $lifecycle->notify(
                    $profile->id,
                    $booking->id,
                    'Permintaan booking baru',
                    'Ada permintaan booking pada '.$validated['date'].'.',
                );

                return $booking;
            });
        } catch (QueryException $exception) {
            if (CalendarSlot::where('vendor_id', $profile->id)
                ->whereDate('date', $validated['date'])
                ->exists()) {
                return response()->json(['message' => 'Tanggal ini baru saja dipesan atau diblokir.'], 409);
            }

            throw $exception;
        }

        return response()->json([
            'data' => $this->bookingData($booking->load([
                'client',
                'vendor',
                'package',
                'calendarSlot',
                'paymentEvidence',
            ]), $request->user()),
        ], 201);
    }

    public function accept(Request $request, Booking $booking, BookingLifecycle $lifecycle): JsonResponse
    {
        $this->authorizeVendor($request, $booking);
        $expired = false;

        $booking = DB::transaction(function () use ($request, $booking, $lifecycle, &$expired) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if ($lockedBooking->status !== 'pending_vendor') {
                abort(409, 'Permintaan ini sudah diproses.');
            }
            if ($lockedBooking->expires_at?->isPast()) {
                $expired = true;
                $lifecycle->transition(
                    $lockedBooking,
                    'expired',
                    null,
                    'Permintaan booking kedaluwarsa sebelum diterima vendor.',
                );
                $lifecycle->releaseSlot($lockedBooking);
                $lifecycle->notify(
                    $lockedBooking->client_id,
                    $lockedBooking->id,
                    'Permintaan booking kedaluwarsa',
                    'Vendor belum merespons dalam batas waktu.',
                );

                return $lockedBooking;
            }

            $accepted = $lifecycle->transition(
                $lockedBooking,
                'awaiting_dp',
                $request->user()->id,
                'Vendor menerima permintaan booking.',
                ['expires_at' => now()->addHours(24)],
            );
            $lifecycle->notify(
                $accepted->client_id,
                $accepted->id,
                'Vendor menerima booking',
                'Silakan unggah bukti DP dalam 24 jam untuk mengunci pesanan.',
            );

            return $accepted;
        });

        if ($expired) {
            return response()->json(['message' => 'Permintaan booking sudah kedaluwarsa.'], 409);
        }

        return $this->show($request, $booking);
    }

    public function reject(Request $request, Booking $booking, BookingLifecycle $lifecycle): JsonResponse
    {
        $this->authorizeVendor($request, $booking);
        $validated = $request->validate([
            'reason' => ['nullable', 'string', 'max:500'],
        ]);

        $booking = DB::transaction(function () use ($request, $booking, $lifecycle, $validated) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if ($lockedBooking->status !== 'pending_vendor') {
                abort(409, 'Hanya permintaan yang belum diproses yang dapat ditolak.');
            }

            $rejected = $lifecycle->transition(
                $lockedBooking,
                'rejected',
                $request->user()->id,
                'Vendor menolak permintaan booking.',
                ['expires_at' => null, 'revision_note' => $validated['reason'] ?? null],
            );
            $lifecycle->releaseSlot($rejected);
            $lifecycle->notify(
                $rejected->client_id,
                $rejected->id,
                'Booking tidak dapat diterima',
                $validated['reason'] ?? 'Vendor belum dapat menerima pesanan pada tanggal tersebut.',
            );

            return $rejected;
        });

        return $this->show($request, $booking);
    }

    public function cancel(Request $request, Booking $booking, BookingLifecycle $lifecycle): JsonResponse
    {
        abort_unless($booking->client_id === $request->user()->id, 403);

        $cancelled = DB::transaction(function () use ($request, $booking, $lifecycle) {
            $locked = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if (! in_array($locked->status, ['pending_vendor', 'awaiting_dp'], true)) {
                abort(409, 'Booking hanya dapat dibatalkan sebelum pembayaran DP selesai.');
            }
            if ($locked->funds_status !== 'not_received') {
                abort(409, 'Booking dengan dana yang sudah diterima tidak dapat dibatalkan dari aplikasi.');
            }

            $updated = $lifecycle->transition(
                $locked,
                'cancelled',
                $request->user()->id,
                'Booking dibatalkan oleh pelanggan.',
                ['expires_at' => null],
            );
            $lifecycle->releaseSlot($updated);
            $lifecycle->notify(
                $updated->vendor_id,
                $updated->id,
                'Booking dibatalkan pelanggan',
                'Jadwal booking tersebut telah dilepas dan tersedia kembali.',
            );

            return $updated;
        });

        return $this->show($request, $cancelled);
    }

    public function updateEventDetails(Request $request, Booking $booking, BookingLifecycle $lifecycle): JsonResponse
    {
        abort_unless($booking->client_id === $request->user()->id, 403);
        abort_unless(in_array($booking->status, ['pending_vendor', 'awaiting_dp'], true), 409, 'Detail acara sudah tidak dapat diubah pada tahap ini.');
        $validated = $request->validate([
            'event_location' => ['required', 'string', 'min:5', 'max:500'],
            'event_time' => ['required', 'date_format:H:i'],
        ]);
        $eventAt = Carbon::createFromFormat(
            'Y-m-d H:i',
            $booking->date->format('Y-m-d').' '.$validated['event_time'],
            config('app.timezone'),
        );
        if ($eventAt->isPast()) {
            return response()->json(['message' => 'Jam acara harus berada di masa depan.'], 422);
        }
        $booking->update([
            'event_location' => trim($validated['event_location']),
            'event_time' => $validated['event_time'],
        ]);
        $lifecycle->notify(
            $booking->vendor_id,
            $booking->id,
            'Detail lokasi acara diperbarui',
            'Pelanggan telah melengkapi lokasi dan jam acara.',
        );

        return $this->show($request, $booking->fresh());
    }

    public function show(Request $request, Booking $booking): JsonResponse
    {
        $this->authorizeParticipant($request, $booking);
        $booking->load([
            'client',
            'vendor',
            'package',
            'calendarSlot',
            'paymentEvidence',
            'statusHistory',
            'review',
        ]);

        return response()->json(['data' => $this->bookingData($booking, $request->user())]);
    }

    public function confirmEvent(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        $this->authorizeVendor($request, $booking);
        $booking = DB::transaction(function () use ($request, $booking, $lifecycle) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if ($lockedBooking->status !== 'booked') {
                abort(409, 'Konfirmasi Hari H tersedia setelah DP diverifikasi admin.');
            }

            $confirmed = $lifecycle->transition(
                $lockedBooking,
                'event_confirmed',
                $request->user()->id,
                'Vendor mengonfirmasi pelaksanaan Hari H.',
                ['event_confirmed_at' => now()],
            );
            $lifecycle->notify(
                $confirmed->client_id,
                $confirmed->id,
                'Hari H dikonfirmasi',
                'Vendor mengonfirmasi pelaksanaan dokumentasi.',
            );

            return $confirmed;
        });

        return $this->show($request, $booking->fresh());
    }

    public function submitPreview(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        $this->authorizeVendor($request, $booking);

        $validated = $request->validate([
            'preview_url' => ['required', 'url', 'max:2048'],
            'original_files_url' => ['required', 'url', 'max:2048'],
        ]);

        $booking = DB::transaction(function () use ($request, $booking, $lifecycle, $validated) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if (! in_array($lockedBooking->status, ['event_confirmed', 'revision_requested'], true)) {
                abort(409, 'Preview hanya dapat dikirim setelah Hari H atau permintaan revisi.');
            }

            $submitted = $lifecycle->transition(
                $lockedBooking,
                'preview_submitted',
                $request->user()->id,
                'Vendor mengirim tautan preview.',
                [...$validated, 'preview_submitted_at' => now(), 'revision_note' => null],
            );
            $lifecycle->notify(
                $submitted->client_id,
                $submitted->id,
                'Preview sudah tersedia',
                'Periksa hasil dokumentasi dan setujui atau minta revisi.',
            );

            return $submitted;
        });

        return $this->show($request, $booking->fresh());
    }

    public function approvePreview(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        $this->authorizeParticipant($request, $booking);

        if ($booking->client_id !== $request->user()->id) {
            abort(403);
        }
        if ($booking->status !== 'preview_submitted') {
            return response()->json(['message' => 'Preview belum tersedia untuk disetujui.'], 409);
        }

        $booking = DB::transaction(function () use ($request, $booking, $lifecycle) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if ($lockedBooking->status !== 'preview_submitted') {
                abort(409, 'Preview belum tersedia untuk disetujui.');
            }

            $approved = $lifecycle->transition(
                $lockedBooking,
                'awaiting_balance',
                $request->user()->id,
                'Klien menyetujui preview.',
                ['approved_at' => now()],
            );
            $lifecycle->notify(
                $approved->vendor_id,
                $approved->id,
                'Preview disetujui',
                'Klien menyetujui hasil. Pelunasan sedang menunggu.',
            );

            return $approved;
        });

        return $this->show($request, $booking->fresh());
    }

    public function requestRevision(
        Request $request,
        Booking $booking,
        BookingLifecycle $lifecycle,
    ): JsonResponse {
        $this->authorizeParticipant($request, $booking);
        abort_unless($booking->client_id === $request->user()->id, 403);
        $validated = $request->validate([
            'reason' => ['required', 'string', 'max:1000'],
        ]);

        $booking = DB::transaction(function () use ($request, $booking, $lifecycle, $validated) {
            $lockedBooking = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            if ($lockedBooking->status !== 'preview_submitted') {
                abort(409, 'Preview belum tersedia untuk direvisi.');
            }

            $revision = $lifecycle->transition(
                $lockedBooking,
                'revision_requested',
                $request->user()->id,
                'Klien meminta revisi preview.',
                ['revision_note' => $validated['reason']],
            );
            $lifecycle->notify(
                $revision->vendor_id,
                $revision->id,
                'Klien meminta revisi',
                $validated['reason'],
            );

            return $revision;
        });

        return $this->show($request, $booking->fresh());
    }

    private function authorizeParticipant(Request $request, Booking $booking): void
    {
        abort_unless(
            in_array($request->user()->id, [$booking->client_id, $booking->vendor_id], true),
            403,
        );
    }

    private function authorizeVendor(Request $request, Booking $booking): void
    {
        $this->authorizeParticipant($request, $booking);
        abort_unless($booking->vendor_id === $request->user()->id, 403);
    }

    private function bookingData(Booking $booking, User $viewer): array
    {
        $booking->loadMissing([
            'client',
            'vendor',
            'package',
            'calendarSlot',
            'paymentEvidence',
            'statusHistory',
            'review',
        ]);
        $commissionAmount = $booking->status === 'completed'
            ? (int) floor($booking->total_amount * (int) config('lensaloka.transaction_commission_percent', 5) / 100)
            : 0;

        return [
            'id' => $booking->id,
            'date' => $booking->date?->format('Y-m-d')
                ?? $booking->calendarSlot?->date?->format('Y-m-d'),
            'event_location' => $booking->event_location,
            'event_time' => $booking->event_time ? substr((string) $booking->event_time, 0, 5) : null,
            'status' => $booking->status,
            'expires_at' => $booking->expires_at?->toIso8601String(),
            'revision_note' => $booking->revision_note,
            'funds_status' => $booking->funds_status,
            'total_amount' => $booking->total_amount,
            'deposit_amount' => $booking->deposit_amount,
            'balance_amount' => $booking->total_amount - $booking->deposit_amount,
            'platform_commission_amount' => $commissionAmount,
            'platform_commission_percent' => (int) config('lensaloka.transaction_commission_percent', 5),
            'vendor_net_amount' => $booking->status === 'completed'
                ? $booking->total_amount - $commissionAmount
                : null,
            'invoice' => [
                'number' => 'INV-LENSA-'.$booking->id,
                'gross_amount' => $booking->total_amount,
                'commission_amount' => $commissionAmount,
                'vendor_net_amount' => $booking->status === 'completed'
                    ? $booking->total_amount - $commissionAmount
                    : null,
                'payment_status' => $booking->funds_status,
            ],
            'client' => ['id' => $booking->client->id, 'name' => $booking->client->name],
            'vendor' => [
                'id' => $booking->vendor->id,
                'brand_name' => $booking->vendor->brand_name,
                'whatsapp' => $booking->vendor->whatsapp,
            ],
            'package' => [
                'id' => $booking->package->id,
                'name' => $booking->package->name,
            ],
            'preview_url' => $booking->preview_url,
            'original_files_url' => $viewer->id === $booking->vendor_id || $booking->status === 'completed'
                ? $booking->original_files_url
                : null,
            'timeline' => [
                ['key' => 'deposit', 'label' => 'DP dibayar', 'completed' => $booking->funds_status !== 'not_received'],
                ['key' => 'event', 'label' => 'Konfirmasi Hari H', 'completed' => $booking->event_confirmed_at !== null],
                ['key' => 'preview', 'label' => 'Preview dikirim', 'completed' => $booking->preview_submitted_at !== null],
                ['key' => 'approval', 'label' => 'Hasil disetujui', 'completed' => $booking->approved_at !== null],
                ['key' => 'handover', 'label' => 'Pelunasan dan serah terima', 'completed' => $booking->completed_at !== null],
            ],
            'payments' => $booking->paymentEvidence->map(fn ($payment) => [
                'stage' => $payment->stage,
                'amount' => $payment->amount,
                'transfer_method' => $payment->transfer_method,
                'verification_status' => $payment->verification_status,
                'rejection_reason' => $payment->rejection_reason,
            ]),
            'history' => $booking->statusHistory->map(fn ($entry) => [
                'from_status' => $entry->from_status,
                'to_status' => $entry->to_status,
                'note' => $entry->note,
                'created_at' => $entry->created_at?->toIso8601String(),
            ]),
            'review' => $booking->review ? [
                'rating' => $booking->review->rating,
                'comment' => $booking->review->comment,
            ] : null,
        ];
    }
}
