import AvisoAlSalir from '@/Components/AvisoAlSalir';
import { Bloque, BotonGuardar } from '@/Components/Formulario';
import AuthenticatedLayout from '@/Layouts/AuthenticatedLayout';
import {
    Categoria,
    LimitesFotos,
    PageProps,
    Publicacion,
    PublicacionFoto,
    User,
} from '@/types';
import { Head, Link, useForm } from '@inertiajs/react';
import { Camera, Package, Tag } from 'lucide-react';
import { FormEventHandler, useState } from 'react';
import {
    CAMPOS_TEXTO,
    enfocarPrimerError,
    PublicacionFormData,
    textosDistintos,
    validarCampos,
} from './Partials/datosPublicacion';
import {
    CamposFotos,
    CamposPrecio,
    CamposProducto,
    SinCategorias,
} from './Partials/PublicacionForm';
import VistaPrevia from './Partials/VistaPrevia';

// Mismos campos que al publicar, pero todos en una página (KAN-320).
export default function Edit({
    publicacion,
    categorias,
    limites_fotos,
}: PageProps<{
    publicacion: Pick<
        Publicacion,
        | 'id'
        | 'categoria_id'
        | 'titulo'
        | 'descripcion'
        | 'precio'
        | 'unidad'
        | 'stock'
    > & {
        fotos: PublicacionFoto[];
        usuario: Pick<User, 'id' | 'name' | 'socio_validado'>;
    };
    categorias: Pick<Categoria, 'id' | 'nombre'>[];
    limites_fotos: LimitesFotos;
}>) {
    // Precargamos con los datos actuales. Los números se pasan a string
    // porque el formulario trabaja todo como texto (lo que dan los inputs).
    const [original] = useState(() => ({
        categoria_id: String(publicacion.categoria_id),
        titulo: publicacion.titulo,
        descripcion: publicacion.descripcion,
        precio: String(publicacion.precio),
        unidad: publicacion.unidad,
        stock: String(publicacion.stock),
    }));
    const { data, setData, post, processing, errors, setError, clearErrors } =
        useForm<PublicacionFormData & { _method: 'put' }>({
            ...original,
            fotos: [],
            fotos_eliminar: [],
            // Un PUT con archivos no le llega bien a PHP: se manda POST y Laravel
            // lo toma como PUT gracias a _method ("method spoofing").
            _method: 'put',
        });

    const hayCambios =
        textosDistintos(data, original) ||
        data.fotos.length > 0 ||
        data.fotos_eliminar.length > 0;

    const submit: FormEventHandler = (e) => {
        e.preventDefault();

        const errores = validarCampos(data, CAMPOS_TEXTO);
        if (Object.keys(errores).length > 0) {
            setError(errores as Record<keyof PublicacionFormData, string>);
            enfocarPrimerError(errores);
            return;
        }

        post(route('publicaciones.update', publicacion.id), {
            forceFormData: true,
            onError: enfocarPrimerError,
        });
    };

    const campos = {
        data,
        errors,
        cambiar: <K extends keyof PublicacionFormData>(
            campo: K,
            valor: PublicacionFormData[K],
        ) => {
            setData((previo) => ({ ...previo, [campo]: valor }));
            const resueltos = Object.keys(errors).filter((e) =>
                e.startsWith(campo),
            );
            if (resueltos.length > 0) {
                clearErrors(...(resueltos as (keyof PublicacionFormData)[]));
            }
        },
    };

    return (
        <AuthenticatedLayout>
            <Head title={`Editar: ${publicacion.titulo}`} />

            <div className="mx-auto max-w-6xl space-y-6 px-4 py-8 sm:px-6 lg:px-8">
                <h1 className="font-display text-2xl font-extrabold text-marca-tinta sm:text-3xl">
                    Editar publicación
                </h1>

                {categorias.length === 0 ? (
                    <SinCategorias />
                ) : (
                    <div className="grid items-start gap-8 lg:grid-cols-[minmax(0,1fr),20rem]">
                        <form
                            onSubmit={submit}
                            noValidate
                            className="min-w-0 space-y-5"
                        >
                            <Bloque
                                Icono={Package}
                                titulo="Qué vendés"
                                descripcion="Contá qué es, para que lo encuentren."
                            >
                                <CamposProducto
                                    {...campos}
                                    categorias={categorias}
                                />
                            </Bloque>
                            <Bloque
                                Icono={Camera}
                                titulo="Fotos"
                                descripcion="Son opcionales, pero ayudan a vender."
                            >
                                <CamposFotos
                                    {...campos}
                                    limitesFotos={limites_fotos}
                                    fotosExistentes={publicacion.fotos}
                                />
                            </Bloque>
                            <Bloque
                                Icono={Tag}
                                titulo="Precio y stock"
                                descripcion="Lo podés cambiar cuando quieras."
                            >
                                <CamposPrecio
                                    {...campos}
                                    categorias={categorias}
                                />
                            </Bloque>

                            <div className="flex items-center justify-end gap-3">
                                <Link
                                    href={route(
                                        'publicaciones.show',
                                        publicacion.id,
                                    )}
                                    className="rounded-lg px-4 py-2.5 text-sm font-semibold text-slate-700 hover:bg-slate-200/60 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                                >
                                    Cancelar
                                </Link>
                                <BotonGuardar disabled={processing}>
                                    {processing
                                        ? 'Guardando…'
                                        : 'Guardar cambios'}
                                </BotonGuardar>
                            </div>
                        </form>

                        <aside className="lg:sticky lg:top-24">
                            <VistaPrevia
                                data={data}
                                categorias={categorias}
                                fotosExistentes={publicacion.fotos}
                                productor={publicacion.usuario}
                            />
                        </aside>
                    </div>
                )}
            </div>

            <AvisoAlSalir
                activo={hayCambios}
                titulo="¿Salir sin guardar?"
                texto="Los cambios que hiciste en esta publicación se van a perder."
            />
        </AuthenticatedLayout>
    );
}
