<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Si un administrador elimina su cuenta, lo que hizo queda registrado sin su
     * nombre. Antes se borraba en cascada y se perdía el rastro.
     */
    public function up(): void
    {
        Schema::table('auditorias', function (Blueprint $table) {
            $table->dropForeign(['admin_id']);
        });

        Schema::table('auditorias', function (Blueprint $table) {
            $table->unsignedBigInteger('admin_id')->nullable()->change();
            $table->foreign('admin_id')->references('id')->on('users')->nullOnDelete();
        });
    }

    public function down(): void
    {
        // La columna vuelve a ser obligatoria: los registros sin administrador no entran.
        DB::table('auditorias')->whereNull('admin_id')->delete();

        Schema::table('auditorias', function (Blueprint $table) {
            $table->dropForeign(['admin_id']);
        });

        Schema::table('auditorias', function (Blueprint $table) {
            $table->unsignedBigInteger('admin_id')->nullable(false)->change();
            $table->foreign('admin_id')->references('id')->on('users')->cascadeOnDelete();
        });
    }
};
