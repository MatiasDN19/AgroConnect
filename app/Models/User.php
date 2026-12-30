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

#[Fillable(['name', 'email', 'password', 'rol', 'rol_pendiente', 'telefono', 'localidad', 'lat', 'lng', 'numero_socio', 'socio_validado', 'inhabilitado', 'fcm_token', 'notificar_por_mail'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable implements MustVerifyEmail
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    public const ROL_PRODUCTOR = 'productor';

    public const ROL_COMPRADOR = 'comprador';

    public const ROL_ADMIN = 'admin';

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
        ]);

        $this->save();

        return $this;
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
