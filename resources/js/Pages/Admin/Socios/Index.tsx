import BotonExportar from '@/Components/Admin/BotonExportar';
import Avatar from '@/Components/Avatar';
import {
    BotonGuardar,
    BotonPeligro,
    BotonSecundario,
    Campo,
    CLASES_CAMPO,
} from '@/Components/Formulario';
import Modal from '@/Components/Modal';
import Paginacion from '@/Components/Paginacion';
import AdminLayout from '@/Layouts/AdminLayout';
import { Paginado } from '@/types';
import { Link, router, useForm } from '@inertiajs/react';
import {
    BadgeCheck,
    Check,
    LucideIcon,
    Search,
    UserMinus,
    UserX,
    X,
} from 'lucide-react';
import {
    CSSProperties,
    FormEventHandler,
    useEffect,
    useRef,
    useState,
} from 'react';

// Socios del Consorcio en el panel admin (KAN-324): las solicitudes, los
// validados y los rechazados. Lo que manda SocioController::index(), de a 20.
type Estado = 'pendientes' | 'validados' | 'rechazados';

interface Socio {
    id: number;
    name: string;
    email: string;
    telefono: string | null;
    numero: string;
    // Cuándo se pidió, se validó o se rechazó, según la pestaña. null en los
    // validados antes de que se empezara a guardar.
    fecha: string | null;
    motivo: string | null;
}

type Accion = 'validar' | 'rechazar' | 'quitar';

const PESTANAS: {
    valor: Estado;
    etiqueta: string;
    fecha: string;
    ayuda: string;
    vacio: string;
}[] = [
    {
        valor: 'pendientes',
        etiqueta: 'Pendientes',
        fecha: 'Solicitado',
        ayuda: 'Cargaron su número de socio y esperan que el Consorcio lo confirme. Al validarlos, sus publicaciones aparecen primero en las búsquedas.',
        vacio: 'No hay solicitudes pendientes. ¡Todo al día!',
    },
    {
        valor: 'validados',
        etiqueta: 'Validados',
        fecha: 'Validado',
        ayuda: 'Llevan la insignia de socio y sus publicaciones aparecen primero en las búsquedas.',
        vacio: 'Todavía no hay socios validados.',
    },
    {
        valor: 'rechazados',
        etiqueta: 'Rechazados',
        fecha: 'Rechazado',
        ayuda: 'El productor ve el motivo en su perfil. Si corrige el número, vuelve a Pendientes.',
        vacio: 'No hay socios rechazados.',
    },
];

const MAX_MOTIVO = 300;

const CLASE_ACCION =
    'inline-flex items-center gap-1.5 whitespace-nowrap rounded-lg px-3 py-1.5 text-xs font-semibold transition-colors duration-150 focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600 focus-visible:ring-offset-1';

const formatoFecha = new Intl.DateTimeFormat('es-AR', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
});

const mostrarFecha = (fecha: string | null) =>
    fecha ? formatoFecha.format(new Date(fecha)) : 'Sin registrar';

