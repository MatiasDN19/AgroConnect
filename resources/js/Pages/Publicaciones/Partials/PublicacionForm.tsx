import Desplegable, { opcionesCategorias } from '@/Components/Desplegable';
import { Campo, clasesCampo } from '@/Components/Formulario';
import { Categoria, LimitesFotos, PublicacionFoto } from '@/types';
import { UNIDADES_SUGERIDAS } from '@/utils/unidades';
import CampoFotos from './CampoFotos';
import { PRECIO_MAXIMO, PublicacionFormData } from './datosPublicacion';
import ReferenciaDePrecio from './ReferenciaDePrecio';
import usePrecioSugerido from './usePrecioSugerido';

// Campos del formulario de publicación, en tres grupos (KAN-320): Create los
// muestra de a uno por paso y Edit, todos juntos.
export type PropsCampos = {
    data: PublicacionFormData;
    cambiar: <K extends keyof PublicacionFormData>(
        campo: K,
        valor: PublicacionFormData[K],
    ) => void;
    // Record<string, ...> porque los errores de cada foto llegan como "fotos.0", "fotos.1"...
    errors: Partial<Record<string, string>>;
};

type CategoriaCorta = Pick<Categoria, 'id' | 'nombre'>;

// Borde rojo y mensaje asociado para lectores de pantalla.
const conError = (id: string, error?: string) => ({
    className: clasesCampo(error ? 'error' : null),
    'aria-invalid': error ? true : undefined,
    'aria-describedby': error ? `${id}-error` : undefined,
});

export function SinCategorias() {
    return (
        <p className="text-sm text-slate-600">
            Todavía no hay categorías cargadas, así que no se puede publicar.
            Pedile a un administrador que cree al menos una.
        </p>
    );
}

export function CamposProducto({
    data,
    cambiar,
    errors,
    categorias,
}: PropsCampos & { categorias: CategoriaCorta[] }) {
    return (
        <>
            <Campo id="titulo" etiqueta="Título" error={errors.titulo}>
                <input
                    id="titulo"
                    type="text"
                    value={data.titulo}
                    onChange={(e) => cambiar('titulo', e.target.value)}
                    placeholder="Ej: Tomate perita de estación"
                    maxLength={255}
                    required
                    {...conError('titulo', errors.titulo)}
                />
            </Campo>

            <Campo
                id="categoria_id"
                etiqueta="Categoría"
                error={errors.categoria_id}
            >
                <Desplegable
                    id="categoria_id"
                    etiqueta="Categoría"
                    className="mt-1"
                    valor={data.categoria_id}
                    onChange={(v) => cambiar('categoria_id', v)}
                    opciones={opcionesCategorias(categorias)}
                    placeholder="Elegí una categoría"
                    invalido={Boolean(errors.categoria_id)}
                />
            </Campo>

            <Campo
                id="descripcion"
                etiqueta="Descripción"
                error={errors.descripcion}
            >
                <textarea
                    id="descripcion"
                    rows={5}
                    value={data.descripcion}
                    onChange={(e) => cambiar('descripcion', e.target.value)}
                    placeholder="Contá cómo es el producto, cómo se produce, cómo se entrega…"
                    maxLength={5000}
                    required
                    {...conError('descripcion', errors.descripcion)}
                />
            </Campo>
        </>
    );
}

export function CamposFotos({
    data,
    cambiar,
    errors,
    limitesFotos,
    fotosExistentes = [],
}: PropsCampos & {
    // Configurables desde el panel admin (KAN-225); los manda el backend.
    limitesFotos: LimitesFotos;
    fotosExistentes?: PublicacionFoto[];
}) {
    return (
        <CampoFotos
            existentes={fotosExistentes}
            eliminar={data.fotos_eliminar}
            onEliminarChange={(ids) => cambiar('fotos_eliminar', ids)}
            nuevas={data.fotos}
            onNuevasChange={(archivos) => cambiar('fotos', archivos)}
            // "fotos" (cantidad total) y "fotos.N" (tamaño o formato de cada una)
            errores={Object.entries(errors)
                .filter(([campo]) => campo.startsWith('fotos'))
                .map(([, mensaje]) => mensaje as string)}
            maximo={limitesFotos.maximo}
            tamanoMaxKb={limitesFotos.tamano_max_kb}
        />
    );
}

export function CamposPrecio({
    data,
    cambiar,
    errors,
    categorias,
}: PropsCampos & { categorias: CategoriaCorta[] }) {
    const precios = usePrecioSugerido(
        data.categoria_id,
        data.unidad,
        data.titulo,
    );

    return (
        <>
            <div className="grid gap-4 sm:grid-cols-3">
                <Campo
                    id="precio"
                    etiqueta="Precio ($)"
                    error={errors.precio}
                    ayuda={
                        data.categoria_id && !data.unidad.trim()
                            ? 'Completá la unidad para ver precios de referencia.'
                            : undefined
                    }
                >
                    <input
                        id="precio"
                        type="number"
                        inputMode="decimal"
                        min="0"
                        max={PRECIO_MAXIMO}
                        step="0.01"
                        value={data.precio}
                        onChange={(e) => cambiar('precio', e.target.value)}
                        required
                        {...conError('precio', errors.precio)}
                    />
                </Campo>

                <Campo id="unidad" etiqueta="Unidad" error={errors.unidad}>
                    <input
                        id="unidad"
                        type="text"
                        list="unidades-sugeridas"
                        value={data.unidad}
                        onChange={(e) => cambiar('unidad', e.target.value)}
                        placeholder="Ej: kg"
                        maxLength={50}
                        required
                        {...conError('unidad', errors.unidad)}
                    />
                    <datalist id="unidades-sugeridas">
                        {UNIDADES_SUGERIDAS.map((unidad) => (
                            <option key={unidad} value={unidad} />
                        ))}
                    </datalist>
                </Campo>

                <Campo
                    id="stock"
                    etiqueta="Stock disponible"
                    error={errors.stock}
                >
                    <input
                        id="stock"
                        type="number"
                        inputMode="numeric"
                        min="0"
                        step="1"
                        value={data.stock}
                        onChange={(e) => cambiar('stock', e.target.value)}
                        required
                        {...conError('stock', errors.stock)}
                    />
                </Campo>
            </div>

            {/* Precio de referencia del Consorcio y rango del marketplace (KAN-340). */}
            <ReferenciaDePrecio
                precios={precios}
                unidad={data.unidad}
                precio={data.precio}
                nombreCategoria={
                    categorias.find((c) => String(c.id) === data.categoria_id)
                        ?.nombre
                }
            />
        </>
    );
}
