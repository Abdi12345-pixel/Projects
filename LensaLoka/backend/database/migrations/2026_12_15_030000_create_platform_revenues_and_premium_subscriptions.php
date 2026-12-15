<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('premium_plan')->nullable();
            $table->timestamp('premium_until')->nullable();
        });

        Schema::create('platform_revenues', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->nullable()->unique()->constrained()->nullOnDelete();
            $table->foreignId('user_id')->nullable()->constrained()->nullOnDelete();
            $table->string('type');
            $table->unsignedBigInteger('amount');
            $table->string('reference')->nullable()->unique();
            $table->string('status')->default('earned');
            $table->timestamp('occurred_at');
            $table->timestamps();
            $table->index(['type', 'status', 'occurred_at']);
        });

        Schema::create('premium_subscriptions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('order_id')->unique();
            $table->unsignedBigInteger('amount');
            $table->string('status')->default('pending');
            $table->timestamp('paid_at')->nullable();
            $table->timestamp('starts_at')->nullable();
            $table->timestamp('ends_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('premium_subscriptions');
        Schema::dropIfExists('platform_revenues');
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn(['premium_plan', 'premium_until']);
        });
    }
};
