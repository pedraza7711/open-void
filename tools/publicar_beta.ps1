# Publica una version nueva del cliente para los beta testers.
#
#   publicar_beta.bat                      (o)
#   powershell -File tools\publicar_beta.ps1 -Notas "Arreglado el hangar"
#
# Exporta el juego en dos paquetes y los deja, con su manifest.json, en
# server/actualizaciones/publicado/, que el servidor sirve en
# http://<host>:8080/actualizaciones/. El lanzador de cada tester se baja
# lo que haya cambiado la proxima vez que lo abra.
#
#   codigo.pck  scripts, escenas, shaders... Se exporta siempre.
#   assets.pck  assets/ y personaje/exportados/. Solo si cambio algo ahi
#               (ver la huella, abajo), porque pesa cientos de megas.
#
# -ForzarAssets fuerza a exportar assets.pck aunque la huella no haya cambiado.

param(
    [string]$Notas = "",
    [switch]$ForzarAssets
)

$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $PSScriptRoot
$godot = "E:\godot naves\Godot_v4.7.2-stable_win64.exe"
$cliente = Join-Path $raiz "client"
$build = Join-Path $raiz "build\pck"
$publicado = Join-Path $raiz "server\actualizaciones\publicado"
$archivoVersion = Join-Path $cliente "version.txt"
$archivoManifest = Join-Path $publicado "manifest.json"
$archivoHuella = Join-Path $publicado "huella_assets.txt"
$sinBom = New-Object System.Text.UTF8Encoding($false)

New-Item -ItemType Directory -Force $build, $publicado | Out-Null

if (-not ($godot -match 'v(\d+\.\d+(\.\d+)?)-')) { throw "No saco la version de Godot de $godot" }
$motor = $Matches[1]
if ($motor -notmatch '^\d+\.\d+\.\d+$') { $motor = "$motor.0" }
# El Godot del juego esta compilado en doble precision (13/10/2026, E:\godot_src):
# el lanzador lo dice igual (Lanzador._version_motor) y uno viejo de precision
# simple pide que lo cambien en vez de arrancar el juego.
$motor = "$motor-double"

function Exporta([string]$preset, [string]$destino) {
    Write-Host "  exportando '$preset'..."
    $log = Join-Path $build "export_$preset.log"
    if (Test-Path $destino) { Remove-Item $destino -Force }
    $argumentos = @("--headless", "--path", "`"$cliente`"", "--log-file", "`"$log`"",
                    "--export-pack", "`"$preset`"", "`"$destino`"")
    $p = Start-Process -FilePath $godot -ArgumentList $argumentos -Wait -PassThru -NoNewWindow `
        -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err"
    if ($p.ExitCode -ne 0 -or -not (Test-Path $destino)) {
        throw "Fallo la exportacion de '$preset' (codigo $($p.ExitCode)). Mira $log"
    }
}

# Huella de los assets pesados: ruta, tamano y fecha de cada archivo. Si no
# cambia, el assets.pck publicado sigue valiendo.
function HuellaAssets {
    $lineas = foreach ($dir in @("assets", "personaje\exportados")) {
        $base = Join-Path $cliente $dir
        if (Test-Path $base) {
            Get-ChildItem $base -Recurse -File | Sort-Object FullName | ForEach-Object {
                "{0}|{1}|{2}" -f $_.FullName.Substring($cliente.Length), $_.Length, $_.LastWriteTimeUtc.Ticks
            }
        }
    }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes(($lineas -join "`n"))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLower()
}

function Entrada([string]$nombre, [string]$archivo) {
    return [ordered]@{
        nombre = $nombre
        sha256 = (Get-FileHash $archivo -Algorithm SHA256).Hash.ToLower()
        bytes  = (Get-Item $archivo).Length
        url    = "/actualizaciones/" + (Split-Path -Leaf $archivo)
    }
}

$anterior = $null
if (Test-Path $archivoManifest) {
    $anterior = Get-Content $archivoManifest -Raw -Encoding UTF8 | ConvertFrom-Json
}

$versionVieja = [int]((Get-Content $archivoVersion -Raw).Trim())
$version = $versionVieja + 1
Write-Host "Publicando la version $version (Godot $motor)"
[IO.File]::WriteAllText($archivoVersion, "$version`n", $sinBom)

try {
    $archivos = @()

    $codigo = Join-Path $publicado "codigo-$version.pck"
    Exporta "Codigo" (Join-Path $build "codigo.pck")
    Copy-Item (Join-Path $build "codigo.pck") $codigo -Force
    $archivos += Entrada "codigo.pck" $codigo

    $huella = HuellaAssets
    $huellaVieja = if (Test-Path $archivoHuella) { (Get-Content $archivoHuella -Raw).Trim() } else { "" }
    $assetsViejo = if ($anterior) { $anterior.archivos | Where-Object { $_.nombre -eq "assets.pck" } } else { $null }
    $assetsVigente = $assetsViejo -and (Test-Path (Join-Path $publicado (Split-Path -Leaf $assetsViejo.url)))
    if ($ForzarAssets -or $huella -ne $huellaVieja -or -not $assetsVigente) {
        $assets = Join-Path $publicado "assets-$version.pck"
        Exporta "Assets" (Join-Path $build "assets.pck")
        Copy-Item (Join-Path $build "assets.pck") $assets -Force
        $archivos += Entrada "assets.pck" $assets
        [IO.File]::WriteAllText($archivoHuella, $huella, $sinBom)
        Write-Host "  assets.pck nuevo"
    } else {
        $archivos += [ordered]@{ nombre = $assetsViejo.nombre; sha256 = $assetsViejo.sha256; bytes = $assetsViejo.bytes; url = $assetsViejo.url }
        Write-Host "  assets sin cambios: se reutiliza $($assetsViejo.url)"
    }
} catch {
    [IO.File]::WriteAllText($archivoVersion, "$versionVieja`n", $sinBom)
    throw
}

$manifest = [ordered]@{
    version  = $version
    motor    = $motor
    fecha    = (Get-Date).ToString("yyyy-MM-dd HH:mm")
    notas    = $Notas
    archivos = $archivos
}
[IO.File]::WriteAllText($archivoManifest, ($manifest | ConvertTo-Json -Depth 5), $sinBom)

# Se guardan los .pck de esta version y de la anterior (alguien puede estar
# a medias de bajarse la anterior); el resto sobra.
$enUso = @($archivos | ForEach-Object { Split-Path -Leaf $_.url })
if ($anterior) { $enUso += @($anterior.archivos | ForEach-Object { Split-Path -Leaf $_.url }) }
Get-ChildItem $publicado -Filter *.pck | Where-Object { $enUso -notcontains $_.Name } | ForEach-Object {
    Write-Host "  borrando $($_.Name)"
    Remove-Item $_.FullName -Force
}

Write-Host ""
Write-Host "Version $version publicada:"
$archivos | ForEach-Object { Write-Host ("  {0,-12} {1,8:N1} MB  {2}" -f $_.nombre, ($_.bytes / 1MB), $_.url) }
