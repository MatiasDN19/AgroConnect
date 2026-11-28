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
