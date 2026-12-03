<?php

namespace App\Services;

use App\Mail\NuevaAlertaMail;
use App\Models\Alerta;
use App\Models\Publicacion;
use App\Models\SolicitudCompra;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;

class SolicitudCompraService
{
    /**
     * Crear una nueva solicitud de compra y notificar al productor.
     */
    public function crear(User $comprador, Publicacion $publicacion, int $cantidad, ?string $mensaje = null): SolicitudCompra
    {
        $solicitud = SolicitudCompra::create([
            'usuario_id' => $comprador->id,
            'publicacion_id' => $publicacion->id,
            'cantidad' => $cantidad,
            'mensaje' => $mensaje,
            'estado' => SolicitudCompra::ESTADO_PENDIENTE,
        ]);

        $productor = $publicacion->usuario;
        if ($productor) {
            $this->notificarUsuario(
                $productor,
                'nueva_solicitud_compra',
                "Recibiste una solicitud de compra por '{$publicacion->titulo}'.",
                $publicacion->id
            );
        }

        return $solicitud;
    }

    /**
     * Resolver (aceptar o rechazar) una solicitud de compra con transacción y control de stock.
     * Retorna array con ['success' => bool, 'mensaje' => string, 'solicitud' => SolicitudCompra].
     *
     * @return array{success: bool, mensaje: string, solicitud: SolicitudCompra}
     */
    public function resolver(SolicitudCompra $solicitud, string $nuevoEstado): array
    {
        if ($nuevoEstado === SolicitudCompra::ESTADO_ACEPTADA) {
            $resultado = DB::transaction(function () use ($solicitud, $nuevoEstado) {
                /** @var Publicacion|null $publicacion */
                $publicacion = Publicacion::query()
                    ->where('id', $solicitud->publicacion_id)
                    ->lockForUpdate()
                    ->first();

                if (! $publicacion || $publicacion->stock < $solicitud->cantidad) {
                    return false;
                }

                $publicacion->stock -= $solicitud->cantidad;
                $publicacion->save();

                $solicitud->update(['estado' => $nuevoEstado]);

                return true;
            });

            if (! $resultado) {
                $stockActual = $solicitud->publicacion?->stock ?? 0;

                return [
                    'success' => false,
                    'mensaje' => "No hay stock suficiente: quedan {$stockActual}.",
                    'solicitud' => $solicitud,
                ];
            }
        } else {
            $solicitud->update(['estado' => $nuevoEstado]);
        }

        $accion = $solicitud->estado === SolicitudCompra::ESTADO_ACEPTADA ? 'aceptada' : 'rechazada';
        $comprador = $solicitud->usuario;
        $tituloPublicacion = $solicitud->publicacion?->titulo ?? 'la publicación';
        $tipoAlerta = $solicitud->estado === SolicitudCompra::ESTADO_ACEPTADA
            ? 'solicitud_compra_aceptada'
            : 'solicitud_compra_rechazada';

        if ($comprador) {
            $this->notificarUsuario(
                $comprador,
                $tipoAlerta,
                "Tu solicitud por '{$tituloPublicacion}' fue {$accion}.",
                $solicitud->publicacion_id
            );
        }

        return [
            'success' => true,
            'mensaje' => "Solicitud de compra {$accion} exitosamente.",
            'solicitud' => $solicitud,
        ];
    }

    /**
     * Cancelar una solicitud de compra pendiente por el comprador y notificar al productor.
     */
    public function cancelar(SolicitudCompra $solicitud): SolicitudCompra
    {
        $solicitud->update([
            'estado' => SolicitudCompra::ESTADO_CANCELADA,
        ]);

        $productor = $solicitud->publicacion?->usuario;
        $tituloPublicacion = $solicitud->publicacion?->titulo ?? 'la publicación';

        if ($productor) {
            $this->notificarUsuario(
                $productor,
                'solicitud_compra_cancelada',
                "La solicitud de compra por '{$tituloPublicacion}' fue cancelada por el comprador.",
                $solicitud->publicacion_id
            );
        }

        return $solicitud;
    }

    /**
     * Notificar al usuario mediante alerta en el sistema, correo y notificación push.
     */
    public function notificarUsuario(User $usuario, string $tipo, string $mensaje, ?int $publicacionId = null): void
    {
        $alerta = Alerta::create([
            'usuario_id' => $usuario->id,
            'publicacion_id' => $publicacionId,
            'tipo' => $tipo,
            'mensaje' => $mensaje,
            'leida' => false,
        ]);

        if ($usuario->notificar_por_mail ?? true) {
            Mail::to($usuario)->queue(new NuevaAlertaMail($alerta));
        }

        app(PushNotificationService::class)->sendPush($usuario, $alerta);
    }
}
