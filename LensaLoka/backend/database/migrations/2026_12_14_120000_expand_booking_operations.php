<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        $calendarSlotForeignKey = collect(Schema::getForeignKeys('bookings'))
            ->first(fn (array $foreignKey): bool => $foreignKey['columns'] === ['calendar_slot_id']);

        if ($calendarSlotForeignKey !== null) {
            Schema::table('bookings', function (Blueprint $table): void {
                $table->dropForeign(['calendar_slot_id']);
            });
        }

        Schema::table('bookings', function (Blueprint $table) {
            $table->date('date')->nullable();
            $table->timestamp('expires_at')->nullable();
            $table->text('revision_note')->nullable();
            $table->unsignedBigInteger('calendar_slot_id')->nullable()->change();
            $table->foreign('calendar_slot_id')->references('id')->on('calendar_slots')->nullOnDelete();
        });

        DB::table('bookings')
            ->select(['id', 'calendar_slot_id'])
            ->orderBy('id')
            ->each(function (object $booking): void {
                $date = DB::table('calendar_slots')
                    ->where('id', $booking->calendar_slot_id)
                    ->value('date');
                DB::table('bookings')->where('id', $booking->id)->update(['date' => $date]);
            });

        Schema::table('payment_evidence', function (Blueprint $table) {
            $table->text('rejection_reason')->nullable();
        });

        Schema::create('booking_status_histories', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('from_status')->nullable();
            $table->string('to_status');
            $table->string('note');
            $table->timestamps();
            $table->index(['booking_id', 'created_at']);
        });

        Schema::create('user_notifications', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('booking_id')->nullable()->constrained()->cascadeOnDelete();
            $table->string('title');
            $table->text('body');
            $table->timestamp('read_at')->nullable();
            $table->timestamps();
            $table->index(['user_id', 'read_at', 'created_at']);
        });

        Schema::create('vendor_reviews', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->unique()->constrained()->cascadeOnDelete();
            $table->foreignId('client_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('vendor_id')->constrained('users')->cascadeOnDelete();
            $table->unsignedTinyInteger('rating');
            $table->text('comment')->nullable();
            $table->timestamps();
            $table->index(['vendor_id', 'created_at']);
        });
    }

    public function down(): void
    {
        if (DB::table('bookings')->whereNull('calendar_slot_id')->exists()) {
            throw new RuntimeException('Cannot roll back booking expansion after a booking has released its calendar slot.');
        }

        Schema::dropIfExists('vendor_reviews');
        Schema::dropIfExists('user_notifications');
        Schema::dropIfExists('booking_status_histories');

        Schema::table('payment_evidence', function (Blueprint $table) {
            $table->dropColumn('rejection_reason');
        });

        Schema::table('bookings', function (Blueprint $table) {
            $table->dropForeign(['calendar_slot_id']);
            $table->unsignedBigInteger('calendar_slot_id')->nullable(false)->change();
            $table->foreign('calendar_slot_id')->references('id')->on('calendar_slots')->restrictOnDelete();
            $table->dropColumn(['date', 'expires_at', 'revision_note']);
        });
    }
};
