import Estrellas from '@/Components/Estrellas';
import Modal from '@/Components/Modal';
import Paginacion from '@/Components/Paginacion';
import PlaceholderCategoria from '@/Components/PlaceholderCategoria';
import PrimaryButton from '@/Components/PrimaryButton';
import SecondaryButton from '@/Components/SecondaryButton';
import AuthenticatedLayout from '@/Layouts/AuthenticatedLayout';
import {
    Categoria,
    EstadoPublicacion,
    PageProps,
    Paginado,
    Publicacion,
} from '@/types';
import { formatearPrecio } from '@/utils/formato';
import { Head, Link, router } from '@inertiajs/react';
import { ArrowRight, Inbox, Package, Plus } from 'lucide-react';
import { useState } from 'react';

// "Mis publicaciones" del productor (KAN-259). Lo que manda
// PublicacionService::misPublicaciones(): las suyas de cualquier estado, de a
// 12, filtradas por ?estado=, y el resumen con los números.
type Fila = Publicacion & {
    categoria: Pick<Categoria, 'id' | 'nombre'>;
    puntuacion_promedio: number | string | null;
};

type Resumen = {
    activas: number;
    pausadas: number;
    vendidas: number;
    bloqueadas: number;
    solicitudes_pendientes: number;
};

const CHIPS: Record<EstadoPublicacion, { texto: string; clases: string }> = {
    activa: { texto: 'Activa', clases: 'bg-green-100 text-green-800' },
    pausada: { texto: 'Pausada', clases: 'bg-amber-100 text-amber-800' },
    vendida: { texto: 'Vendida', clases: 'bg-slate-200 text-slate-700' },
    bloqueada: { texto: 'Bloqueada', clases: 'bg-red-100 text-red-800' },
};

const VACIO: Record<EstadoPublicacion, string> = {
    activa: 'No tenés publicaciones activas.',
    pausada: 'No tenés publicaciones pausadas.',
    vendida: 'No tenés publicaciones vendidas.',
    bloqueada: 'No tenés publicaciones bloqueadas.',
};

