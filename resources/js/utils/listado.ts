import { irAlAncla } from '@/utils/scroll';
import { router } from '@inertiajs/react';

// id de la sección con los resultados en Publicaciones/Index.
export const ANCLA_CATALOGO = 'catalogo';

// Cambia los filtros del listado de publicaciones (KAN-211) sin perder los demás:
// toma lo que ya está en la URL (q, categoria_id, lat/lng...), aplica los cambios
// (null o '' borra el parámetro) y vuelve a la página 1, porque con otro filtro u
// orden la página en la que estabas deja de tener sentido.
// bajarAResultados: el catálogo está debajo del Plan Nutrir, los sugeridos y los
// banners. Al buscar o elegir una categoría hay que bajar, si no parece que no
// pasó nada. Al quitar un filtro o cambiar el orden no hace falta: ya estás ahí.
export function irAlListado(
    cambios: Record<string, string | number | null | undefined>,
    opciones: { onFinish?: () => void; bajarAResultados?: boolean } = {},
) {
    const parametros: Record<string, string | number> = Object.fromEntries(
        new URLSearchParams(window.location.search),
    );
    delete parametros.page;

    for (const [clave, valor] of Object.entries(cambios)) {
        if (valor === null || valor === undefined || valor === '') {
            delete parametros[clave];
        } else {
            parametros[clave] = valor;
        }
    }

    router.get(route('publicaciones.index'), parametros, {
        preserveState: true,
        preserveScroll: true,
        onSuccess: () => {
            if (opciones.bajarAResultados) irAlAncla(ANCLA_CATALOGO);
        },
        onFinish: opciones.onFinish,
    });
}
