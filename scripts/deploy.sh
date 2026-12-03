#!/usr/bin/env bash
#
# Deploy de AgroConnect en el servidor de producción (KAN-362).
#
# Uso, en el servidor, como el usuario de deploy (no como root):
#
#     cd /var/www/agroconnect && bash scripts/deploy.sh
#
# Qué hace, en orden:
#   1. Chequea que el servidor esté en main y sin cambios hechos a mano.
#   2. Baja lo nuevo de main (si no hay nada nuevo, termina ahí).
#   3. Instala dependencias (PHP sin las de desarrollo) y arma el frontend.
#      Hasta acá la web sigue andando con la versión anterior.
#   4. Backup de la base y de las fotos, por si una migración sale mal.
#   5. Modo mantenimiento SOLO para migrar y regenerar la caché.
#   6. Vuelve a abrir la web y reinicia el worker de la cola.
#
# Si algo falla, el script se frena ahí. Si falla con la web en mantenimiento,
# la deja así a propósito (para no mostrar una app a medio migrar) y explica
# cómo volver a abrirla.

# Todo va adentro de una función que se llama recién al final del archivo:
# bash lee el archivo de a partes mientras lo ejecuta, y "git pull" puede
# reemplazar este mismo script en el medio. Así bash ya lo leyó entero.
main() {
    set -euo pipefail

    local dir_app
    dir_app="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    cd "$dir_app"

    paso "Chequeos previos"

    if [ "$(id -u)" -eq 0 ]; then
        error "No lo corras como root: usá tu usuario (por ejemplo, matias). Los archivos tienen que quedar a su nombre."
    fi

    local rama
    rama="$(git rev-parse --abbrev-ref HEAD)"
    if [ "$rama" != "main" ]; then
        error "El servidor está en la rama '$rama'. Producción tiene que estar en main."
    fi

    if [ -n "$(git status --porcelain)" ]; then
        git status --short
        error "Hay archivos modificados a mano en el servidor (arriba). Los cambios se hacen en el repo, no acá."
    fi

    # Pide la contraseña de sudo ahora, al principio, y no a mitad del deploy
    # (la necesita el backup).
    sudo -v

    local antes
    antes="$(git rev-parse --short HEAD)"

    paso "Bajando lo nuevo de main"
    git fetch --quiet origin main
    if [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ]; then
        echo "No hay cambios nuevos: el servidor ya está en $antes."
        exit 0
    fi
    git log --oneline HEAD..origin/main
    git pull --ff-only --quiet origin main

    paso "Dependencias de PHP (sin las de desarrollo)"
    composer install --no-dev --optimize-autoloader --no-interaction

    paso "Frontend (npm ci + build)"
    npm ci --no-audit --no-fund
    npm run build

    paso "Backup antes de migrar"
    sudo /usr/local/bin/agroconnect-backup

    paso "Modo mantenimiento, migraciones y caché"
    php artisan down --retry=30
    trap 'avisar_mantenimiento' ERR
    php artisan migrate --force
    php artisan optimize
    trap - ERR
    php artisan up

    paso "Reiniciando el worker de la cola"
    php artisan queue:restart

    local despues
    despues="$(git rev-parse --short HEAD)"
    paso "Listo: $antes -> $despues"
    git log --oneline -1
}

paso() {
    printf '\n\033[1;34m==> %s\033[0m\n' "$*"
}

error() {
    printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2
    exit 1
}

avisar_mantenimiento() {
    printf '\n\033[1;31m%s\033[0m\n' \
        "Algo falló con la web en MODO MANTENIMIENTO (los visitantes ven 'Volvemos en un momento')." \
        "Revisá el error de arriba y storage/logs/. Si hace falta, el backup de recién está en /var/backups/agroconnect." \
        "Para volver a abrir la web: php artisan up" >&2
}

main "$@"
