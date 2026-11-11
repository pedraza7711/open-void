#!/usr/bin/env bash
# COPIAS AUTOMATICAS DE LA PARTIDA (VPS). Lo lanza el temporizador
# naves-copias.timer cada hora.
#
#   copias_partida.sh            copia "ligera": todo data/ menos los .mp3
#                                (las voces de radio, IA y torre son cache:
#                                ~200 MB que se pueden regenerar con F5).
#                                Pesa unos cientos de KB.
#   copias_partida.sh completa   todo data/, con los .mp3 (los domingos).
#
# Cada copia se guarda en /opt/naves/copias/partida/ y se sube a R2 (cubo
# privado, aparte del de descargas) si existe /etc/naves/r2_copias.conf:
#   R2_CUENTA=...  R2_ID=...  R2_SECRETO=...  R2_CUBO=openvoid-copias
#
# Se guardan:  en el VPS, las ultimas 48 ligeras y 2 completas.
#              en R2, ligeras de 48 h, diarias (la de las 04:00) de 60 dias
#              y completas de 5 semanas.
#
# Los guardados del servidor usan escribir-a-.tmp + rename, asi que cada
# archivo de la copia esta entero aunque el servidor este guardando a la vez.
set -euo pipefail

DATA=/opt/naves/server/data
LOCAL=/opt/naves/copias/partida
CONF=/etc/naves/r2_copias.conf
TIPO="${1:-ligera}"
FECHA=$(date -u +%Y%m%d_%H%M)
HORA=$(date -u +%H)

mkdir -p "$LOCAL"
NOMBRE="partida_${TIPO}_${FECHA}.tgz"
DESTINO="$LOCAL/$NOMBRE"

# tar sale con 1 si un archivo cambio mientras lo leia (la radio va dejando
# voces nuevas): la copia vale igual. Solo 2 o mas es un error de verdad.
EMPAQUETA() { tar -czf "$DESTINO.tmp" --warning=no-file-changed --exclude='*.tmp' "$@" -C /opt/naves/server data || [[ $? -eq 1 ]]; }
if [[ "$TIPO" == completa ]]; then
    EMPAQUETA
else
    EMPAQUETA --exclude='*.mp3' --exclude='*.wav' --exclude='*.ogg'
fi
# Comprueba que el tar se lee entero y que lleva el archivo de los pilotos.
# (grep -c lee hasta el final: con -q cortaria el tubo y pipefail daria error.)
tar -tzf "$DESTINO.tmp" | grep -c 'data/players.json$' >/dev/null || { echo "copia rota: falta players.json"; rm -f "$DESTINO.tmp"; exit 1; }
mv "$DESTINO.tmp" "$DESTINO"
echo "copia $NOMBRE ($(du -h "$DESTINO" | cut -f1))"

# Limpieza local.
ls -1t "$LOCAL"/partida_ligera_*.tgz 2>/dev/null | tail -n +49 | xargs -r rm -f || true
ls -1t "$LOCAL"/partida_completa_*.tgz 2>/dev/null | tail -n +3 | xargs -r rm -f || true

# Fuera de la maquina: R2.
if [[ ! -f "$CONF" ]]; then
    echo "sin $CONF: solo copia local"
    exit 0
fi
# shellcheck disable=SC1090
source "$CONF"
export RCLONE_CONFIG_R2_TYPE=s3
export RCLONE_CONFIG_R2_PROVIDER=Cloudflare
export RCLONE_CONFIG_R2_ACCESS_KEY_ID="$R2_ID"
export RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$R2_SECRETO"
export RCLONE_CONFIG_R2_ENDPOINT="https://${R2_CUENTA}.r2.cloudflarestorage.com"
export RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true
R="r2:${R2_CUBO}"

if [[ "$TIPO" == completa ]]; then
    rclone copyto "$DESTINO" "$R/completa/$NOMBRE"
    rclone delete --min-age 35d "$R/completa/"
else
    rclone copyto "$DESTINO" "$R/hora/$NOMBRE"
    rclone delete --min-age 48h "$R/hora/"
    if [[ "$HORA" == 04 ]]; then
        rclone copyto "$DESTINO" "$R/dia/$NOMBRE"
        rclone delete --min-age 60d "$R/dia/"
    fi
fi
echo "subida a R2 ($R2_CUBO)"
