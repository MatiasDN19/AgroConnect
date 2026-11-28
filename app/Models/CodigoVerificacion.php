<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['usuario_id', 'codigo', 'expira_at', 'intentos'])]
class CodigoVerificacion extends Model
{
    use HasFactory;

    protected $table = 'codigos_verificacion';

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'expira_at' => 'datetime',
            'intentos' => 'integer',
        ];
    }

    public function usuario(): BelongsTo
    {
        return $this->belongsTo(User::class, 'usuario_id');
    }

    public function estaVencido(): bool
    {
        return $this->expira_at->isPast();
    }

    public function superoIntentos(): bool
    {
        return $this->intentos >= 5;
    }
}
