<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Guarda cuándo se pidió y se resolvió la validación de socio, y por qué se
     * rechazó. El número rechazado va aparte: numero_socio queda en null, que es lo
     * que la web y la app ya entienden como "sin solicitar".
     */
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->timestamp('socio_solicitado_at')->nullable()->after('socio_validado');
            $table->timestamp('socio_validado_at')->nullable()->after('socio_solicitado_at');
            $table->timestamp('socio_rechazado_at')->nullable()->after('socio_validado_at');
            $table->string('socio_numero_rechazado', 50)->nullable()->after('socio_rechazado_at');
            $table->string('socio_motivo_rechazo', 300)->nullable()->after('socio_numero_rechazado');
        });

        // Las pendientes conservan la fecha que ya mostraba el panel.
        DB::table('users')
            ->whereNotNull('numero_socio')
            ->where('socio_validado', false)
            ->update(['socio_solicitado_at' => DB::raw('updated_at')]);

        // Las validadas toman la fecha del registro de actividad. Las anteriores a ese
        // registro quedan sin fecha: no se sabe cuándo fue.
        DB::table('auditorias')
            ->where('accion', 'validar_socio')
            ->where('auditable_type', 'App\Models\User')
            ->groupBy('auditable_id')
            ->selectRaw('auditable_id, MAX(created_at) as fecha')
            ->get()
            ->each(fn ($registro) => DB::table('users')
                ->where('id', $registro->auditable_id)
                ->where('socio_validado', true)
                ->update(['socio_validado_at' => $registro->fecha]));
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn([
                'socio_solicitado_at',
                'socio_validado_at',
                'socio_rechazado_at',
                'socio_numero_rechazado',
                'socio_motivo_rechazo',
            ]);
        });
    }
};
