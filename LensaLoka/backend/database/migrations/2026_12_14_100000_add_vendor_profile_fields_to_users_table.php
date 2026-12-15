<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('role')->default('client')->index();
            $table->string('brand_name')->nullable();
            $table->string('city')->nullable();
            $table->string('specialization')->nullable();
            $table->string('whatsapp')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropIndex(['role']);
            $table->dropColumn(['role', 'brand_name', 'city', 'specialization', 'whatsapp']);
        });
    }
};
