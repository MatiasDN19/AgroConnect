import { avisar } from '@/Components/Avisos/avisos';
import {
    BotonGuardar,
    BotonPeligro,
    BotonSecundario,
    Campo,
    CLASES_CAMPO,
} from '@/Components/Formulario';
import Modal from '@/Components/Modal';
import { estiloCategoria } from '@/Components/PlaceholderCategoria';
import AdminLayout from '@/Layouts/AdminLayout';
import { Categoria } from '@/types';
import { useForm } from '@inertiajs/react';
import { Pencil, Plus, Search, Tag, Trash2 } from 'lucide-react';
import { CSSProperties, FormEventHandler, useState } from 'react';

// Categorías del panel admin (KAN-324).

const CLASE_ACCION =
    'inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-semibold ring-1 transition-colors duration-150 focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-600';

const textoCantidad = (n: number) =>
    `${n} ${n === 1 ? 'publicación' : 'publicaciones'}`;

// Para buscar sin que importen las mayúsculas ni los acentos.
const normalizar = (texto: string) =>
    texto
        .toLowerCase()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '');

export default function Index({ categorias }: { categorias: Categoria[] }) {
    const [busqueda, setBusqueda] = useState('');
    // Modal de crear/editar: si "editando" es null, se crea una categoría nueva.
    const [mostrarFormulario, setMostrarFormulario] = useState(false);
    const [editando, setEditando] = useState<Categoria | null>(null);
    const [aEliminar, setAEliminar] = useState<Categoria | null>(null);

    const formulario = useForm({ nombre: '', descripcion: '' });
    const borrado = useForm({});

    // Son pocas y llegan todas juntas: se filtran acá, sin ir al servidor.
    const texto = normalizar(busqueda.trim());
    const visibles = categorias.filter((c) =>
        normalizar(`${c.nombre} ${c.descripcion ?? ''}`).includes(texto),
    );

    const abrirFormulario = (categoria: Categoria | null) => {
        formulario.clearErrors();
        formulario.setData({
            nombre: categoria?.nombre ?? '',
            descripcion: categoria?.descripcion ?? '',
        });
        setEditando(categoria);
        setMostrarFormulario(true);
    };

    const guardar: FormEventHandler = (e) => {
        e.preventDefault();

        const opciones = {
            preserveScroll: true,
            onSuccess: () => setMostrarFormulario(false),
        };

        if (editando) {
            formulario.put(route('categorias.update', editando.id), opciones);
        } else {
            formulario.post(route('categorias.store'), opciones);
        }
    };

    const pedirEliminar = (categoria: Categoria) => {
        const cantidad = categoria.publicaciones_count ?? 0;

        // El botón no se deshabilita: en el celu no hay mouse para ver un title,
        // así que el motivo se explica con un aviso.
        if (cantidad > 0) {
            avisar(
                'error',
                `No se puede eliminar ${categoria.nombre}: tiene ${textoCantidad(cantidad)}.`,
            );
            return;
        }
        setAEliminar(categoria);
    };

    const eliminar = () => {
        if (!aEliminar) return;

        borrado.delete(route('categorias.destroy', aEliminar.id), {
            preserveScroll: true,
            onFinish: () => setAEliminar(null),
        });
    };

    const acciones = (categoria: Categoria) => (
        <div className="flex gap-2 md:justify-end">
            <button
                type="button"
                onClick={() => abrirFormulario(categoria)}
                aria-label={`Editar ${categoria.nombre}`}
                className={`${CLASE_ACCION} text-slate-700 ring-slate-200 hover:bg-slate-50`}
            >
                <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                Editar
            </button>
            <button
                type="button"
                onClick={() => pedirEliminar(categoria)}
                aria-label={`Eliminar ${categoria.nombre}`}
                className={`${CLASE_ACCION} text-red-700 ring-red-200 hover:bg-red-50`}
            >
                <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                Eliminar
            </button>
        </div>
    );

    return (
        <AdminLayout
            titulo="Categorías"
            acciones={
                <BotonGuardar
                    type="button"
                    onClick={() => abrirFormulario(null)}
                    className="inline-flex items-center gap-1.5"
                >
                    <Plus className="h-4 w-4" aria-hidden="true" />
                    Nueva categoría
                </BotonGuardar>
            }
        >
            <div className="mx-auto max-w-7xl space-y-5">
                {categorias.length > 0 && (
                    <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                        <p
                            className="text-sm text-slate-600"
                            aria-live="polite"
                        >
                            {texto
                                ? `${visibles.length} de ${categorias.length} categorías`
                                : `${categorias.length} ${categorias.length === 1 ? 'categoría' : 'categorías'}`}
                        </p>
                        <label className="relative block sm:w-80">
                            <span className="sr-only">Buscar categorías</span>
                            <Search
                                className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400"
                                aria-hidden="true"
                            />
                            <input
                                type="search"
                                value={busqueda}
                                onChange={(e) => setBusqueda(e.target.value)}
                                placeholder="Buscar categorías"
                                className="block w-full rounded-lg border-slate-300 pl-9 text-sm shadow-sm focus:border-sky-600 focus:ring-sky-600"
                            />
                        </label>
                    </div>
                )}

                {visibles.length === 0 ? (
                    <div className="flex flex-col items-center gap-2 rounded-xl bg-white p-12 text-center shadow-sm ring-1 ring-slate-200">
                        <Tag
                            className="h-8 w-8 text-slate-300"
                            aria-hidden="true"
                        />
                        <p className="text-sm text-slate-600">
                            {texto
                                ? `No encontramos categorías con “${busqueda.trim()}”.`
                                : 'Todavía no hay categorías. Creá la primera con el botón “Nueva categoría”.'}
                        </p>
                    </div>
                ) : (
                    <>
                        {/* Celular: una tarjeta por categoría. */}
                        <ul className="space-y-3 md:hidden">
                            {visibles.map((categoria, i) => (
                                <li
                                    key={categoria.id}
                                    className="aparecer space-y-3 rounded-xl bg-white p-4 shadow-sm ring-1 ring-slate-200"
                                    style={{ '--orden': i } as CSSProperties}
                                >
                                    <div className="flex items-center gap-3">
                                        <IconoCategoria
                                            nombre={categoria.nombre}
                                        />
                                        <div className="min-w-0">
                                            <p className="break-words font-medium text-slate-900">
                                                {categoria.nombre}
                                            </p>
                                            <p className="text-xs text-slate-500">
                                                {textoCantidad(
                                                    categoria.publicaciones_count ??
                                                        0,
                                                )}
                                            </p>
                                        </div>
                                    </div>
                                    {categoria.descripcion && (
                                        <p className="break-words text-sm text-slate-600">
                                            {categoria.descripcion}
                                        </p>
                                    )}
                                    {acciones(categoria)}
                                </li>
                            ))}
                        </ul>

                        {/* Tablet y compu: tabla. */}
                        <div className="hidden overflow-x-auto rounded-xl bg-white shadow-sm ring-1 ring-slate-200 md:block">
                            <table className="min-w-full divide-y divide-slate-200 text-sm">
                                <thead className="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wider text-slate-500">
                                    <tr>
                                        <th scope="col" className="px-4 py-3">
                                            Categoría
                                        </th>
                                        <th scope="col" className="px-4 py-3">
                                            Descripción
                                        </th>
                                        <th
                                            scope="col"
                                            className="px-4 py-3 text-right"
                                        >
                                            Publicaciones
                                        </th>
                                        <th
                                            scope="col"
                                            className="px-4 py-3 text-right"
                                        >
                                            Acciones
                                        </th>
                                    </tr>
                                </thead>
                                <tbody className="divide-y divide-slate-100 text-slate-700">
                                    {visibles.map((categoria, i) => (
                                        <tr
                                            key={categoria.id}
                                            className="aparecer"
                                            style={
                                                {
                                                    '--orden': i,
                                                } as CSSProperties
                                            }
                                        >
                                            <td className="px-4 py-3">
                                                <div className="flex items-center gap-3 font-medium text-slate-900">
                                                    <IconoCategoria
                                                        nombre={
                                                            categoria.nombre
                                                        }
                                                    />
                                                    {categoria.nombre}
                                                </div>
                                            </td>
                                            <td className="px-4 py-3">
                                                {categoria.descripcion || (
                                                    <span className="text-slate-500">
                                                        Sin descripción
                                                    </span>
                                                )}
                                            </td>
                                            <td className="px-4 py-3 text-right tabular-nums">
                                                {categoria.publicaciones_count ??
                                                    0}
                                            </td>
                                            <td className="px-4 py-3">
                                                {acciones(categoria)}
                                            </td>
                                        </tr>
                                    ))}
                                </tbody>
                            </table>
                        </div>
                    </>
                )}
            </div>

            <Modal
                show={mostrarFormulario}
                onClose={() => setMostrarFormulario(false)}
                maxWidth="md"
            >
                <form onSubmit={guardar} className="space-y-4 p-6">
                    <div className="flex items-center gap-3">
                        {/* El ícono sale del nombre: se ve cambiar mientras se escribe. */}
                        <IconoCategoria nombre={formulario.data.nombre} />
                        <h2 className="font-display text-lg font-bold text-marca-tinta">
                            {editando ? 'Editar categoría' : 'Nueva categoría'}
                        </h2>
                    </div>

                    <Campo
                        id="nombre"
                        etiqueta="Nombre"
                        error={formulario.errors.nombre}
                        ayuda="El ícono se elige solo según el nombre."
                    >
                        <input
                            id="nombre"
                            value={formulario.data.nombre}
                            onChange={(e) =>
                                formulario.setData('nombre', e.target.value)
                            }
                            required
                            maxLength={255}
                            className={CLASES_CAMPO}
                        />
                    </Campo>

                    <Campo
                        id="descripcion"
                        etiqueta="Descripción (opcional)"
                        error={formulario.errors.descripcion}
                    >
                        <textarea
                            id="descripcion"
                            rows={3}
                            value={formulario.data.descripcion}
                            onChange={(e) =>
                                formulario.setData(
                                    'descripcion',
                                    e.target.value,
                                )
                            }
                            maxLength={1000}
                            className={CLASES_CAMPO}
                        />
                    </Campo>

                    <div className="flex flex-wrap justify-end gap-3 pt-2">
                        <BotonSecundario
                            onClick={() => setMostrarFormulario(false)}
                        >
                            Cancelar
                        </BotonSecundario>
                        <BotonGuardar disabled={formulario.processing}>
                            {editando ? 'Guardar cambios' : 'Crear'}
                        </BotonGuardar>
                    </div>
                </form>
            </Modal>

            <Modal
                show={aEliminar !== null}
                onClose={() => setAEliminar(null)}
                maxWidth="md"
            >
                <div className="p-6">
                    <h2 className="font-display text-lg font-bold text-marca-tinta">
                        ¿Eliminar la categoría “{aEliminar?.nombre}”?
                    </h2>
                    <p className="mt-1 text-sm text-slate-600">
                        Esta acción no se puede deshacer.
                    </p>
                    <div className="mt-6 flex flex-wrap justify-end gap-3">
                        <BotonSecundario onClick={() => setAEliminar(null)}>
                            Cancelar
                        </BotonSecundario>
                        <BotonPeligro
                            onClick={eliminar}
                            disabled={borrado.processing}
                        >
                            Eliminar
                        </BotonPeligro>
                    </div>
                </div>
            </Modal>
        </AdminLayout>
    );
}

function IconoCategoria({ nombre }: { nombre: string }) {
    const { Icono, fondo } = estiloCategoria(nombre);

    return (
        <span
            className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-gradient-to-br ${fondo}`}
        >
            <Icono className="h-5 w-5" aria-hidden="true" />
        </span>
    );
}
