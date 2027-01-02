import { CAMPOS_TEXTO, DatosTexto } from './datosPublicacion';

// Borrador de la publicación que se está cargando (KAN-320). Vive solo en este
// navegador y separado por cuenta. Las fotos no se guardan: pesan demasiado para
// localStorage. Puede fallar (modo privado, sin espacio): se sigue sin borrador.

const DIAS = 7;
const clave = (usuarioId: number) => `borrador-publicacion-${usuarioId}`;

export type Borrador = {
    datos: DatosTexto;
    paso: number;
    guardado: number; // Date.now()
};

export function leerBorrador(usuarioId: number): Borrador | null {
    try {
        const texto = localStorage.getItem(clave(usuarioId));
        if (!texto) return null;

        const borrador = JSON.parse(texto) as Borrador;
        const sirve =
            Date.now() - borrador.guardado < DIAS * 24 * 60 * 60 * 1000 &&
            CAMPOS_TEXTO.every((c) => typeof borrador.datos[c] === 'string');
        if (sirve) return borrador;
    } catch {
        // Ilegible: se borra abajo.
    }
    borrarBorrador(usuarioId);
    return null;
}

export function guardarBorrador(
    usuarioId: number,
    datos: DatosTexto,
    paso: number,
) {
    // Solo los textos: "datos" puede traer también las fotos.
    const textos = Object.fromEntries(
        CAMPOS_TEXTO.map((campo) => [campo, datos[campo]]),
    );
    try {
        localStorage.setItem(
            clave(usuarioId),
            JSON.stringify({ datos: textos, paso, guardado: Date.now() }),
        );
    } catch {
        // Sin almacenamiento: queda el aviso al salir.
    }
}

export function borrarBorrador(usuarioId: number) {
    try {
        localStorage.removeItem(clave(usuarioId));
    } catch {
        // Nada que borrar.
    }
}
