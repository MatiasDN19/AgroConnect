<?php

namespace App\Models;

use App\Notifications\RestablecerPasswordNotification;
use App\Notifications\VerificarEmailNotification;
use Database\Factories\UserFactory;
use Illuminate\Contracts\Auth\MustVerifyEmail;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable(['name', 'email', 'password', 'rol', 'rol_pendiente', 'telefono', 'localidad', 'lat', 'lng', 'numero_socio', 'socio_validado', 'socio_solicitado_at', 'socio_validado_at', 'socio_rechazado_at', 'socio_numero_rechazado', 'socio_motivo_rechazo', 'inhabilitado', 'fcm_token', 'notificar_por_mail'])]
// Los datos de la revisión de socio van ocultos: solo los ven el dueño y los
// administradores, y cada pantalla los manda aparte.
#[Hidden(['password', 'remember_token', 'socio_solicitado_at', 'socio_validado_at', 'socio_rechazado_at', 'socio_numero_rechazado', 'socio_motivo_rechazo'])]
class User extends Authenticatable implements MustVerifyEmail
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    public const ROL_PRODUCTOR = 'productor';

    public const ROL_COMPRADOR = 'comprador';

    public const ROL_ADMIN = 'admin';

    private const SIN_RECHAZO = [
        'socio_rechazado_at' => null,
        'socio_numero_rechazado' => null,
        'socio_motivo_rechazo' => null,
    ];

    /**
     * The model's default values for attributes.
     *
     * @var array<string, mixed>
     */
    protected $attributes = [
        'notificar_por_mail' => true,
    ];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'lat' => 'decimal:7',
            'lng' => 'decimal:7',
            'rol_pendiente' => 'boolean',
            'socio_validado' => 'boolean',
            'socio_solicitado_at' => 'datetime',
            'socio_validado_at' => 'datetime',
            'socio_rechazado_at' => 'datetime',
            'inhabilitado' => 'boolean',
            'notificar_por_mail' => 'boolean',
        ];
    }

    public function esAdmin(): bool
    {
        return $this->rol === self::ROL_ADMIN;
    }

    public function esProductor(): bool
    {
        return $this->rol === self::ROL_PRODUCTOR;
    }

    public function esComprador(): bool
    {
        return $this->rol === self::ROL_COMPRADOR;
    }

    public function esSocioValidado(): bool
    {
        return (bool) $this->socio_validado;
    }

    public function estaInhabilitado(): bool
    {
        return (bool) $this->inhabilitado;
    }

    /**
     * Calcula la distancia en kilómetros (redondeada a 1 decimal) entre este usuario y otro,
     * usando la fórmula de Haversine. Devuelve null si alguno no tiene coordenadas.
     */
    public function distanciaKmHasta(?self $otro): ?float
    {
        if (! $otro || $this->lat === null || $this->lng === null || $otro->lat === null || $otro->lng === null) {
            return null;
        }

        $lat1 = deg2rad((float) $this->lat);
        $lng1 = deg2rad((float) $this->lng);
        $lat2 = deg2rad((float) $otro->lat);
        $lng2 = deg2rad((float) $otro->lng);

        $clampedCos = min(1.0, max(-1.0, sin($lat1) * sin($lat2) + cos($lat1) * cos($lat2) * cos($lng2 - $lng1)));

        return round(6371 * acos($clampedCos), 1);
    }

    /**
     * Actualiza los datos del perfil y reinicia la verificación si cambió el correo.
     *
     * @param  array<string, mixed>  $datos
     */
    public function actualizarPerfil(array $datos): self
    {
        $this->fill($datos);

        if ($this->isDirty('email')) {
            $this->email_verified_at = null;
        }

        $this->save();

        return $this;
    }

    /**
     * Guarda el número de socio y reinicia la validación hasta que el administrador la apruebe.
     */
    public function solicitarValidacionSocio(string $numeroSocio): self
    {
        $this->fill([
            'numero_socio' => $numeroSocio,
            'socio_validado' => false,
            'socio_solicitado_at' => now(),
            'socio_validado_at' => null,
            ...self::SIN_RECHAZO,
        ]);

        $this->save();

        return $this;
    }

    /**
     * Valida al socio. Si la solicitud estaba rechazada, recupera el número.
     * Devuelve false si no hay nada para validar.
     */
    public function validarSocio(): bool
    {
        $numero = $this->numero_socio ?? $this->socio_numero_rechazado;

        if ($numero === null || $this->esSocioValidado()) {
            return false;
        }

        return $this->update([
            'numero_socio' => $numero,
            'socio_validado' => true,
            'socio_validado_at' => now(),
            ...self::SIN_RECHAZO,
        ]);
    }

    /**
     * Rechaza la solicitud o quita la validación. El número pasa a
     * socio_numero_rechazado. Devuelve false si no hay nada para rechazar.
     */
    public function rechazarSocio(string $motivo): bool
    {
        if ($this->numero_socio === null) {
            return false;
        }

        return $this->update([
            'numero_socio' => null,
            'socio_validado' => false,
            'socio_validado_at' => null,
            'socio_rechazado_at' => now(),
            'socio_numero_rechazado' => $this->numero_socio,
            'socio_motivo_rechazo' => $motivo,
        ]);
    }

    /**
     * Enviar la notificación de verificación de correo electrónico.
     */
    public function sendEmailVerificationNotification(): void
    {
        $this->notify(new VerificarEmailNotification);
    }

    /**
     * Enviar el mail para elegir una contraseña nueva.
     *
     * @param  string  $token
     */
    public function sendPasswordResetNotification($token): void
    {
        $this->notify(new RestablecerPasswordNotification($token));
    }

    /** @return HasMany<Publicacion, $this> */
    public function publicaciones(): HasMany
    {
        return $this->hasMany(Publicacion::class, 'usuario_id');
    }

    /** @return HasMany<Resena, $this> */
    public function resenas(): HasMany
    {
        return $this->hasMany(Resena::class, 'usuario_id');
    }

    /** @return HasMany<Denuncia, $this> */
    public function denuncias(): HasMany
    {
        return $this->hasMany(Denuncia::class, 'usuario_id');
    }

    /** @return HasMany<Alerta, $this> */
    public function alertas(): HasMany
    {
        return $this->hasMany(Alerta::class, 'usuario_id');
    }

    /** @return HasMany<CodigoVerificacion, $this> */
    public function codigosVerificacion(): HasMany
    {
        return $this->hasMany(CodigoVerificacion::class, 'usuario_id');
    }

    /** @return HasMany<Favorito, $this> */
    public function favoritos(): HasMany
    {
        return $this->hasMany(Favorito::class, 'usuario_id');
    }

    /** @return HasMany<SolicitudCompra, $this> */
    public function solicitudesCompra(): HasMany
    {
        return $this->hasMany(SolicitudCompra::class, 'usuario_id');
    }

    /** @return HasMany<CuentaSocial, $this> */
    public function cuentasSociales(): HasMany
    {
        return $this->hasMany(CuentaSocial::class, 'usuario_id');
    }
}
