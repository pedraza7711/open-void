# Sube el servidor del juego al VPS (LightNode, Oracle...) y lo reinicia.
#
#   powershell -File despliegue\subir_servidor.ps1 -Maquina root@1.2.3.4 -Llave C:\Users\pedra\.ssh\lightnode
#
# Por defecto sube SOLO el codigo (server/ sin node_modules, tests, data ni
# los paquetes de la beta, y admin/, el mando de eventos): la partida que hay
# en la nube no se toca.
#
#   -Instalar          la primera vez: sube despliegue/ y ejecuta instalar_servidor.sh
#   -Token <token>     con -Instalar: el token del tunel de Cloudflare
#   -Datos             sube TAMBIEN server/data y PISA la partida de la nube
#                      (antes guarda una copia alli, en /opt/naves/copias/)
#   -Actualizaciones   sube tambien la beta (server/actualizaciones/publicado). Si
#                      existe C:\Users\pedra\.ssh\r2_openvoid.json, los .pck van a
#                      Cloudflare R2 (r2\subir_r2.js) y al VPS solo el manifest.
#
# Usa el ssh/scp que trae Windows. La maquina se puede guardar en
# despliegue\maquina.txt (una linea: root@IP) y la llave en despliegue\llave.txt.

param(
    [string]$Maquina = "",
    [string]$Llave = "",
    [switch]$Instalar,
    [string]$Token = "",
    [switch]$Datos,
    [switch]$Actualizaciones
)

$ErrorActionPreference = "Stop"
$aqui = $PSScriptRoot
$raiz = Split-Path -Parent $aqui
$server = Join-Path $raiz "server"

if (-not $Maquina -and (Test-Path "$aqui\maquina.txt")) { $Maquina = (Get-Content "$aqui\maquina.txt" -TotalCount 1).Trim() }
if (-not $Llave -and (Test-Path "$aqui\llave.txt")) { $Llave = (Get-Content "$aqui\llave.txt" -TotalCount 1).Trim() }
if (-not $Maquina) { throw "Falta -Maquina root@IP (o despliegue\maquina.txt)" }
$opts = @("-o", "StrictHostKeyChecking=accept-new")
if ($Llave) { $opts += @("-i", $Llave) }

function Remoto([string]$cmd) {
    & ssh @opts $Maquina $cmd
    if ($LASTEXITCODE -ne 0) { throw "Fallo en la maquina: $cmd" }
}
function Sube([string]$local, [string]$destino) {
    & scp @opts $local "${Maquina}:$destino"
    if ($LASTEXITCODE -ne 0) { throw "No se pudo subir $local" }
}

if ($Instalar) {
    Write-Host "== Instalando en $Maquina"
    Remoto "mkdir -p ~/despliegue"
    Sube "$aqui\instalar_servidor.sh" "~/despliegue/"
    Sube "$aqui\naves.service" "~/despliegue/"
    Remoto "sed -i 's/\r$//' ~/despliegue/instalar_servidor.sh ~/despliegue/naves.service && bash ~/despliegue/instalar_servidor.sh $Token"
}

# El paquete. tar viene con Windows 10/11.
$tgz = Join-Path $env:TEMP "naves_servidor.tgz"
$fuera = @("--exclude=./node_modules", "--exclude=./tests", "--exclude=./actualizaciones/publicado")
if (-not $Datos) { $fuera += "--exclude=./data" }
Write-Host "== Empaquetando server/"
& tar -czf $tgz @fuera -C $server .
if ($LASTEXITCODE -ne 0) { throw "tar fallo" }
Write-Host ("   {0:N1} MB" -f ((Get-Item $tgz).Length / 1MB))
Sube $tgz "/tmp/naves_servidor.tgz"

# El mando de eventos (admin/) va siempre con el servidor: usa sus archivos
# (buzon.js, eventos.js, ajustes...) y no debe quedarse de otra version.
$tgzAdmin = Join-Path $env:TEMP "naves_admin.tgz"
& tar -czf $tgzAdmin "--exclude=./node_modules" "--exclude=./tests" -C (Join-Path $raiz "admin") .
if ($LASTEXITCODE -ne 0) { throw "tar del admin fallo" }
Sube $tgzAdmin "/tmp/naves_admin.tgz"
Sube "$aqui\naves-admin.service" "/tmp/naves-admin.service"

if ($Actualizaciones) {
    $pub = Join-Path $server "actualizaciones\publicado"
    $tgzPub = Join-Path $env:TEMP "naves_publicado.tgz"
    # Con llaves de R2, los .pck van a R2 (despliegue\r2\subir_r2.js reescribe
    # el manifest con sus enlaces) y al VPS solo sube el manifest y la huella.
    $llavesR2 = if ($env:NAVES_R2) { $env:NAVES_R2 } else { Join-Path $env:USERPROFILE ".ssh\r2_openvoid.json" }
    $sinPck = @()
    if (Test-Path $llavesR2) {
        Write-Host "== Subiendo los .pck a R2"
        & node (Join-Path $aqui "r2\subir_r2.js") --limpiar
        if ($LASTEXITCODE -ne 0) { throw "Fallo la subida a R2" }
        $sinPck = @("--exclude=*.pck")
    }
    Write-Host "== Empaquetando la beta publicada"
    & tar -cf $tgzPub @sinPck -C $pub .
    Sube $tgzPub "/tmp/naves_publicado.tar"
}

# Se para el servidor (guarda la partida), se copia, se instalan las
# dependencias y se vuelve a arrancar.
$pasos = @(
    "set -e",
    "sudo systemctl stop naves || true",
    "mkdir -p /opt/naves/server /opt/naves/copias"
)
if ($Datos) {
    $pasos += "if [ -d /opt/naves/server/data ]; then tar -czf /opt/naves/copias/data_`$(date +%Y%m%d_%H%M%S).tgz -C /opt/naves/server data; rm -rf /opt/naves/server/data; fi"
}
$pasos += "tar -xzf /tmp/naves_servidor.tgz -C /opt/naves/server"
if ($Actualizaciones) {
    $pasos += "rm -rf /opt/naves/server/actualizaciones/publicado && mkdir -p /opt/naves/server/actualizaciones/publicado"
    $pasos += "tar -xf /tmp/naves_publicado.tar -C /opt/naves/server/actualizaciones/publicado && rm /tmp/naves_publicado.tar"
}
$pasos += @(
    "rm /tmp/naves_servidor.tgz",
    "cd /opt/naves/server && npm ci --omit=dev --no-audit --no-fund",
    "mkdir -p /opt/naves/admin && tar -xzf /tmp/naves_admin.tgz -C /opt/naves/admin && rm /tmp/naves_admin.tgz",
    "cd /opt/naves/admin && npm ci --omit=dev --no-audit --no-fund",
    "sed -i 's/\r$//' /tmp/naves-admin.service && sudo mv /tmp/naves-admin.service /etc/systemd/system/naves-admin.service",
    # El juego corre como `naves` (instalar_servidor.sh): todo a su nombre.
    "sudo chown -R naves:naves /opt/naves",
    "sudo systemctl daemon-reload && sudo systemctl enable naves-admin",
    "sudo systemctl start naves",
    "sudo systemctl restart naves-admin",
    "sleep 3 && systemctl is-active naves naves-admin"
)
Write-Host "== Reiniciando el servidor en la nube"
Remoto ($pasos -join " && ")
Write-Host "Hecho. Log en vivo:  ssh $Maquina journalctl -u naves -f"
