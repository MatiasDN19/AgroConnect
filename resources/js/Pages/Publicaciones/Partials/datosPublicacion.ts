// Datos y validaciones del formulario de publicación (KAN-320).
// Los valores de texto van como string porque es lo que devuelven los inputs;
// Laravel los valida como numéricos/enteros del lado del servidor.
// Con archivos en "fotos", useForm manda el formulario como multipart/form-data.
export type PublicacionFormData = {
    categoria_id: string;
    titulo: string;
    descripcion: string;
    precio: string;
    unidad: string;
    stock: string;
    fotos: File[]; // fotos nuevas, ya achicadas (KAN-205)
    fotos_eliminar: number[]; // ids de fotos guardadas a quitar (solo en Edit)
};

export const CAMPOS_TEXTO = [
    'titulo',
    'categoria_id',
    'descripcion',
    'precio',
    'unidad',
    'stock',
] as const;

export type CampoTexto = (typeof CAMPOS_TEXTO)[number];
export type DatosTexto = Pick<PublicacionFormData, CampoTexto>;

// Qué se carga en cada paso. El de fotos no tiene nada obligatorio.
export const CAMPOS_POR_PASO: CampoTexto[][] = [
    ['titulo', 'categoria_id', 'descripcion'],
    [],
    ['precio', 'unidad', 'stock'],
];
export const PASO_FOTOS = 1;

export const PRECIO_MAXIMO = 9999999.99;

export function textosDistintos(a: DatosTexto, b: DatosTexto): boolean {
    return CAMPOS_TEXTO.some((campo) => a[campo] !== b[campo]);
}

// Mismas reglas que StorePublicacionRequest, para avisar antes de avanzar. El
// servidor las vuelve a validar.
export function validarCampo(campo: CampoTexto, valor: string): string | null {
    const limpio = valor.trim();

    switch (campo) {
        case 'titulo':
            return limpio ? null : 'Poné un título.';
        case 'categoria_id':
            return limpio ? null : 'Elegí una categoría.';
        case 'descripcion':
            return limpio ? null : 'Contá algo sobre el producto.';
        case 'unidad':
            return limpio ? null : 'Poné la unidad: kg, docena, cajón…';
        case 'precio':
            if (!limpio) return 'Poné el precio.';
            if (!/^\d+(\.\d{1,2})?$/.test(limpio)) {
                return 'El precio tiene que ser un número, con hasta 2 decimales.';
            }
            return Number(limpio) > PRECIO_MAXIMO
                ? 'El precio es demasiado alto.'
                : null;
        case 'stock':
            if (!limpio) return 'Poné cuánto tenés disponible.';
            return /^\d+$/.test(limpio)
                ? null
                : 'El stock tiene que ser un número entero.';
    }
}

export function validarCampos(
    data: DatosTexto,
    campos: readonly CampoTexto[],
): Partial<Record<CampoTexto, string>> {
    const errores: Partial<Record<CampoTexto, string>> = {};
    for (const campo of campos) {
        const error = validarCampo(campo, data[campo]);
        if (error) errores[campo] = error;
    }
    return errores;
}

// Primer paso que tiene un error ("fotos.0" es del de fotos), o -1.
export function pasoConError(errores: Partial<Record<string, string>>): number {
    const campos = Object.keys(errores);
    return CAMPOS_POR_PASO.findIndex((delPaso, paso) =>
        campos.some((campo) =>
            paso === PASO_FOTOS
                ? campo.startsWith('fotos')
                : (delPaso as string[]).includes(campo),
        ),
    );
}

// Lleva el foco al primer campo con error (los ids son los nombres de campo).
// Espera un momento a que se dibuje el paso.
export function enfocarPrimerError(errores: Partial<Record<string, string>>) {
    setTimeout(() => {
        const campo = CAMPOS_TEXTO.find((c) => errores[c]);
        if (campo) document.getElementById(campo)?.focus();
    }, 50);
}
