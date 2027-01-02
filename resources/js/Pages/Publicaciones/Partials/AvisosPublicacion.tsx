import { Publicacion } from '@/types';
import { LucideIcon, PauseCircle, ShieldAlert, Trash2 } from 'lucide-react';
import { ReactNode } from 'react';

const formatoFecha = new Intl.DateTimeFormat('es-AR', {
    day: 'numeric',
    month: 'long',
    year: 'numeric',
});

const TEXTO_ESTADO: Record<string, string> = {
    pausada: 'Esta publicación está pausada por el productor.',
    vendida: 'Esta publicación ya fue vendida.',
};

// Carteles de arriba del detalle: eliminada, bloqueada, pausada o vendida.
export default function AvisosPublicacion({
    publicacion,
    puedeEditar,
    esAdmin,
}: {
    publicacion: Publicacion;
    puedeEditar: boolean;
    esAdmin: boolean;
}) {
    // Sin stock el backend la pausa sola y, al reponerlo, la reactiva (KAN-180/195).
    const textoEstado =
        publicacion.estado === 'pausada' && publicacion.stock <= 0
            ? 'Esta publicación se pausó automáticamente por falta de stock.' +
              (puedeEditar ? ' Al reponerlo vuelve a estar activa.' : '')
            : TEXTO_ESTADO[publicacion.estado ?? ''];

    return (
        <>
            {publicacion.deleted_at && (
                <Cartel Icono={Trash2} rojo>
                    <p className="font-semibold">
                        Esta publicación se eliminó el{' '}
                        {formatoFecha.format(new Date(publicacion.deleted_at))}.
                    </p>
                    <p className="text-red-800/80">
                        Solo la ven los administradores. Si la restaurás, el
                        productor decide cuándo reactivarla.
                    </p>
                </Cartel>
            )}

            {publicacion.estado === 'bloqueada' && (
                <Cartel Icono={ShieldAlert} rojo>
                    <p className="font-semibold">
                        Un administrador bloqueó esta publicación
                        {publicacion.bloqueada_at &&
                            ` el ${formatoFecha.format(new Date(publicacion.bloqueada_at))}`}
                        .
                    </p>
                    {publicacion.motivo_bloqueo && (
                        <p>
                            <span className="font-medium">Motivo:</span>{' '}
                            {publicacion.motivo_bloqueo}
                        </p>
                    )}
                    <p className="text-red-800/80">
                        {esAdmin
                            ? 'No aparece en el marketplace. Si se resolvió, podés desbloquearla: queda pausada y el productor decide cuándo reactivarla.'
                            : 'No aparece en el marketplace. Si creés que es un error, comunicate con el Consorcio.'}
                    </p>
                </Cartel>
            )}

            {textoEstado && (
                <Cartel Icono={PauseCircle}>
                    <p>{textoEstado}</p>
                </Cartel>
            )}
        </>
    );
}

function Cartel({
    Icono,
    rojo = false,
    children,
}: {
    Icono: LucideIcon;
    rojo?: boolean;
    children: ReactNode;
}) {
    return (
        <div
            role="status"
            className={`flex gap-3 p-4 text-sm ring-1 sm:rounded-xl ${
                rojo
                    ? 'bg-red-50 text-red-900 ring-red-200'
                    : 'bg-amber-50 text-amber-900 ring-amber-200'
            }`}
        >
            <Icono
                className={`mt-0.5 h-5 w-5 shrink-0 ${rojo ? 'text-red-600' : 'text-amber-600'}`}
                aria-hidden="true"
            />
            <div className="space-y-1">{children}</div>
        </div>
    );
}
