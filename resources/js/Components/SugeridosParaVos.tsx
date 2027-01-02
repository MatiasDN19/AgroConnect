import FilaPublicaciones from '@/Components/FilaPublicaciones';
import { PublicacionResumen } from '@/Components/PublicacionCard';
import { Sparkles } from 'lucide-react';
import { useEffect, useState } from 'react';

// "Sugeridos para vos" (KAN-170): fila de publicaciones que se desliza de costado.
// GET /publicaciones/sugeridas (KAN-164) devuelve hasta 10 publicaciones activas de
// las categorías que el usuario favoriteó o reseñó, con los socios del Consorcio
// primero; sin historial, las más recientes. Nunca las del propio usuario.
// Componente aparte para poder reubicarlo en el inicio del marketplace (KAN-211).
export default function SugeridosParaVos() {
    const [sugeridas, setSugeridas] = useState<PublicacionResumen[]>([]);

    useEffect(() => {
        const controlador = new AbortController();

        fetch(route('publicaciones.sugeridas'), {
            headers: { Accept: 'application/json' },
            signal: controlador.signal,
        })
            .then((respuesta) => (respuesta.ok ? respuesta.json() : null))
            .then((datos: { data: PublicacionResumen[] } | null) =>
                setSugeridas(datos?.data ?? []),
            )
            // Es un extra del listado: si falla, la sección simplemente no aparece.
            .catch(() => {});

        return () => controlador.abort();
    }, []);

    return (
        <FilaPublicaciones
            id="titulo-sugeridos"
            titulo={
                <>
                    <Sparkles
                        className="h-5 w-5 text-marca-ambar"
                        aria-hidden="true"
                    />
                    Sugeridos para vos
                </>
            }
            bajada="Elegidas a partir de lo que te interesa."
            publicaciones={sugeridas}
        />
    );
}
