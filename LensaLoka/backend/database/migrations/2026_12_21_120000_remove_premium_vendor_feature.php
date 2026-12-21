<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::dropIfExists('premium_subscriptions');

        $columns = [];
        if (Schema::hasColumn('users', 'premium_plan')) $columns[] = 'premium_plan';
        if (Schema::hasColumn('users', 'premium_until')) $columns[] = 'premium_until';
        if ($columns) {
            Schema::table('users', fn (Blueprint $table) => $table->dropColumn($columns));
        }
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('premium_plan')->nullable();
            $table->timestamp('premium_until')->nullable();
        });
    }
};
