#!/usr/bin/env bash
#
# Copia los backups de AgroConnect a Google Drive, cifrados (KAN-362).
#
# En el servidor se instala como /usr/local/bin/agroconnect-subir-backups y lo
# corre cron, como root, a las 3:45 (el backup se genera a las 3:30). Para
# instalarlo o actualizarlo:
#
#     sudo install -m 755 subir-backups.sh /usr/local/bin/agroconnect-subir-backups
#
# Qué hace, en orden:
#   1. Chequea que haya un backup de la base y otro de las fotos de las últimas
#      26 horas, y que no estén dañados.
#   2. Sube a Drive lo que falte. rclone cifra antes de subir.
#   3. Borra de Drive las copias de más de 14 días, sin pasar por la papelera
#      (que las guardaría más tiempo). Es el plazo que prometen los términos
#      (punto 5.2.1) y la página de eliminar cuenta: si cambia, cambiarlo ahí.
#
# Si el backup diario deja de generarse, se frena en el paso 1 y no borra nada:
# si no, a los 14 días habría vaciado Drive sin que nadie se entere.
#
# Necesita un remoto de rclone de tipo "crypt" llamado "agroconnect-cifrado".
# Las claves viven en la configuración de rclone del servidor, nunca en el repo.

set -euo pipefail

ORIGEN="${ORIGEN:-/var/backups/agroconnect}"
REMOTO="${REMOTO:-agroconnect-cifrado}"
DIAS_EN_DRIVE="${DIAS_EN_DRIVE:-14}"

error() {
    printf '%s ERROR: %s\n' "$(date '+%F %T')" "$*" >&2
    exit 1
}

command -v rclone >/dev/null || error "Falta instalar rclone."
[ -d "$ORIGEN" ] || error "No existe la carpeta de backups $ORIGEN."

# Tiene que ser "crypt": con otro tipo, los datos se subirían sin cifrar.
rclone config show "$REMOTO" | grep -Eq '^type *= *crypt$' \
    || error "El remoto '$REMOTO' no existe o no es de tipo crypt."

# Se chequean por separado: si falla la base, las fotos pueden salir igual.
for tipo in db fotos; do
    reciente="$(find "$ORIGEN" -type f -name "$tipo-*.gz" -mmin -1560 | sort | tail -n 1)"
    [ -n "$reciente" ] || error "No hay backup de '$tipo' de las últimas 26 horas en $ORIGEN. No se sube ni se borra nada."
    gzip -t "$reciente" || error "El backup $reciente está dañado. No se sube ni se borra nada."
done

echo "Subiendo backups a Drive..."
rclone copy "$ORIGEN" "$REMOTO:"

echo "Borrando de Drive las copias de más de $DIAS_EN_DRIVE días..."
rclone delete "$REMOTO:" --min-age "${DIAS_EN_DRIVE}d" --drive-use-trash=false

echo "$(date '+%F %T') subida a Drive OK"
