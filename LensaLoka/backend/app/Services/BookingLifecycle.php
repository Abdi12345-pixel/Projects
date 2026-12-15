<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\BookingStatusHistory;
use App\Models\CalendarSlot;
use App\Models\UserNotification;

class BookingLifecycle
{
    public function transition(
        Booking $booking,
        string $toStatus,
        ?int $actorId,
        string $note,
        array $attributes = [],
    ): Booking {
        $fromStatus = $booking->status;

        $booking->update([...$attributes, 'status' => $toStatus]);

        if ($fromStatus !== $toStatus) {
            BookingStatusHistory::create([
                'booking_id' => $booking->id,
                'actor_id' => $actorId,
                'from_status' => $fromStatus,
                'to_status' => $toStatus,
                'note' => $note,
            ]);
        }

        return $booking->fresh();
    }

    public function recordInitial(Booking $booking, int $actorId): void
    {
        BookingStatusHistory::create([
            'booking_id' => $booking->id,
            'actor_id' => $actorId,
            'from_status' => null,
            'to_status' => $booking->status,
            'note' => 'Permintaan booking dibuat.',
        ]);
    }

    public function releaseSlot(Booking $booking): void
    {
        $slotId = $booking->calendar_slot_id;
        if ($slotId === null) {
            return;
        }

        $booking->update(['calendar_slot_id' => null]);
        CalendarSlot::whereKey($slotId)->delete();
    }

    public function notify(
        int $userId,
        ?int $bookingId,
        string $title,
        string $body,
    ): void {
        UserNotification::create([
            'user_id' => $userId,
            'booking_id' => $bookingId,
            'title' => $title,
            'body' => $body,
        ]);
    }
}
