Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$sourceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$scratchRoot = Join-Path ([IO.Path]::GetTempPath()) ('presentation-tests-' + [guid]::NewGuid().ToString('N'))
$powershellExe = (Get-Process -Id $PID).Path
$utf8 = New-Object Text.UTF8Encoding($true)

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Read-Html([string]$RelativePath) {
    return [IO.File]::ReadAllText((Join-Path $scratchRoot $RelativePath))
}

function Assert-LocalAssets([string]$Html, [string]$BaseDirectory) {
    $markup = [regex]::Replace($Html, '(?is)<script\b[^>]*>.*?</script>', '')
    foreach ($match in [regex]::Matches($markup, '(?:src|href)="([^"]+)"')) {
        $value = [Net.WebUtility]::HtmlDecode($match.Groups[1].Value)
        if ($value -match '^(https?:|data:|#|mailto:|//)') { continue }
        Assert-True (Test-Path -LiteralPath (Join-Path $BaseDirectory $value)) "Falta el recurso local: $value"
    }
}

New-Item -ItemType Directory -Path $scratchRoot | Out-Null
foreach ($name in @('scripts','assets','data','image','template.html','guion.md')) {
    Copy-Item -LiteralPath (Join-Path $sourceRoot $name) -Destination $scratchRoot -Recurse
}

& $powershellExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scratchRoot 'scripts/build-presentation.ps1')
Assert-True ($LASTEXITCODE -eq 0) 'La generación normal ha fallado.'
$normal = Read-Html 'index.html'
Assert-True ([regex]::Matches($normal, '<section\b').Count -eq 10) 'El ejemplo debe tener diez diapositivas.'
Assert-True ($normal.Contains('<img src="image/ejemplo.svg"')) 'La imagen posterior al párrafo no se ha renderizado.'
Assert-True ($normal.Contains('<iframe src="data/plots/ejemplo.html"')) 'El gráfico posterior al párrafo no se ha renderizado.'
Assert-True (-not $normal.Contains('[Image:')) 'Quedó una instrucción de imagen sin procesar.'
Assert-True (-not $normal.Contains('[PlotFull:')) 'Quedó una instrucción de gráfico sin procesar.'
Assert-True ($normal.Contains("Reveal.on('ready', () => ensureMapsForSlide")) 'El mapa no se inicializa en la diapositiva inicial.'
$ids = @([regex]::Matches($normal, '\bid="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
Assert-True (@($ids | Group-Object | Where-Object Count -gt 1).Count -eq 0) 'Hay IDs duplicados en el ejemplo.'
Assert-LocalAssets $normal $scratchRoot
Assert-LocalAssets (Read-Html 'export/index/index.html') (Join-Path $scratchRoot 'export/index')
Assert-LocalAssets (Read-Html 'export/index/data/plots/ejemplo.html') (Join-Path $scratchRoot 'export/index/data/plots')

& $powershellExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scratchRoot 'scripts/build-presentation.ps1') -OutputPath index_standalone.html -Standalone
Assert-True ($LASTEXITCODE -eq 0) 'La generación standalone ha fallado.'
$standalone = Read-Html 'index_standalone.html'
Assert-True ([regex]::Matches($standalone, '<(?:script|link)\b[^>]*(?:src|href)="https?://').Count -eq 0) 'La salida standalone carga librerías remotas.'
Assert-True ($standalone.Contains('data:image/svg+xml;base64,')) 'Falta la imagen incrustada.'
Assert-True ($standalone.Contains('srcdoc="')) 'Falta el gráfico incrustado.'
Assert-True ($standalone.Contains('offline-map-grid-1')) 'Falta la vista de mapa offline.'
foreach ($match in [regex]::Matches($standalone, 'srcdoc="([^"]*)"')) {
    $embedded = [Net.WebUtility]::HtmlDecode($match.Groups[1].Value)
    Assert-True ([regex]::Matches($embedded, '<script\b[^>]*src=').Count -eq 0) 'El gráfico standalone conserva una dependencia externa.'
    Assert-True ($embedded.Contains('plotly.js v2.12.1')) 'El gráfico standalone no incluye Plotly.'
}

$duplicate = @'
<portada>
Prueba
</portada>
---
## Mapa uno
<map id="1" data="data/ejemplo.json" default="Spain">
---
## Mapa dos
<map id="1" data="data/ejemplo.json" default="Spain">
'@
[IO.File]::WriteAllText((Join-Path $scratchRoot 'duplicate.md'), $duplicate, $utf8)
$previousErrorAction = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Continue'
    $negativeLog = (& $powershellExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scratchRoot 'scripts/build-presentation.ps1') -InputPath duplicate.md -OutputPath duplicate.html 2>&1 | Out-String)
    $negativeExitCode = $LASTEXITCODE
} finally {
    $ErrorActionPreference = $previousErrorAction
}
Assert-True ($negativeExitCode -ne 0) 'Se aceptaron IDs de mapa repetidos.'
Assert-True ($negativeLog.Contains('ID de mapa duplicado')) 'La prueba negativa falló por una causa distinta.'
Write-Host "OK: ejemplo normal y offline, medios tras párrafos, rutas locales e IDs. Resultados en $scratchRoot"
