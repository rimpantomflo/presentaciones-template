param([Parameter(Mandatory = $true)][string]$DestinationPath)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$sourceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DestinationPath)
if (Test-Path -LiteralPath $destination) {
    throw "La carpeta de destino ya existe: $destination. Elige una carpeta nueva."
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Necesitas Git para crear un repositorio independiente.' }

$archivePath = Join-Path ([IO.Path]::GetTempPath()) ('presentation-source-' + [guid]::NewGuid().ToString('N') + '.zip')
try {
    & git -C $sourceRoot archive --format=zip --output=$archivePath HEAD
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo exportar la plantilla. Confirma sus cambios en Git primero.' }
    Expand-Archive -LiteralPath $archivePath -DestinationPath $destination
    & git -C $destination init -b main
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo inicializar el repositorio de la presentación.' }
    foreach ($key in @('user.name', 'user.email')) {
        $value = & git -C $sourceRoot config $key
        if ($LASTEXITCODE -eq 0 -and $value) {
            & git -C $destination config $key $value
            if ($LASTEXITCODE -ne 0) { throw "No se pudo copiar la configuración $key." }
        }
    }
    & git -C $destination add .
    if ($LASTEXITCODE -ne 0) { throw 'No se pudieron preparar los archivos iniciales.' }
    Write-Host "Presentación creada en $destination"
    Write-Host 'Edita guion.md, añade tus recursos y haz tu primer commit.'
} finally {
    if (Test-Path -LiteralPath $archivePath) { Remove-Item -LiteralPath $archivePath -Force }
}