export default function Mias({
    publicaciones,
    resumen,
    filtros,
}: PageProps<{
    publicaciones: Paginado<Fila>;
    resumen: Resumen;
    filtros: { estado: EstadoPublicacion | null };
}>) {
    const [procesandoId, setProcesandoId] = useState<number | null>(null);
    // Publicación que se está por marcar como vendida (null = modal cerrado).
    const [aVender, setAVender] = useState<Fila | null>(null);

    const total =
        resumen.activas +
        resumen.pausadas +
        resumen.vendidas +
        resumen.bloqueadas;

    const pestanas: {
        valor: EstadoPublicacion | null;
        texto: string;
        cantidad: number;
    }[] = [
        { valor: null, texto: 'Todas', cantidad: total },
        { valor: 'activa', texto: 'Activas', cantidad: resumen.activas },
        { valor: 'pausada', texto: 'Pausadas', cantidad: resumen.pausadas },
        { valor: 'vendida', texto: 'Vendidas', cantidad: resumen.vendidas },
        {
            valor: 'bloqueada',
            texto: 'Bloqueadas',
            cantidad: resumen.bloqueadas,
        },
    ];

    const cambiarEstado = (fila: Fila, estado: EstadoPublicacion) => {
        router.patch(
            route('publicaciones.estado', fila.id),
            { estado },
            {
                preserveScroll: true,
                onStart: () => setProcesandoId(fila.id),
                onFinish: () => {
                    setProcesandoId(null);
                    setAVender(null);
                },
            },
        );
    };

    const pendientes = resumen.solicitudes_pendientes;

    return (
        <AuthenticatedLayout>
            <Head title="Mis publicaciones" />

            <div className="mx-auto max-w-5xl space-y-6 px-4 py-8 sm:px-6 lg:px-8">
                <header className="flex flex-wrap items-end justify-between gap-4">
                    <div>
                        <h1 className="font-display text-3xl font-bold text-marca-tinta">
                            Mis publicaciones
                        </h1>
                        <p className="mt-1 text-sm text-slate-600">
                            {total === 0
                                ? 'Todavía no publicaste nada.'
                                : total === 1
                                  ? 'Tenés 1 publicación.'
                                  : `Tenés ${total} publicaciones.`}
                        </p>
                    </div>
                    {total > 0 && <BotonPublicar />}
                </header>

                {pendientes > 0 && (
                    <Link
                        href={route('solicitudes-compra.index')}
                        className="group flex items-center gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-900 ring-1 ring-amber-200 transition hover:bg-amber-100/70 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                    >
                        <Inbox
                            className="h-5 w-5 shrink-0 text-amber-600"
                            aria-hidden="true"
                        />
                        <span className="flex-1 font-semibold">
                            {pendientes === 1
                                ? 'Tenés 1 solicitud de compra por responder.'
                                : `Tenés ${pendientes} solicitudes de compra por responder.`}
                        </span>
                        <span className="flex items-center gap-1 font-semibold">
                            Ver
                            <ArrowRight
                                className="h-4 w-4 transition-transform group-hover:translate-x-0.5"
                                aria-hidden="true"
                            />
                        </span>
                    </Link>
                )}

                {total === 0 ? (
                    <div className="flex flex-col items-center gap-3 rounded-2xl bg-white p-12 text-center shadow-sm ring-1 ring-slate-200/70">
                        <Package
                            className="h-12 w-12 text-slate-300"
                            aria-hidden="true"
                        />
                        <p className="font-semibold text-marca-tinta">
                            Publicá lo que producís
                        </p>
                        <p className="max-w-sm text-sm text-slate-600">
                            Cargá el producto, el precio y unas fotos. Los
                            compradores de la zona lo van a ver en el
                            marketplace.
                        </p>
                        <BotonPublicar />
                    </div>
                ) : (
                    <>
                        <nav
                            aria-label="Filtrar por estado"
                            className="flex flex-wrap gap-2"
                        >
                            {pestanas.map(({ valor, texto, cantidad }) => {
                                const activa = filtros.estado === valor;

                                return (
                                    <Link
                                        key={texto}
                                        href={route(
                                            'publicaciones.mias',
                                            valor ? { estado: valor } : {},
                                        )}
                                        preserveScroll
                                        aria-current={
                                            activa ? 'page' : undefined
                                        }
                                        className={`rounded-full px-4 py-1.5 text-sm font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600 focus-visible:ring-offset-2 ${
                                            activa
                                                ? 'bg-marca-azul-profundo text-white'
                                                : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-100'
                                        }`}
                                    >
                                        {texto}{' '}
                                        <span
                                            className={
                                                activa
                                                    ? 'text-white/80'
                                                    : 'text-slate-500'
                                            }
                                        >
                                            ({cantidad})
                                        </span>
                                    </Link>
                                );
                            })}
                        </nav>

                        {publicaciones.data.length === 0 ? (
                            <p className="rounded-2xl bg-white p-10 text-center text-sm text-slate-600 shadow-sm ring-1 ring-slate-200/70">
                                {filtros.estado
                                    ? VACIO[filtros.estado]
                                    : 'No hay publicaciones en esta página.'}
                            </p>
                        ) : (
                            <ul id="lista" className="scroll-mt-24 space-y-4">
                                {publicaciones.data.map((fila) => (
                                    <FilaPublicacion
                                        key={fila.id}
                                        fila={fila}
                                        procesando={procesandoId === fila.id}
                                        onCambiarEstado={(estado) =>
                                            cambiarEstado(fila, estado)
                                        }
                                        onVendida={() => setAVender(fila)}
                                    />
                                ))}
                            </ul>
                        )}

                        <Paginacion paginado={publicaciones} ancla="lista" />
                    </>
                )}
            </div>

            <Modal
                show={aVender !== null}
                onClose={() => procesandoId === null && setAVender(null)}
                maxWidth="md"
            >
                <div className="p-6">
                    <h2 className="text-lg font-medium text-gray-900">
                        ¿Marcar “{aVender?.titulo}” como vendida?
                    </h2>
                    <p className="mt-2 text-sm text-gray-600">
                        Va a dejar de aparecer en el marketplace. Si te
                        equivocaste, la podés reactivar después.
                    </p>
                    <div className="mt-6 flex justify-end gap-3">
                        <SecondaryButton
                            onClick={() => setAVender(null)}
                            disabled={procesandoId !== null}
                        >
                            Cancelar
                        </SecondaryButton>
                        <PrimaryButton
                            onClick={() =>
                                aVender && cambiarEstado(aVender, 'vendida')
                            }
                            disabled={procesandoId !== null}
                        >
                            Sí, marcar como vendida
                        </PrimaryButton>
                    </div>
                </div>
            </Modal>
        </AuthenticatedLayout>
    );
}

function BotonPublicar() {
    return (
        <Link
            href={route('publicaciones.create')}
            className="inline-flex items-center gap-1.5 rounded-xl bg-marca-ambar px-4 py-2.5 text-sm font-semibold text-amber-950 shadow-sm transition hover:brightness-105 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul active:scale-[0.97]"
        >
            <Plus className="h-4 w-4" aria-hidden="true" />
            Publicar
        </Link>
    );
}

