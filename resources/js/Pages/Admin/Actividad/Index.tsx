import Paginacion from '@/Components/Paginacion';
import AdminLayout from '@/Layouts/AdminLayout';
import { PageProps, Paginado } from '@/types';
import { Link } from '@inertiajs/react';
import {
    Ban,
    Flag,
    History,
    LockOpen,
    LucideIcon,
    RotateCcw,
    Trash2,
    UserCheck,
    UserCog,
    UserMinus,
    UserPlus,
    UserX,
} from 'lucide-react';
import { ReactNode } from 'react';

// Sección "Actividad" del panel admin (KAN-315): línea de tiempo de lo que
// hicieron los administradores. Lo que manda ActividadController::index(), de
// a 20 y filtrado por ?accion=.
interface Actividad {
    id: number;
    accion: string;
    // Datos extra según la acción: motivo, rol anterior y nuevo, estado...
    detalle: Record<string, string | number | null> | null;
    created_at: string;
    // null si el administrador eliminó su cuenta: queda qué hizo, sin su nombre.
    admin: { id: number; name: string } | null;
    // Nombre del usuario o título de la publicación. null si ya no existe.
    afectado: string | null;
    // Para abrir la publicación, aunque esté eliminada. null si ya no existe.
    publicacion_id: number | null;
}

const ROLES: Record<string, string> = {
    productor: 'productor',
    comprador: 'comprador',
    admin: 'administrador',
};

const rol = (valor: unknown) => ROLES[String(valor)] ?? String(valor);

// Cada acción que registra el backend (Auditoria::registrar): cómo se llama en
// el filtro, su ícono y cómo se cuenta. "quien" ya viene en negrita.
const ACCIONES: Record<
    string,
    {
        filtro: string;
        Icono: LucideIcon;
        color: string;
        frase: (quien: ReactNode, a: Actividad) => ReactNode;
        detalle?: (a: Actividad) => string | null;
    }
> = {
    validar_socio: {
        filtro: 'Socios validados',
        Icono: UserCheck,
        color: 'bg-green-100 text-green-700',
        frase: (quien) => <>validó a {quien} como socio</>,
    },
    rechazar_socio: {
        filtro: 'Socios rechazados',
        Icono: UserX,
        color: 'bg-red-100 text-red-700',
        frase: (quien) => <>rechazó la solicitud de socio de {quien}</>,
    },
    bloquear_publicacion: {
        filtro: 'Publicaciones bloqueadas',
        Icono: Ban,
        color: 'bg-red-100 text-red-700',
        frase: (quien) => <>bloqueó la publicación {quien}</>,
        detalle: (a) =>
            a.detalle?.motivo ? `Motivo: ${a.detalle.motivo}` : null,
    },
    desbloquear_publicacion: {
        filtro: 'Publicaciones desbloqueadas',
        Icono: LockOpen,
        color: 'bg-green-100 text-green-700',
        frase: (quien) => <>desbloqueó la publicación {quien}</>,
    },
    eliminar_publicacion: {
        filtro: 'Publicaciones eliminadas',
        Icono: Trash2,
        color: 'bg-red-100 text-red-700',
        frase: (quien) => <>eliminó la publicación {quien}</>,
    },
    restaurar_publicacion: {
        filtro: 'Publicaciones restauradas',
        Icono: RotateCcw,
        color: 'bg-green-100 text-green-700',
        frase: (quien) => <>restauró la publicación {quien}</>,
    },
    resolver_denuncia: {
        filtro: 'Denuncias resueltas',
        Icono: Flag,
        color: 'bg-amber-100 text-amber-700',
        frase: (quien, a) => (
            <>
                {a.detalle?.estado === 'descartada' ? 'descartó' : 'revisó'} una
                denuncia sobre {quien}
            </>
        ),
    },
    cambiar_rol: {
        filtro: 'Cambios de rol',
        Icono: UserCog,
        color: 'bg-sky-100 text-marca-azul-profundo',
        frase: (quien) => <>cambió el rol de {quien}</>,
        detalle: (a) =>
            a.detalle?.rol_nuevo
                ? `De ${rol(a.detalle.rol_anterior)} a ${rol(a.detalle.rol_nuevo)}`
                : null,
    },
    inhabilitar_usuario: {
        filtro: 'Cuentas inhabilitadas',
        Icono: UserMinus,
        color: 'bg-red-100 text-red-700',
        frase: (quien) => <>inhabilitó la cuenta de {quien}</>,
    },
    reactivar_usuario: {
        filtro: 'Cuentas reactivadas',
        Icono: UserPlus,
        color: 'bg-green-100 text-green-700',
        frase: (quien) => <>reactivó la cuenta de {quien}</>,
    },
};

const formatoDia = new Intl.DateTimeFormat('es-AR', {
    day: 'numeric',
    month: 'long',
    year: 'numeric',
});
const formatoHora = new Intl.DateTimeFormat('es-AR', {
    hour: '2-digit',
    minute: '2-digit',
});

