import {
    BloqueVerificarEmail,
    useEmailVerificado,
} from '@/Components/AvisoVerificarEmail';
import Estrellas from '@/Components/Estrellas';
import ResenaForm from '@/Components/ResenaForm';
import { Resena, User } from '@/types';
import { Link } from '@inertiajs/react';
import { CircleCheck } from 'lucide-react';

const formatoFecha = new Intl.DateTimeFormat('es-AR', {
    day: 'numeric',
    month: 'long',
    year: 'numeric',
});

// Sin cuenta, el servidor no manda quién la escribió (KAN-321).
export type ResenaDetalle = Omit<Resena, 'usuario'> &
    Partial<Pick<Resena, 'usuario'>>;

// Reseñas del detalle (KAN-59): resumen con estrellas, lista y formulario.
export default function ResenasPublicacion({
    publicacionId,
    resenas,
    promedio,
    usuario,
    puedeResenar,
}: {
    publicacionId: number;
    resenas: ResenaDetalle[];
    promedio: number | null;
    usuario: User | null;
    // false para el dueño (no reseña lo suyo) y en las eliminadas.
    puedeResenar: boolean;
}) {
    const emailVerificado = useEmailVerificado();
    // Cada usuario deja una sola: no mostrar un formulario que el servidor
    // va a rechazar (StoreResenaRequest lo valida igual).
    const yaReseno =
        usuario !== null && resenas.some((r) => r.usuario?.id === usuario.id);

    return (
        // El id lo usa la alerta de reseña nueva (KAN-344) para bajar directo
        // hasta acá; scroll-mt deja lugar al navbar fijo.
        <section
            id="resenas"
            className="scroll-mt-24 bg-white p-5 shadow-sm ring-1 ring-slate-200/70 sm:rounded-2xl sm:p-6"
        >
            <h2 className="font-display text-xl font-bold text-marca-tinta">
                Reseñas
            </h2>

            {promedio === null ? (
                <p className="mt-3 text-sm text-slate-600">
                    Todavía no hay reseñas para esta publicación.
                </p>
            ) : (
                <>
                    <Resumen resenas={resenas} promedio={promedio} />
                    <ul className="mt-5 divide-y divide-slate-100 border-t border-slate-100">
                        {resenas.map((resena) => (
                            <li key={resena.id} className="py-4">
                                <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
                                    <Estrellas valor={resena.puntuacion} />
                                    <span className="text-sm font-semibold text-marca-tinta">
                                        {resena.usuario?.name ??
                                            'Usuario de AgroConnect'}
                                    </span>
                                    {resena.compra_verificada && (
                                        <span
                                            title="Le compró a este productor por AgroConnect"
                                            className="inline-flex items-center gap-1 rounded-full bg-green-100 px-2 py-0.5 text-[11px] font-semibold text-green-800 ring-1 ring-green-200"
                                        >
                                            <CircleCheck
                                                className="h-3.5 w-3.5"
                                                aria-hidden="true"
                                            />
                                            Compra verificada
                                        </span>
                                    )}
                                    <span className="text-xs text-slate-500">
                                        {formatoFecha.format(
                                            new Date(resena.created_at),
                                        )}
                                    </span>
                                </div>
                                {resena.comentario && (
                                    <p className="mt-2 whitespace-pre-line break-words text-sm text-slate-700">
                                        {resena.comentario}
                                    </p>
                                )}
                            </li>
                        ))}
                    </ul>
                </>
            )}

            {puedeResenar && (
                <div className="mt-5 border-t border-slate-100 pt-5">
                    {!usuario ? (
                        <p className="text-sm text-slate-600">
                            ¿Ya le compraste?{' '}
                            <Link
                                href={route('login')}
                                className="font-semibold text-marca-azul-profundo hover:underline"
                            >
                                Ingresá para dejar tu reseña
                            </Link>
                            .
                        </p>
                    ) : yaReseno ? (
                        <p className="text-sm text-slate-600">
                            Ya dejaste tu reseña en esta publicación. ¡Gracias
                            por compartir tu experiencia!
                        </p>
                    ) : emailVerificado ? (
                        <ResenaForm publicacionId={publicacionId} />
                    ) : (
                        <BloqueVerificarEmail accion="dejar una reseña" />
                    )}
                </div>
            )}
        </section>
    );
}

// Promedio grande y cuántas hay de cada puntuación.
function Resumen({
    resenas,
    promedio,
}: {
    resenas: ResenaDetalle[];
    promedio: number;
}) {
    const total = resenas.length;

    return (
        <div className="mt-4 flex flex-col gap-5 sm:flex-row sm:items-center sm:gap-10">
            <div className="shrink-0">
                <p className="font-display text-5xl font-extrabold text-marca-tinta">
                    {promedio.toLocaleString('es-AR', {
                        minimumFractionDigits: 1,
                        maximumFractionDigits: 1,
                    })}
                </p>
                <Estrellas valor={promedio} className="text-xl" />
                <p className="mt-1 text-sm text-slate-600">
                    {total} {total === 1 ? 'reseña' : 'reseñas'}
                </p>
            </div>

            <ul className="max-w-sm flex-1 space-y-1.5">
                {[5, 4, 3, 2, 1].map((n) => {
                    const cantidad = resenas.filter(
                        (r) => r.puntuacion === n,
                    ).length;

                    return (
                        <li
                            key={n}
                            className="flex items-center gap-3 text-sm text-slate-600"
                        >
                            <span className="w-8 shrink-0">
                                {n}{' '}
                                <span
                                    aria-hidden="true"
                                    className="text-amber-400"
                                >
                                    ★
                                </span>
                                <span className="sr-only">estrellas:</span>
                            </span>
                            <span
                                aria-hidden="true"
                                className="h-2 flex-1 overflow-hidden rounded-full bg-slate-100"
                            >
                                <span
                                    className="block h-full rounded-full bg-amber-400"
                                    style={{
                                        width: `${(cantidad / total) * 100}%`,
                                    }}
                                />
                            </span>
                            <span className="w-6 shrink-0 text-right tabular-nums">
                                {cantidad}
                            </span>
                        </li>
                    );
                })}
            </ul>
        </div>
    );
}