const CLASES_ACCION =
    'inline-flex items-center rounded-lg bg-white px-3 py-1.5 text-sm font-semibold text-slate-700 ring-1 ring-slate-300 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul disabled:opacity-50';

function FilaPublicacion({
    fila,
    procesando,
    onCambiarEstado,
    onVendida,
}: {
    fila: Fila;
    procesando: boolean;
    onCambiarEstado: (estado: EstadoPublicacion) => void;
    onVendida: () => void;
}) {
    const estado = fila.estado ?? 'activa';
    const chip = CHIPS[estado];
    const portada = fila.fotos?.[0]?.url;
    // Al llegar a 0 el backend la pausa sola y, al reponer, la reactiva (KAN-180).
    const sinStock = fila.stock <= 0;

    return (
        <li className="flex flex-col gap-4 rounded-2xl bg-white p-4 shadow-sm ring-1 ring-slate-200/70 sm:flex-row">
            {portada ? (
                <img
                    src={portada}
                    alt=""
                    loading="lazy"
                    className="aspect-[4/3] w-full rounded-xl object-cover sm:w-40 sm:self-start"
                />
            ) : (
                <PlaceholderCategoria
                    categoria={fila.categoria.nombre}
                    className="aspect-[4/3] w-full rounded-xl sm:w-40 sm:self-start"
                />
            )}

            <div className="min-w-0 flex-1 space-y-2">
                <div className="flex flex-wrap items-center gap-2 text-xs">
                    <span
                        className={`rounded-full px-2.5 py-0.5 font-semibold ${chip.clases}`}
                    >
                        {chip.texto}
                    </span>
                    <span className="text-slate-500">
                        {fila.categoria.nombre}
                    </span>
                    {fila.puntuacion_promedio !== null && (
                        <span className="flex items-center gap-1 text-slate-600">
                            <Estrellas
                                valor={Number(fila.puntuacion_promedio)}
                                className="text-sm"
                            />
                            {Number(fila.puntuacion_promedio).toFixed(1)}
                        </span>
                    )}
                </div>

                <h2 className="text-lg font-semibold text-marca-tinta">
                    <Link
                        href={route('publicaciones.show', fila.id)}
                        className="rounded hover:text-marca-azul hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                    >
                        {fila.titulo}
                    </Link>
                </h2>

                <p className="text-sm text-slate-600">
                    <span className="font-semibold text-slate-900">
                        {formatearPrecio(fila.precio)}
                    </span>{' '}
                    por {fila.unidad} ·{' '}
                    {sinStock
                        ? 'Sin stock'
                        : `Stock: ${fila.stock.toLocaleString('es-AR')} ${fila.unidad}`}
                </p>

                {estado === 'pausada' && sinStock && (
                    <p className="text-sm text-amber-800">
                        Se pausó automáticamente por falta de stock. Al
                        reponerlo vuelve a estar activa.
                    </p>
                )}
                {estado === 'bloqueada' && (
                    <p className="rounded-lg bg-red-50 p-3 text-sm text-red-800">
                        La bloqueó un administrador.
                        {fila.motivo_bloqueo &&
                            ` Motivo: ${fila.motivo_bloqueo}`}
                    </p>
                )}

                <div className="flex flex-wrap gap-2 pt-1">
                    {/* Bloqueada, el servidor no deja editarla. */}
                    {estado !== 'bloqueada' && (
                        <Link
                            href={route('publicaciones.edit', fila.id)}
                            className={CLASES_ACCION}
                        >
                            {estado === 'pausada' && sinStock
                                ? 'Reponer stock'
                                : 'Editar'}
                        </Link>
                    )}
                    {estado === 'activa' && (
                        <button
                            type="button"
                            onClick={() => onCambiarEstado('pausada')}
                            disabled={procesando}
                            className={CLASES_ACCION}
                        >
                            Pausar
                        </button>
                    )}
                    {(estado === 'pausada' || estado === 'vendida') &&
                        !sinStock && (
                            <button
                                type="button"
                                onClick={() => onCambiarEstado('activa')}
                                disabled={procesando}
                                className={CLASES_ACCION}
                            >
                                Reactivar
                            </button>
                        )}
                    {(estado === 'activa' || estado === 'pausada') && (
                        <button
                            type="button"
                            onClick={onVendida}
                            disabled={procesando}
                            className={CLASES_ACCION}
                        >
                            Marcar como vendida
                        </button>
                    )}
                </div>
            </div>
        </li>
    );
}