export default function Index({
    socios,
    estado_actual,
    busqueda: busquedaActual,
    totales,
}: {
    socios: Paginado<Socio>;
    estado_actual: Estado;
    busqueda: string;
    totales: Record<Estado, number>;
}) {
    const [busqueda, setBusqueda] = useState(busquedaActual);
    const [confirmando, setConfirmando] = useState<{
        socio: Socio;
        accion: Accion;
    } | null>(null);

    const pestana =
        PESTANAS.find((p) => p.valor === estado_actual) ?? PESTANAS[0];

    const parametros = (estado: Estado, q: string) => ({
        estado,
        ...(q ? { q } : {}),
    });

    // El buscador filtra solo, cuando se deja de escribir (400 ms).
    const primeraVez = useRef(true);
    useEffect(() => {
        if (primeraVez.current) {
            primeraVez.current = false;
            return;
        }
        const espera = setTimeout(
            () =>
                router.get(
                    route('admin.socios.index'),
                    parametros(estado_actual, busqueda.trim()),
                    {
                        preserveState: true,
                        preserveScroll: true,
                        replace: true,
                    },
                ),
            400,
        );
        return () => clearTimeout(espera);
        // Solo depende del texto: la pestaña se lee al momento de pedir.
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [busqueda]);

    const acciones = (socio: Socio) => (
        <Acciones
            socio={socio}
            estado={estado_actual}
            onElegir={(accion) => setConfirmando({ socio, accion })}
        />
    );

    return (
        <AdminLayout
            titulo="Socios del Consorcio"
            acciones={
                // Baja los socios ya validados (KAN-318).
                <BotonExportar
                    href={route('admin.exportar.socios')}
                    etiqueta="Exportar socios"
                />
            }
        >
            <div id="lista" className="mx-auto max-w-7xl space-y-5">
                <div className="flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between">
                    <nav
                        aria-label="Filtrar socios por estado"
                        className="flex flex-wrap gap-2"
                    >
                        {PESTANAS.map(({ valor, etiqueta }) => {
                            const activa = valor === estado_actual;

                            return (
                                <Link
                                    key={valor}
                                    href={route(
                                        'admin.socios.index',
                                        parametros(valor, busqueda.trim()),
                                    )}
                                    preserveScroll
                                    preserveState
                                    aria-current={activa ? 'page' : undefined}
                                    className={`inline-flex items-center gap-2 rounded-full px-4 py-1.5 text-sm font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600 focus-visible:ring-offset-2 ${
                                        activa
                                            ? 'bg-marca-azul-profundo text-white'
                                            : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-100'
                                    }`}
                                >
                                    {etiqueta}
                                    <span
                                        className={`rounded-full px-2 text-xs font-semibold tabular-nums ${
                                            activa
                                                ? 'bg-white/20'
                                                : valor === 'pendientes' &&
                                                    totales.pendientes > 0
                                                  ? 'bg-amber-100 text-amber-800'
                                                  : 'bg-slate-100'
                                        }`}
                                    >
                                        {totales[valor]}
                                    </span>
                                </Link>
                            );
                        })}
                    </nav>

                    <label className="relative block lg:w-80">
                        <span className="sr-only">Buscar socios</span>
                        <Search
                            className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400"
                            aria-hidden="true"
                        />
                        <input
                            type="search"
                            value={busqueda}
                            onChange={(e) => setBusqueda(e.target.value)}
                            placeholder="Nombre, email o número de socio"
                            className="block w-full rounded-lg border-slate-300 pl-9 text-sm shadow-sm focus:border-sky-600 focus:ring-sky-600"
                        />
                    </label>
                </div>

                <p className="text-sm text-slate-600">{pestana.ayuda}</p>

                {socios.data.length === 0 ? (
                    <div className="flex flex-col items-center gap-2 rounded-xl bg-white p-12 text-center shadow-sm ring-1 ring-slate-200">
                        <BadgeCheck
                            className="h-8 w-8 text-slate-300"
                            aria-hidden="true"
                        />
                        <p className="text-sm text-slate-600">
                            {busquedaActual
                                ? `No encontramos socios con “${busquedaActual}” en ${pestana.etiqueta}.`
                                : pestana.vacio}
                        </p>
                        {busquedaActual && (
                            <button
                                type="button"
                                onClick={() => setBusqueda('')}
                                className="text-sm font-medium text-marca-azul-profundo hover:underline"
                            >
                                Limpiar búsqueda
                            </button>
                        )}
                    </div>
                ) : (
                    <>
                        {/* Celular: una tarjeta por socio. */}
                        <ul className="space-y-3 md:hidden">
                            {socios.data.map((socio, i) => (
                                <li
                                    key={socio.id}
                                    className="aparecer space-y-3 rounded-xl bg-white p-4 shadow-sm ring-1 ring-slate-200"
                                    style={{ '--orden': i } as CSSProperties}
                                >
                                    <Persona socio={socio} />
                                    <dl className="grid grid-cols-2 gap-3 text-sm">
                                        <div className="min-w-0">
                                            <dt className="text-xs text-slate-500">
                                                Número de socio
                                            </dt>
                                            <dd className="mt-1">
                                                <Numero valor={socio.numero} />
                                            </dd>
                                        </div>
                                        <div>
                                            <dt className="text-xs text-slate-500">
                                                {pestana.fecha}
                                            </dt>
                                            <dd className="mt-1 text-slate-700">
                                                {mostrarFecha(socio.fecha)}
                                            </dd>
                                        </div>
                                    </dl>
                                    {socio.motivo && (
                                        <p className="break-words rounded-lg bg-red-50 p-3 text-sm text-red-800">
                                            {socio.motivo}
                                        </p>
                                    )}
                                    {acciones(socio)}
                                </li>
                            ))}
                        </ul>

                        {/* Tablet y compu: tabla. */}
                        <div className="hidden overflow-x-auto rounded-xl bg-white shadow-sm ring-1 ring-slate-200 md:block">
                            <table className="min-w-full divide-y divide-slate-200 text-sm">
                                <thead className="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wider text-slate-500">
                                    <tr>
                                        <th scope="col" className="px-4 py-3">
                                            Productor
                                        </th>
                                        <th scope="col" className="px-4 py-3">
                                            N.º de socio
                                        </th>
                                        <th scope="col" className="px-4 py-3">
                                            {pestana.fecha}
                                        </th>
                                        {estado_actual === 'rechazados' && (
                                            <th
                                                scope="col"
                                                className="px-4 py-3"
                                            >
                                                Motivo
                                            </th>
                                        )}
                                        <th
                                            scope="col"
                                            className="px-4 py-3 text-right"
                                        >
                                            Acciones
                                        </th>
                                    </tr>
                                </thead>
                                <tbody className="divide-y divide-slate-100 text-slate-700">
                                    {socios.data.map((socio, i) => (
                                        <tr
                                            key={socio.id}
                                            className="aparecer"
                                            style={
                                                {
                                                    '--orden': i,
                                                } as CSSProperties
                                            }
                                        >
                                            <td className="px-4 py-3">
                                                <Persona socio={socio} />
                                            </td>
                                            <td className="px-4 py-3">
                                                <Numero valor={socio.numero} />
                                            </td>
                                            <td className="whitespace-nowrap px-4 py-3 text-slate-500">
                                                {mostrarFecha(socio.fecha)}
                                            </td>
                                            {estado_actual === 'rechazados' && (
                                                <td className="max-w-xs break-words px-4 py-3">
                                                    {socio.motivo}
                                                </td>
                                            )}
                                            <td className="px-4 py-3">
                                                {acciones(socio)}
                                            </td>
                                        </tr>
                                    ))}
                                </tbody>
                            </table>
                        </div>

                        <Paginacion paginado={socios} ancla="lista" />
                    </>
                )}
            </div>

            <ModalAccion
                // Se monta de nuevo en cada apertura: así no queda el motivo anterior.
                key={
                    confirmando
                        ? `${confirmando.accion}-${confirmando.socio.id}`
                        : 'cerrado'
                }
                confirmando={confirmando}
                onCerrar={() => setConfirmando(null)}
            />
        </AdminLayout>
    );
}

function Persona({ socio }: { socio: Socio }) {
    return (
        <div className="flex items-center gap-3">
            <Avatar nombre={socio.name} />
            <div className="min-w-0">
                <p className="font-medium text-slate-900">{socio.name}</p>
                <p className="break-all text-xs text-slate-500">
                    {socio.email}
                </p>
                {socio.telefono && (
                    <p className="text-xs text-slate-500">{socio.telefono}</p>
                )}
            </div>
        </div>
    );
}

function Numero({ valor }: { valor: string }) {
    return (
        <span className="inline-block break-all rounded-md bg-slate-100 px-2 py-1 font-mono text-slate-800">
            {valor}
        </span>
    );
}

function Acciones({
    socio,
    estado,
    onElegir,
}: {
    socio: Socio;
    estado: Estado;
    onElegir: (accion: Accion) => void;
}) {
    return (
        <div className="flex flex-wrap gap-2 md:justify-end">
            {estado !== 'validados' && (
                <button
                    type="button"
                    onClick={() => onElegir('validar')}
                    aria-label={`Validar a ${socio.name}`}
                    className={`${CLASE_ACCION} bg-green-700 text-white hover:bg-green-800`}
                >
                    <Check className="h-3.5 w-3.5" aria-hidden="true" />
                    Validar
                </button>
            )}
            {estado === 'pendientes' && (
                <button
                    type="button"
                    onClick={() => onElegir('rechazar')}
                    aria-label={`Rechazar a ${socio.name}`}
                    className={`${CLASE_ACCION} bg-white text-red-700 ring-1 ring-red-200 hover:bg-red-50`}
                >
                    <X className="h-3.5 w-3.5" aria-hidden="true" />
                    Rechazar
                </button>
            )}
            {estado === 'validados' && (
                <button
                    type="button"
                    onClick={() => onElegir('quitar')}
                    aria-label={`Quitar la validación a ${socio.name}`}
                    className={`${CLASE_ACCION} bg-white text-red-700 ring-1 ring-red-200 hover:bg-red-50`}
                >
                    <UserMinus className="h-3.5 w-3.5" aria-hidden="true" />
                    Quitar validación
                </button>
            )}
        </div>
    );
}

const TEXTOS: Record<
    Accion,
    {
        Icono: LucideIcon;
        color: string;
        titulo: (nombre: string) => string;
        texto: string;
        boton: string;
    }
> = {
    validar: {
        Icono: BadgeCheck,
        color: 'bg-green-50 text-green-700',
        titulo: (nombre) => `¿Validar a ${nombre} como socio?`,
        texto: 'Revisá que el número corresponda a un socio real. Sus publicaciones van a mostrar la insignia y aparecer primero en las búsquedas.',
        boton: 'Validar socio',
    },
    rechazar: {
        Icono: UserX,
        color: 'bg-red-50 text-red-600',
        titulo: (nombre) => `¿Rechazar la solicitud de ${nombre}?`,
        texto: 'Va a ver el motivo en su perfil de la web y va a poder corregir el número.',
        boton: 'Rechazar solicitud',
    },
    quitar: {
        Icono: UserMinus,
        color: 'bg-red-50 text-red-600',
        titulo: (nombre) => `¿Quitarle la validación a ${nombre}?`,
        texto: 'Pierde la insignia y la prioridad en las búsquedas. Pasa a Rechazados y va a ver el motivo en su perfil de la web.',
        boton: 'Quitar validación',
    },
};

function ModalAccion({
    confirmando,
    onCerrar,
}: {
    confirmando: { socio: Socio; accion: Accion } | null;
    onCerrar: () => void;
}) {
    const { data, setData, post, processing, errors } = useForm({ motivo: '' });

    if (!confirmando) return null;

    const { socio, accion } = confirmando;
    const { Icono, color, titulo, texto, boton } = TEXTOS[accion];
    const pideMotivo = accion !== 'validar';

    const enviar: FormEventHandler = (e) => {
        e.preventDefault();
        post(
            route(
                pideMotivo ? 'admin.socios.rechazar' : 'admin.socios.aceptar',
                socio.id,
            ),
            { preserveScroll: true, onSuccess: onCerrar },
        );
    };

    return (
        <Modal show onClose={() => !processing && onCerrar()} maxWidth="md">
            <form onSubmit={enviar} className="p-6">
                <div className="flex gap-3">
                    <span
                        className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-full ${color}`}
                    >
                        <Icono className="h-5 w-5" aria-hidden="true" />
                    </span>
                    <div className="min-w-0">
                        <h2 className="break-words font-display text-lg font-bold text-marca-tinta">
                            {titulo(socio.name)}
                        </h2>
                        <p className="mt-1 text-sm text-slate-600">{texto}</p>
                        <p className="mt-3 text-sm text-slate-600">
                            Número de socio: <Numero valor={socio.numero} />
                        </p>
                    </div>
                </div>

                {pideMotivo && (
                    <div className="mt-5">
                        <Campo
                            id="motivo"
                            etiqueta="Motivo"
                            error={errors.motivo}
                            ayuda={`${data.motivo.length}/${MAX_MOTIVO}`}
                        >
                            <textarea
                                id="motivo"
                                rows={3}
                                value={data.motivo}
                                onChange={(e) =>
                                    setData('motivo', e.target.value)
                                }
                                maxLength={MAX_MOTIVO}
                                required
                                aria-invalid={errors.motivo ? true : undefined}
                                aria-describedby={
                                    errors.motivo ? 'motivo-error' : undefined
                                }
                                placeholder={
                                    accion === 'rechazar'
                                        ? 'Por ejemplo: el número no figura en el padrón.'
                                        : 'Por ejemplo: se dio de baja del Consorcio.'
                                }
                                className={CLASES_CAMPO}
                            />
                        </Campo>
                    </div>
                )}

                <div className="mt-6 flex flex-wrap justify-end gap-3">
                    <BotonSecundario onClick={onCerrar} disabled={processing}>
                        Cancelar
                    </BotonSecundario>
                    {pideMotivo ? (
                        <BotonPeligro type="submit" disabled={processing}>
                            {boton}
                        </BotonPeligro>
                    ) : (
                        <BotonGuardar disabled={processing}>
                            {boton}
                        </BotonGuardar>
                    )}
                </div>
            </form>
        </Modal>
    );
}
