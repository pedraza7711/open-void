#!/usr/bin/env bash
# Prepara una maquina Ubuntu 22.04/24.04 (LightNode, Oracle, cualquier VPS;
# ARM o x86) para el servidor del juego. Se ejecuta UNA vez, en la maquina,
# como root o como un usuario con sudo:
#
#   bash instalar_servidor.sh                 (sin tunel todavia)
#   bash instalar_servidor.sh <TOKEN>         (con el token del tunel de Cloudflare)
#
# Deja:
#   - Node.js 24 (el mismo que en casa),
#   - el usuario `naves`, sin privilegios ni contraseña, que es quien corre el juego,
#   - el servidor en /opt/naves/server, como servicio `naves` que arranca solo,
#     escuchando SOLO en 127.0.0.1:8080 (desde fuera no se llega),
#   - el cortafuegos (ufw) cerrando todo menos el SSH,
#   - cloudflared como servicio, si se le da el token.
# Se puede repetir sin romper nada.
set -euo pipefail

TOKEN="${1:-}"
DIR=/opt/naves
S=""
[[ $EUID -ne 0 ]] && S="sudo"

echo "== Paquetes del sistema"
$S apt-get update -y
$S apt-get install -y curl ca-certificates gnupg tar ufw

if ! command -v node >/dev/null || [[ "$(node -v)" != v24* ]]; then
    echo "== Node.js 24"
    curl -fsSL https://deb.nodesource.com/setup_24.x | $S bash -
    $S apt-get install -y nodejs
fi
node -v

if ! command -v cloudflared >/dev/null; then
    echo "== cloudflared"
    $S mkdir -p --mode=0755 /usr/share/keyrings
    curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | $S tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
    echo "deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main" \
        | $S tee /etc/apt/sources.list.d/cloudflared.list
    $S apt-get update -y
    $S apt-get install -y cloudflared
fi

echo "== Usuario naves"
id naves >/dev/null 2>&1 || $S useradd --system --create-home --shell /usr/sbin/nologin naves

echo "== Carpeta del juego ($DIR)"
$S mkdir -p "$DIR/server" "$DIR/copias"
$S chown -R naves:naves "$DIR"

echo "== Servicio naves"
$S cp "$(dirname "$0")/naves.service" /etc/systemd/system/naves.service
$S systemctl daemon-reload
$S systemctl enable naves

echo "== Cortafuegos: solo SSH"
# El juego entra por el tunel (conexion de SALIDA): no necesita ningun puerto.
$S ufw allow OpenSSH
$S ufw default deny incoming
$S ufw default allow outgoing
$S ufw --force enable

if [[ -n "$TOKEN" ]]; then
    echo "== Tunel de Cloudflare"
    $S cloudflared service install "$TOKEN" || echo "(cloudflared ya estaba instalado como servicio)"
fi

echo
echo "Listo. Falta subir el servidor desde casa (despliegue/subir_servidor.ps1)."
echo "Despues: systemctl start naves   y   journalctl -u naves -f   para ver el log."
