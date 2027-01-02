import { ModalBloquear } from '@/Components/Admin/ModalesModeracion';
import { BotonGuardar, BotonSecundario } from '@/Components/Formulario';
import Modal from '@/Components/Modal';
import { Publicacion } from '@/types';
import { Link, router } from '@inertiajs/react';
import { Ban, LockOpen, Pencil, RotateCcw, ShieldCheck } from 'lucide-react';
import { useState } from 'react';

// Acciones del dueño (o admin): editar y cambiar estado (KAN-47). Los botones
// dependen del estado actual:
//   activa  -> Pausar, Marcar vendida
//   pausada -> Reactivar (si tiene stock), Marcar vendida
//   vendida -> Reactivar
export function AccionesDueno({ publicacion }: { publicacion: Publicacion }) {
    const [procesando, setProcesando] = useState(false);
    const [confirmandoVendida, setConfirmandoVendida] = useState(false);

    const pausadaSinStock =
        publicacion.estado === 'pausada' && publicacion.stock <= 0;

    const cambiarEstado = (estado: NonNullable<Publicacion['estado']>) => {
        router.patch(
            route('publicaciones.estado', publicacion.id),
            { estado },
            {
                preserveScroll: true,
                onStart: () => setProcesando(true),
                onFinish: () => {
                    setProcesando(false);
                    setConfirmandoVendida(false);
                },
            },
        );
    };

    return (
        <div className="grid gap-2">
            <Link
                href={route('publicaciones.edit', publicacion.id)}
                className="inline-flex items-center justify-center gap-2 rounded-lg bg-marca-azul-profundo px-5 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-marca-azul focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600 focus-visible:ring-offset-2 active:scale-[0.98]"
            >
                <Pencil className="h-4 w-4" aria-hidden="true" />
                Editar
            </Link>

            {!pausadaSinStock && publicacion.estado !== 'activa' && (
                <BotonSecundario
                    onClick={() => cambiarEstado('activa')}
                    disabled={procesando}
                >
                    Reactivar
                </BotonSecundario>
            )}
            {publicacion.estado === 'activa' && (
                <BotonSecundario
                    onClick={() => cambiarEstado('pausada')}
                    disabled={procesando}
                >
                    Pausar
                </BotonSecundario>
            )}
            {publicacion.estado !== 'vendida' && (
                <BotonSecundario
                    onClick={() => setConfirmandoVendida(true)}
                    disabled={procesando}
                >
                    Marcar como vendida
                </BotonSecundario>
            )}

            <Modal
                show={confirmandoVendida}
                maxWidth="lg"
                onClose={() => setConfirmandoVendida(false)}
            >
                <div className="p-6">
                    <h2 className="font-display text-lg font-bold text-marca-tinta">
                        ¿Marcar “{publicacion.titulo}” como vendida?
                    </h2>
                    <p className="mt-1 text-sm text-slate-600">
                        Va a dejar de aparecer en el listado de publicaciones
                        activas. Si te equivocaste, la podés reactivar después.
                    </p>
                    <div className="mt-6 flex flex-wrap justify-end gap-3">
                        <BotonSecundario
                            onClick={() => setConfirmandoVendida(false)}
                        >
                            Cancelar
                        </BotonSecundario>
                        <BotonGuardar
                            type="button"
                            onClick={() => cambiarEstado('vendida')}
                            disabled={procesando}
                        >
                            Sí, marcar como vendida
                        </BotonGuardar>
                    </div>
                </div>
            </Modal>
        </div>
    );
}

const CLASES_MODERAR =
    'inline-flex items-center gap-1.5 rounded-lg bg-white px-3 py-1.5 text-xs font-semibold ring-1 transition focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul disabled:opacity-50';
const VERDE = 'text-green-700 ring-green-300 hover:bg-green-50';
const ROJO = 'text-red-700 ring-red-300 hover:bg-red-50';

// Moderación (KAN-222), solo para admins. Eliminar queda solo en el panel.
export function Moderacion({ publicacion }: { publicacion: Publicacion }) {
    const [bloqueando, setBloqueando] = useState(false);
    const [procesando, setProcesando] = useState(false);
    const eliminada = Boolean(publicacion.deleted_at);

    const mandar = (ruta: string) =>
        router.patch(
            route(ruta, publicacion.id),
            {},
            {
                preserveScroll: true,
                onStart: () => setProcesando(true),
                onFinish: () => setProcesando(false),
            },
        );

    return (
        <div className="flex flex-wrap items-center gap-3 rounded-xl bg-slate-50 p-3">
            <span className="flex w-full items-center gap-1.5 text-xs font-semibold uppercase tracking-wider text-slate-500">
                <ShieldCheck className="h-4 w-4" aria-hidden="true" />
                Moderación
            </span>
            {eliminada ? (
                <button
                    type="button"
                    onClick={() => mandar('admin.publicaciones.restaurar')}
                    disabled={procesando}
                    className={`${CLASES_MODERAR} ${VERDE}`}
                >
                    <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
                    Restaurar
                </button>
            ) : publicacion.estado === 'bloqueada' ? (
                <button
                    type="button"
                    onClick={() => mandar('admin.publicaciones.desbloquear')}
                    disabled={procesando}
                    className={`${CLASES_MODERAR} ${VERDE}`}
                >
                    <LockOpen className="h-3.5 w-3.5" aria-hidden="true" />
                    Desbloquear
                </button>
            ) : (
                <button
                    type="button"
                    onClick={() => setBloqueando(true)}
                    className={`${CLASES_MODERAR} ${ROJO}`}
                >
                    <Ban className="h-3.5 w-3.5" aria-hidden="true" />
                    Bloquear
                </button>
            )}
            <Link
                href={route('admin.publicaciones.index', {
                    q: publicacion.titulo,
                    ...(eliminada && { estado: 'eliminada' }),
                })}
                className="ms-auto text-xs font-medium text-marca-azul-profundo hover:underline"
            >
                Moderar en el panel →
            </Link>

            <ModalBloquear
                publicacion={bloqueando ? publicacion : null}
                onCerrar={() => setBloqueando(false)}
            />
        </div>
    );
}
