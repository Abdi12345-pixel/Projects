<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('payment_evidence', function (Blueprint $table) {
            $table->string('gateway_order_id')->nullable()->unique();
            $table->string('gateway_transaction_id')->nullable();
            $table->string('gateway_status')->nullable();
            $table->string('gateway_payment_type')->nullable();
            $table->text('snap_token')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->index(['gateway_status', 'stage']);
        });
    }

    public function down(): void
    {
        Schema::table('payment_evidence', function (Blueprint $table) {
            $table->dropIndex(['gateway_status', 'stage']);
            $table->dropUnique(['gateway_order_id']);
            $table->dropColumn([
                'gateway_order_id', 'gateway_transaction_id', 'gateway_status',
                'gateway_payment_type', 'snap_token', 'paid_at',
            ]);
        });
    }
};