// "Hoy", "Ayer" o "24 de noviembre de 2026", por día de calendario.
function tituloDia(fecha: Date): string {
    const ayer = new Date();
    ayer.setDate(ayer.getDate() - 1);

    if (fecha.toDateString() === new Date().toDateString()) return 'Hoy';
    if (fecha.toDateString() === ayer.toDateString()) return 'Ayer';
    return formatoDia.format(fecha);
}

// Vienen ordenadas de la más nueva a la más vieja: alcanza con cortar al cambiar de día.
function porDia(actividades: Actividad[]) {
    const dias: { titulo: string; items: Actividad[] }[] = [];
    for (const actividad of actividades) {
        const titulo = tituloDia(new Date(actividad.created_at));
        const ultimo = dias[dias.length - 1];
        if (ultimo?.titulo === titulo) ultimo.items.push(actividad);
        else dias.push({ titulo, items: [actividad] });
    }
    return dias;
}

export default function Index({
    actividades,
    filtros,
}: PageProps<{
    actividades: Paginado<Actividad>;
    // Sin filtros, Laravel manda un array vacío.
    filtros: { accion?: string } | [];
}>) {
    const accion = 'accion' in filtros ? filtros.accion : undefined;

    const chips = [
        { valor: undefined, texto: 'Todas' },
        ...Object.entries(ACCIONES).map(([valor, { filtro }]) => ({
            valor,
            texto: filtro,
        })),
    ];

    return (
        <AdminLayout titulo="Actividad">
            <div className="mx-auto max-w-4xl space-y-6">
                <nav
                    aria-label="Filtrar por tipo de acción"
                    className="flex flex-wrap gap-2"
                >
                    {chips.map(({ valor, texto }) => {
                        const activo = accion === valor;

                        return (
                            <Link
                                key={texto}
                                href={route(
                                    'admin.actividad.index',
                                    valor ? { accion: valor } : {},
                                )}
                                preserveScroll
                                aria-current={activo ? 'page' : undefined}
                                className={`rounded-full px-3.5 py-1.5 text-xs font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600 focus-visible:ring-offset-2 ${
                                    activo
                                        ? 'bg-marca-azul-profundo text-white'
                                        : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-100'
                                }`}
                            >
                                {texto}
                            </Link>
                        );
                    })}
                </nav>

                {actividades.data.length === 0 ? (
                    <div className="flex flex-col items-center gap-2 rounded-xl bg-white p-12 text-center shadow-sm ring-1 ring-slate-200">
                        <History
                            className="h-8 w-8 text-slate-300"
                            aria-hidden="true"
                        />
                        <p className="text-sm text-slate-600">
                            {accion
                                ? 'No hay actividad de este tipo.'
                                : 'Todavía no hay actividad registrada.'}
                        </p>
                    </div>
                ) : (
                    <div id="lista" className="scroll-mt-24 space-y-6">
                        {porDia(actividades.data).map(({ titulo, items }) => (
                            <section key={titulo}>
                                <h2 className="mb-2 text-sm font-semibold text-slate-500">
                                    {titulo}
                                </h2>
                                <ul className="divide-y divide-slate-100 rounded-xl bg-white shadow-sm ring-1 ring-slate-200">
                                    {items.map((actividad) => (
                                        <Renglon
                                            key={actividad.id}
                                            actividad={actividad}
                                        />
                                    ))}
                                </ul>
                            </section>
                        ))}
                    </div>
                )}

                <Paginacion paginado={actividades} ancla="lista" />
            </div>
        </AdminLayout>
    );
}

function Renglon({ actividad }: { actividad: Actividad }) {
    const estilo = ACCIONES[actividad.accion];
    const Icono = estilo?.Icono ?? History;
    const detalle = estilo?.detalle?.(actividad);
    const fecha = new Date(actividad.created_at);
    const nombre = (
        <strong className="font-semibold text-slate-900">
            {actividad.afectado ?? '(ya no existe)'}
        </strong>
    );
    const quien = actividad.publicacion_id ? (
        <Link
            href={route('publicaciones.show', actividad.publicacion_id)}
            className="underline-offset-2 hover:underline"
        >
            {nombre}
        </Link>
    ) : (
        nombre
    );

    return (
        <li className="flex items-start gap-3 p-4">
            <span
                className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-full ${
                    estilo?.color ?? 'bg-slate-100 text-slate-600'
                }`}
            >
                <Icono
                    className="h-[1.125rem] w-[1.125rem]"
                    aria-hidden="true"
                />
            </span>
            <div className="min-w-0 flex-1 text-sm text-slate-600">
                <p>
                    <strong className="font-semibold text-slate-900">
                        {actividad.admin?.name ?? 'Administrador eliminado'}
                    </strong>{' '}
                    {/* Si el backend suma una acción nueva, se muestra su nombre. */}
                    {estilo
                        ? estilo.frase(quien, actividad)
                        : actividad.accion.replace(/_/g, ' ')}
                </p>
                {detalle && <p className="mt-0.5 text-slate-500">{detalle}</p>}
            </div>
            <time
                dateTime={actividad.created_at}
                className="shrink-0 text-xs text-slate-500"
            >
                {formatoHora.format(fecha)}
            </time>
        </li>
    );
}
