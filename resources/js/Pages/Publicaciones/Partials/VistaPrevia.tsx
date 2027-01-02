import PublicacionCard from '@/Components/PublicacionCard';
import { Categoria, PageProps, PublicacionFoto, User } from '@/types';
import { usePage } from '@inertiajs/react';
import { useEffect, useMemo } from 'react';
import { PublicacionFormData } from './datosPublicacion';

// Cómo va a quedar la tarjeta en el marketplace, en vivo (KAN-320).
export default function VistaPrevia({
    data,
    categorias,
    fotosExistentes = [],
    productor,
}: {
    data: PublicacionFormData;
    categorias: Pick<Categoria, 'id' | 'nombre'>[];
    fotosExistentes?: PublicacionFoto[];
    // Solo si edita un admin: la publicación es de otra persona.
    productor?: Pick<User, 'id' | 'name' | 'socio_validado'>;
}) {
    const { auth } = usePage<PageProps>().props;

    // Portada: la primera de las que ya estaban; si no queda ninguna, la primera
    // nueva (mismo criterio que CampoFotos).
    const guardada = fotosExistentes.find(
        (foto) => !data.fotos_eliminar.includes(foto.id),
    )?.url;
    const archivo = data.fotos[0];
    const nueva = useMemo(
        () => (archivo ? URL.createObjectURL(archivo) : undefined),
        [archivo],
    );
    useEffect(
        () => () => {
            if (nueva) URL.revokeObjectURL(nueva);
        },
        [nueva],
    );
    const portada = guardada ?? nueva;

    return (
        <section aria-labelledby="titulo-vista-previa" className="space-y-3">
            <div>
                <h2
                    id="titulo-vista-previa"
                    className="font-display text-lg font-bold text-marca-tinta"
                >
                    Vista previa
                </h2>
                <p className="text-sm text-slate-600">
                    Así la van a ver en el marketplace.
                </p>
            </div>
            <div className="pointer-events-none max-w-xs">
                <PublicacionCard
                    muestra
                    publicacion={{
                        id: 0,
                        titulo:
                            data.titulo.trim() || 'Título de tu publicación',
                        precio: data.precio || '0',
                        unidad: data.unidad.trim() || 'unidad',
                        categoria: {
                            id: 0,
                            nombre:
                                categorias.find(
                                    (c) => String(c.id) === data.categoria_id,
                                )?.nombre ?? 'Categoría',
                        },
                        usuario: productor ?? auth.user,
                        fotos: portada ? [{ url: portada }] : [],
                    }}
                />
            </div>
        </section>
    );
}
