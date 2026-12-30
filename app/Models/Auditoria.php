<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\MorphTo;
use Illuminate\Http\Request;

class Auditoria extends Model
{
    use HasFactory;

    protected $table = 'auditorias';

    public $timestamps = false;

    /**
     * Filtros de Actividad que juntan varias acciones, para no tener uno por cada una.
     */
    public const GRUPOS = [
        'categorias' => ['crear_categoria', 'editar_categoria', 'eliminar_categoria'],
        'referencias' => ['crear_referencia', 'editar_referencia', 'eliminar_referencia', 'copiar_referencias'],
    ];

    protected $fillable = [
        'admin_id',
        'accion',
        'auditable_type',
        'auditable_id',
        'detalle',
        'ip',
        'created_at',
    ];

    protected function casts(): array
    {
        return [
            'detalle' => 'array',
            'created_at' => 'datetime',
        ];
    }

    /**
     * Administrador que realizó la acción.
     *
     * @return BelongsTo<User, $this>
     */
    public function admin(): BelongsTo
    {
        return $this->belongsTo(User::class, 'admin_id');
    }

    /**
     * Modelo afectado por la acción auditable.
     *
     * @return MorphTo<Model, $this>
     */
    public function auditable(): MorphTo
    {
        return $this->morphTo();
    }

    /**
     * Registra una edición con el antes y el después. Se llama después de guardar el modelo.
     * Si no cambió nada (se guardó el formulario igual), no registra.
     *
     * @param  array<int, array{campo: string, antes: mixed, despues: mixed}>  $otrosCambios  Los que no son columnas (ej. fotos).
     */
    public static function registrarCambios(
        User $admin,
        string $accion,
        Model $modelo,
        string $titulo,
        array $otrosCambios = [],
    ): ?self {
        $anteriores = $modelo->getPrevious();
        $cambios = [];

        foreach ($modelo->getChanges() as $campo => $despues) {
            if ($campo === $modelo->getUpdatedAtColumn()) {
                continue;
            }

            $antes = $anteriores[$campo] ?? null;

            // El id no dice nada: se guarda el nombre que tenía la categoría en ese momento.
            if ($campo === 'categoria_id') {
                [$campo, $antes, $despues] = [
                    'categoria',
                    Categoria::find($antes)?->nombre,
                    Categoria::find($despues)?->nombre,
                ];
            }

            $cambios[] = ['campo' => $campo, 'antes' => $antes, 'despues' => $despues];
        }

        $cambios = [...$cambios, ...$otrosCambios];

        if ($cambios === []) {
            return null;
        }

        return static::registrar($admin, $accion, $modelo, ['titulo' => $titulo, 'cambios' => $cambios]);
    }

    /**
     * Helper para registrar una acción de auditoría de forma consistente.
     *
     * @param  array<string, mixed>|null  $detalle
     * @return static
     */
    public static function registrar(
        User $admin,
        string $accion,
        ?Model $auditable = null,
        ?array $detalle = null,
        string|Request|null $ipORequest = null
    ): self {
        $ip = null;
        if ($ipORequest instanceof Request) {
            $ip = $ipORequest->ip();
        } elseif (is_string($ipORequest)) {
            $ip = $ipORequest;
        } elseif (request() instanceof Request) {
            $ip = request()->ip();
        }

        return static::create([
            'admin_id' => $admin->id,
            'accion' => $accion,
            'auditable_type' => $auditable ? $auditable->getMorphClass() : null,
            'auditable_id' => $auditable ? $auditable->getKey() : null,
            'detalle' => $detalle,
            'ip' => $ip,
            'created_at' => now(),
        ]);
    }
}
