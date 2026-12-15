<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('vendor_packages', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('name');
            $table->text('description')->nullable();
            $table->unsignedBigInteger('price');
            $table->unsignedTinyInteger('duration_hours');
            $table->unsignedSmallInteger('photo_count')->default(0);
            $table->unsignedSmallInteger('video_count')->default(0);
            $table->timestamps();
        });

        Schema::create('portfolio_items', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('image_path');
            $table->string('caption')->nullable();
            $table->string('category');
            $table->timestamps();
        });

        Schema::create('calendar_slots', function (Blueprint $table) {
            $table->id();
            $table->foreignId('vendor_id')->constrained('users')->cascadeOnDelete();
            $table->date('date');
            $table->string('status');
            $table->timestamps();
            $table->unique(['vendor_id', 'date']);
        });

        Schema::create('bookings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('client_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('vendor_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('vendor_package_id')->constrained()->restrictOnDelete();
            $table->foreignId('calendar_slot_id')->unique()->constrained()->restrictOnDelete();
            $table->unsignedBigInteger('total_amount');
            $table->unsignedBigInteger('deposit_amount');
            $table->string('status')->default('awaiting_dp');
            $table->string('funds_status')->default('not_received');
            $table->timestamp('event_confirmed_at')->nullable();
            $table->string('preview_url')->nullable();
            $table->string('original_files_url')->nullable();
            $table->timestamp('preview_submitted_at')->nullable();
            $table->timestamp('approved_at')->nullable();
            $table->timestamp('completed_at')->nullable();
            $table->timestamps();
            $table->unique(['vendor_id', 'calendar_slot_id']);
        });

        Schema::create('payment_evidence', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->string('stage');
            $table->unsignedBigInteger('amount');
            $table->string('transfer_method');
            $table->string('proof_path');
            $table->string('verification_status');
            $table->timestamp('verified_at')->nullable();
            $table->timestamps();
            $table->unique(['booking_id', 'stage']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payment_evidence');
        Schema::dropIfExists('bookings');
        Schema::dropIfExists('calendar_slots');
        Schema::dropIfExists('portfolio_items');
        Schema::dropIfExists('vendor_packages');
    }
};
