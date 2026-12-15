<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\CalendarSlot;
use App\Models\User;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class CalendarController extends Controller
{
    public function index(Request $request, int $vendor): JsonResponse
    {
        $profile = User::where('role', 'vendor')->findOrFail($vendor);
        $validated = $request->validate([
            'month' => ['required', 'date_format:Y-m'],
        ]);
        $start = Carbon::createFromFormat('Y-m', $validated['month'])->startOfMonth();
        $end = $start->copy()->endOfMonth();

        $slots = CalendarSlot::where('vendor_id', $profile->id)
            ->whereIn('status', ['blocked', 'booked'])
            ->whereBetween('date', [$start->toDateString(), $end->toDateString()])
            ->orderBy('date')
            ->get(['date', 'status']);

        return response()->json(['data' => $slots]);
    }

    public function block(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'date' => ['required', 'date_format:Y-m-d', 'after_or_equal:today'],
        ]);
        $date = $validated['date'];
        $vendorId = $request->user()->id;

        try {
            $slot = DB::transaction(function () use ($vendorId, $date) {
                $existing = CalendarSlot::where('vendor_id', $vendorId)
                    ->whereDate('date', $date)
                    ->first();

                if ($existing?->status === 'booked') {
                    abort(409, 'Tanggal ini sudah dipesan dan tidak dapat diblokir.');
                }

                if ($existing) {
                    $existing->update(['status' => 'blocked']);

                    return $existing->fresh();
                }

                return CalendarSlot::create([
                    'vendor_id' => $vendorId,
                    'date' => $date,
                    'status' => 'blocked',
                ]);
            });
        } catch (QueryException $exception) {
            $existing = CalendarSlot::where('vendor_id', $vendorId)
                ->whereDate('date', $date)
                ->first();
            if ($existing?->status === 'booked') {
                return response()->json(['message' => 'Tanggal ini baru saja dipesan.'], 409);
            }
            if ($existing?->status !== 'blocked') {
                throw $exception;
            }
            $slot = $existing;
        }

        return response()->json(
            ['data' => $slot->only(['date', 'status'])],
            $slot->wasRecentlyCreated ? 201 : 200,
        );
    }

    public function unblock(Request $request, string $date): JsonResponse
    {
        $validated = validator(['date' => $date], [
            'date' => ['required', 'date_format:Y-m-d'],
        ])->validate();

        $deleted = CalendarSlot::where('vendor_id', $request->user()->id)
            ->whereDate('date', $validated['date'])
            ->where('status', 'blocked')
            ->delete();

        if ($deleted === 0) {
            return response()->json(['message' => 'Tanggal blokir tidak ditemukan atau sudah dipesan.'], 404);
        }

        return response()->json(['message' => 'Blokir tanggal berhasil dibuka.']);
    }
}
