param(
    [string]$InputPath = "guion.md",
    [string]$OutputPath = "index.html",
    [switch]$Standalone
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$script:TabGroupCounter = 0
$script:AccordionGroupCounter = 0
$script:MapCounter = 0
$script:MapConfigs = New-Object System.Collections.Generic.List[object]
$script:StandaloneMode = $false
$script:InlineMapDataMode = $false
$script:RepoRoot = ""
$script:StandalonePlotlyScriptContent = $null

function Get-RepoRoot {
    return (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

function Read-FileUtf8([string]$Path) {
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Write-FileUtf8([string]$Path, [string]$Content) {
    $utf8Bom = New-Object System.Text.UTF8Encoding($true)
    [System.IO.File]::WriteAllText($Path, $Content, $utf8Bom)
}

function Normalize-Newlines([string]$Text) {
    $normalized = ($Text -replace "`r`n", "`n" -replace "`r", "`n")
    return ($normalized -replace '^\uFEFF', '')
}

function Escape-Html([string]$Text) {
    if ($null -eq $Text) { return "" }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function Escape-HtmlAttribute([string]$Text) {
    return Escape-Html $Text
}

function Escape-JsString([string]$Text) {
    if ($null -eq $Text) { return "" }
    return $Text.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n')
}

function Test-ImagePath([string]$Value) {
    if (-not $Value) { return $false }
    return ($Value -match '[\\/]' -or $Value -match '\.(png|jpe?g|webp|gif|svg)(\?.*)?$')
}

function Get-FlipResizePercent([string]$Value) {
    if (-not $Value) { return '' }
    if ($Value -match '^(?i)resize(?:\s*[:=]\s*([0-9]+(?:\.[0-9]+)?)\s*%)?$') {
        if (-not $matches[1]) { return '' }
        $percent = [double]$matches[1]
        if ($percent -lt 10) { $percent = 10 }
        if ($percent -gt 100) { $percent = 100 }
        return ('{0:0.##}%' -f $percent)
    }
    return ''
}

function Get-FlipFrontPercent([string]$Value) {
    if (-not $Value) { return '' }
    if ($Value -match '^(?i)(?:front|frontsize|frontresize)(?:\s*[:=]\s*([0-9]+(?:\.[0-9]+)?)\s*%)$') {
        $percent = [double]$matches[1]
        if ($percent -lt 10) { $percent = 10 }
        if ($percent -gt 400) { $percent = 400 }
        return ('{0:0.##}%' -f $percent)
    }
    return ''
}

function Get-FlipFrontScale([string]$Value) {
    if (-not $Value) { return '' }
    if ($Value -match '^(?i)(?:frontscale|scalefront)(?:\s*[:=]\s*([0-9]+(?:\.[0-9]+)?))$') {
        $scale = [double]$matches[1]
        if ($scale -lt 0.1) { $scale = 0.1 }
        if ($scale -gt 4) { $scale = 4 }
        return ('{0:0.##}%' -f ($scale * 100))
    }
    return ''
}

function Get-FlipImagesJson([string[]]$Paths) {
    [object[]]$Paths = @($Paths | Where-Object { $_ })
    if ($Paths.Length -eq 0) { return '[]' }
    $json = ConvertTo-Json -InputObject $Paths -Compress
    return [string]$json
}

function Get-FlipGridClass([int]$Count) {
    if ($Count -lt 1) { return 'count-1' }
    if ($Count -gt 6) { return 'count-6' }
    return 'count-' + $Count
}

function Render-FlipBackContent([string[]]$ImagePaths, [string]$AltText) {
    [object[]]$ImagePaths = @($ImagePaths | Where-Object { $_ })
    if ($ImagePaths.Length -eq 0) { return '' }
    if ($ImagePaths.Length -eq 1) {
        return '<img src="' + (Escape-HtmlAttribute $ImagePaths[0]) + '" alt="' + (Escape-HtmlAttribute $AltText) + '">'
    }

    $gridClass = Get-FlipGridClass $ImagePaths.Length
    $items = for ($i = 0; $i -lt $ImagePaths.Length; $i++) {
        $alt = if ($AltText) { $AltText + ' ' + ($i + 1) } else { 'Imagen ' + ($i + 1) }
        '<img src="' + (Escape-HtmlAttribute $ImagePaths[$i]) + '" alt="' + (Escape-HtmlAttribute $alt) + '">'
    }
    return '<div class="flip-image-grid ' + $gridClass + '">' + ($items -join '') + '</div>'
}

function Resolve-RepoFile([string]$RelativePath) {
    $normalized = $RelativePath.Replace('/', [System.IO.Path]::DirectorySeparatorChar).Replace('\', [System.IO.Path]::DirectorySeparatorChar)
    return Join-Path $script:RepoRoot $normalized
}

function Get-MimeType([string]$Path) {
    switch ([System.IO.Path]::GetExtension($Path).ToLowerInvariant()) {
        '.png' { return 'image/png' }
        '.jpg' { return 'image/jpeg' }
        '.jpeg' { return 'image/jpeg' }
        '.gif' { return 'image/gif' }
        '.svg' { return 'image/svg+xml' }
        '.webp' { return 'image/webp' }
        '.html' { return 'text/html; charset=utf-8' }
        '.json' { return 'application/json; charset=utf-8' }
        default { return 'application/octet-stream' }
    }
}

function Convert-FileToDataUri([string]$RelativePath) {
    $fullPath = Resolve-RepoFile $RelativePath
    if (-not (Test-Path $fullPath)) { throw "No se encontró el archivo local: $RelativePath" }
    $bytes = [System.IO.File]::ReadAllBytes($fullPath)
    $base64 = [System.Convert]::ToBase64String($bytes)
    return 'data:' + (Get-MimeType $fullPath) + ';base64,' + $base64
}

function Get-StandalonePlotlyScriptContent() {
    if (-not $script:StandalonePlotlyScriptContent) {
        $script:StandalonePlotlyScriptContent = Read-FileUtf8 (Resolve-RepoFile 'assets/vendor/plotly.min.js')
    }
    return $script:StandalonePlotlyScriptContent
}

function Get-StandalonePlotlyScriptTag() {
    return '<script type="text/javascript">' + (Get-StandalonePlotlyScriptContent) + '</script>'
}

function Inline-StandalonePlotDependencies([string]$Html) {
    $plotlyScriptTag = Get-StandalonePlotlyScriptTag
    return [regex]::Replace(
        $Html,
        '<script[^>]+src="(?:https://cdn\.plot\.ly/plotly-[^"]+\.min\.js|(?:\.\./)*assets/vendor/plotly\.min\.js)"[^>]*>\s*</script>',
        [System.Text.RegularExpressions.MatchEvaluator]{
            param($match)
            $plotlyScriptTag
        },
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
}

function Get-RepoFileContent([string]$RelativePath) {
    return Read-FileUtf8 (Resolve-RepoFile $RelativePath)
}

function Get-InlineStyleTag([string]$RelativePath) {
    return "<style>`n" + (Get-RepoFileContent $RelativePath) + "`n</style>"
}

function Get-InlineScriptTag([string]$RelativePath) {
    return "<script>`n" + (Get-RepoFileContent $RelativePath) + "`n</script>"
}

function Convert-TemplateToStandalone([string]$Html) {
    $revealCssTag = Get-InlineStyleTag 'assets/vendor/reveal.css'
    $revealJsTag = Get-InlineScriptTag 'assets/vendor/reveal.js'

    $converted = $Html.Replace('<link rel="stylesheet" href="assets/vendor/reveal.css">', $revealCssTag)
    $converted = $converted.Replace('<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />', '')
    $converted = $converted.Replace('<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>', '')
    $converted = $converted.Replace('<script src="https://cdn.jsdelivr.net/npm/chart.js"></script>', '')
    $converted = $converted.Replace('<script src="https://cdn.jsdelivr.net/npm/chartjs-plugin-datalabels@2"></script>', '')
    $converted = $converted.Replace('<script src="assets/vendor/reveal.js"></script>', $revealJsTag)
    return $converted
}

function Convert-HtmlFileToSrcdoc([string]$RelativePath) {
    $fullPath = Resolve-RepoFile $RelativePath
    if (-not (Test-Path $fullPath)) { throw "No se encontró el plot local: $RelativePath" }
    $html = Read-FileUtf8 $fullPath
    if ($script:StandaloneMode) {
        $html = Inline-StandalonePlotDependencies $html
    }
    return [System.Security.SecurityElement]::Escape($html)
}

function Convert-InlineMarkdown([string]$Text) {
    $safe = Escape-Html $Text
    $safe = [regex]::Replace($safe, '\*\*(.+?)\*\*', '<strong>$1</strong>')

    $safe = [regex]::Replace(
        $safe,
        '\[x([0-9]+(?:\.[0-9]+)?(?:px|em|rem|%)?)\](.+?)\[/x\]',
        '<span style="font-size:$1;">$2</span>'
    )

    $safe = [regex]::Replace(
        $safe,
        '\[x([0-9]+(?:\.[0-9]+)?(?:px|em|rem|%)?)\]([^\[]+)$',
        '<span style="font-size:$1;">$2</span>'
    )

    return $safe
}

function Get-AttributeValue([string]$TagLine, [string]$AttributeName, [string]$DefaultValue = "") {
    $pattern = '{0}\s*=\s*"([^"]+)"' -f [regex]::Escape($AttributeName)
    if ($TagLine -match $pattern) { return $matches[1] }
    return $DefaultValue
}

function Is-MultilineWidgetStart([string]$Line) {
    return $Line.Trim() -match '^<(portada|kpi|split|tabs|cards|gallery|links|accordion|timeline|alert)(\s|>|$)'
}

function Get-WidgetName([string]$Line) {
    if ($Line.Trim() -match '^<([a-zA-Z0-9_-]+)') { return $matches[1].ToLowerInvariant() }
    return ""
}

function Split-SlideBlocks([string]$Content) {
    $lines = (Normalize-Newlines $Content) -split "`n"
    $blocks = New-Object System.Collections.Generic.List[string]
    $current = New-Object System.Collections.Generic.List[string]
    $openWidget = ""

    foreach ($line in $lines) {
        $trim = $line.Trim()

        if ($trim -match '^//') {
            continue
        }

        if (-not $openWidget -and $trim -eq '---') {
            if ($current.Count -gt 0) {
                $blocks.Add((($current | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim())
                $current.Clear()
            }
            continue
        }

        $current.Add($line)

        if (-not $openWidget -and (Is-MultilineWidgetStart $line)) {
            $widget = Get-WidgetName $line
            if ($trim -notmatch "</$widget>") {
                $openWidget = $widget
            }
        }
        elseif ($openWidget -and $trim -match "</$openWidget>") {
            $openWidget = ""
        }
    }

    if ($current.Count -gt 0) {
        $blocks.Add((($current | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim())
    }

    return $blocks | Where-Object { $_ -and $_.Trim() }
}

function Get-ParagraphHtml([string]$Text, [string]$ParagraphAttributes = ' style="font-size: 0.72em; line-height: 1.5; color: #4f5f6f;"') {
    $formatted = Convert-InlineMarkdown $Text
    $formatted = $formatted -replace "(`r`n|`n|`r)", '<br>'
    return "<p$ParagraphAttributes>$formatted</p>"
}

function Get-ListSizeClass([string[]]$Items, [string]$RequestedSize = 'auto') {
    if ($RequestedSize -and $RequestedSize -ne 'auto') {
        switch ($RequestedSize.ToLowerInvariant()) {
            'large' { return ' list-large' }
            'medium' { return ' list-medium' }
            'small' { return ' list-compact' }
        }
    }

    $count = $Items.Count
    $maxLength = 0
    foreach ($item in $Items) {
        if ($item.Length -gt $maxLength) { $maxLength = $item.Length }
    }

    if ($count -le 3 -and $maxLength -le 55) { return ' list-large' }
    if ($count -le 5 -and $maxLength -le 85) { return ' list-medium' }
    return ' list-compact'
}

function Get-BulletEntry([string]$Line) {
    if ($null -eq $Line) { return $null }
    $expanded = $Line.Replace("`t", '    ')
    if ($expanded -match '^(\s*)-\s+(.+)$') {
        $indentLength = $matches[1].Length
        $level = [Math]::Floor($indentLength / 2)
        $text = $matches[2].Trim()
        return [pscustomobject]@{ Level = $level; Text = $text }
    }
    return $null
}

function Render-BulletNodes([object[]]$Nodes, [string]$SizeClass, [bool]$IsTopLevel = $true) {
    [object[]]$Nodes = @($Nodes)
    if ($Nodes.Length -eq 0) { return '' }

    $ulClass = if ($IsTopLevel) { 'pro-list' + $SizeClass } else { 'pro-list list-nested' }
    $items = foreach ($node in $Nodes) {
        $childHtml = if ($node.Children.Count -gt 0) { Render-BulletNodes $node.Children $SizeClass $false } else { '' }
        '<li class="fragment">' + (Convert-InlineMarkdown $node.Text) + $childHtml + '</li>'
    }
    return '<ul class="' + $ulClass + '">' + ($items -join '') + '</ul>'
}

function Render-BulletListHtml([object[]]$Entries, [string]$SizeClass) {
    [object[]]$Entries = @($Entries)
    if ($Entries.Length -eq 0) { return '' }

    $minLevel = ($Entries | Measure-Object -Property Level -Minimum).Minimum
    if ($null -eq $minLevel) { $minLevel = 0 }

    $root = [pscustomobject]@{ Text = ''; Children = New-Object System.Collections.Generic.List[object] }
    $stack = New-Object System.Collections.Generic.List[object]
    $stack.Add([pscustomobject]@{ Node = $root; Level = -1 })

    $lastAssignedLevel = 0
    foreach ($entry in $Entries) {
        $targetLevel = [int]$entry.Level - [int]$minLevel
        if ($targetLevel -lt 0) { $targetLevel = 0 }
        if ($targetLevel -gt ($lastAssignedLevel + 1)) { $targetLevel = $lastAssignedLevel + 1 }

        while ($stack.Count -gt 1 -and $stack[$stack.Count - 1].Level -ge $targetLevel) {
            $stack.RemoveAt($stack.Count - 1)
        }

        $parent = $stack[$stack.Count - 1].Node
        $node = [pscustomobject]@{ Text = $entry.Text; Children = New-Object System.Collections.Generic.List[object] }
        $parent.Children.Add($node)
        $stack.Add([pscustomobject]@{ Node = $node; Level = $targetLevel })
        $lastAssignedLevel = $targetLevel
    }

    return Render-BulletNodes $root.Children $SizeClass $true
}

function Render-ImageLine([string]$Text) {
    if ($Text -notmatch '^\[Image:\s*(.+?)\s*\]$') { return $null }
    $parts = @($matches[1].Split('|') | ForEach-Object { $_.Trim() })
    $path = $parts[0]
    $caption = if ($parts.Count -gt 1) { $parts[1] } else { '' }
    $align = if ($parts.Count -gt 2) { $parts[2].ToLowerInvariant() } else { 'center' }
    $width = if ($parts.Count -gt 3) { $parts[3] } else { '78%' }
    $anchorId = ''
    $behavior = ''
    $isTransparent = $false
    if ($parts.Count -gt 4) {
        foreach ($option in $parts[4..($parts.Count - 1)]) {
            $normalized = $option.ToLowerInvariant()
            if ($normalized -eq 'fragment') {
                $behavior = 'fragment'
                continue
            }
            if (($normalized -eq 'transparent') -or ($normalized -eq 'alpha')) {
                $isTransparent = $true
                continue
            }
            if (-not $anchorId) {
                $anchorId = $option
            }
        }
    }
    if ($align -notin @('left', 'center', 'right')) { $align = 'center' }
    $captionHtml = if ($caption) { '<figcaption>' + (Convert-InlineMarkdown $caption) + '</figcaption>' } else { '' }
    $src = if ($script:StandaloneMode) { Convert-FileToDataUri $path } else { $path }
    $idAttr = if ($anchorId) { ' id="' + (Escape-HtmlAttribute $anchorId) + '"' } else { '' }
    $figureClass = 'inline-media align-' + $align
    if ($behavior -eq 'fragment') { $figureClass += ' fragment' }
    if ($isTransparent) { $figureClass += ' media-transparent' }
    return '<figure' + $idAttr + ' class="' + $figureClass + '" style="--media-width:' + (Escape-Html $width) + ';"><img src="' + (Escape-HtmlAttribute $src) + '" alt="' + (Escape-HtmlAttribute $caption) + '">' + $captionHtml + '</figure>'
}

function Render-PlotLine([string]$Text) {
    if ($Text -notmatch '^\[(Plot|PlotFull):\s*(.+?)\s*\]$') { return $null }
    $mode = $matches[1]
    $parts = @($matches[2].Split('|') | ForEach-Object { $_.Trim() })
    $path = $parts[0]
    $caption = if ($parts.Count -gt 1) { $parts[1] } else { '' }
    $align = if ($parts.Count -gt 2) { $parts[2].ToLowerInvariant() } else { 'center' }
    $width = if ($parts.Count -gt 3) { $parts[3] } else { if ($mode -eq 'PlotFull') { '100%' } else { '82%' } }
    $height = if ($parts.Count -gt 4) { $parts[4] } else { if ($mode -eq 'PlotFull') { '500px' } else { '340px' } }
    if ($align -notin @('left', 'center', 'right')) { $align = 'center' }
    $captionHtml = if ($caption) { '<figcaption>' + (Convert-InlineMarkdown $caption) + '</figcaption>' } else { '' }
    $title = if ($caption) { $caption } else { $path }
    $figureClass = if ($mode -eq 'PlotFull') { 'plot-panel align-' + $align } else { 'inline-embed align-' + $align }
    $widthVar = if ($mode -eq 'PlotFull') { '--plot-width:' } else { '--embed-width:' }
    $heightVar = if ($mode -eq 'PlotFull') { '--plot-height:' } else { '--embed-height:' }
    $frameClass = if ($mode -eq 'PlotFull') { 'plot-panel-frame' } else { 'inline-embed-frame' }
    if ($script:StandaloneMode) {
        $srcdoc = Convert-HtmlFileToSrcdoc $path
        return '<figure class="' + $figureClass + '" style="' + $widthVar + (Escape-Html $width) + '; ' + $heightVar + (Escape-Html $height) + ';"><div class="' + $frameClass + '"><iframe srcdoc="' + $srcdoc + '" title="' + (Escape-HtmlAttribute $title) + '" loading="lazy" referrerpolicy="no-referrer" allowfullscreen></iframe></div>' + $captionHtml + '</figure>'
    }
    return '<figure class="' + $figureClass + '" style="' + $widthVar + (Escape-Html $width) + '; ' + $heightVar + (Escape-Html $height) + ';"><div class="' + $frameClass + '"><iframe src="' + (Escape-HtmlAttribute $path) + '" title="' + (Escape-HtmlAttribute $title) + '" loading="lazy" referrerpolicy="no-referrer" allowfullscreen></iframe></div>' + $captionHtml + '</figure>'
}

function Render-TextLines([string[]]$Lines, [string]$ParagraphAttributes = ' style="font-size: 0.72em; line-height: 1.5; color: #4f5f6f;"', [bool]$UseFragments = $true) {
    [object[]]$Lines = @($Lines)
    $html = New-Object System.Collections.Generic.List[string]
    $i = 0
    $lineCount = $Lines.Length
    $pendingListSize = 'auto'

    while ($i -lt $lineCount) {
        $trim = ([string]$Lines[$i]).Trim()
        if (-not $trim) {
            $i++
            continue
        }

        if ($trim -match '^\[ListSize:\s*(auto|large|medium|small)\s*\]$') {
            $pendingListSize = $matches[1].ToLowerInvariant()
            $i++
            continue
        }

        if ($trim -eq '<hr>') {
            $html.Add('<div class="hr-soft"></div>')
            $i++
            continue
        }

        if ($trim -match '^<button\s+href="([^"]+)">(.+)</button>$') {
            $html.Add('<a href="' + $matches[1] + '" class="btn-primary">' + (Convert-InlineMarkdown $matches[2]) + '</a>')
            $i++
            continue
        }

        if ($trim -match '^###\s+(.+)$') {
            $html.Add('<h3>' + (Convert-InlineMarkdown $matches[1]) + '</h3>')
            $i++
            continue
        }

        if ($trim -match '^####\s+(.+)$') {
            $html.Add('<h4>' + (Convert-InlineMarkdown $matches[1]) + '</h4>')
            $i++
            continue
        }

        $imageHtml = Render-ImageLine $trim
        if ($imageHtml) {
            $html.Add($imageHtml)
            $i++
            continue
        }

        $plotHtml = Render-PlotLine $trim
        if ($plotHtml) {
            $html.Add($plotHtml)
            $i++
            continue
        }

        $firstBullet = Get-BulletEntry ([string]$Lines[$i])
        if ($firstBullet) {
            $entries = New-Object System.Collections.Generic.List[object]
            $rawItems = New-Object System.Collections.Generic.List[string]
            while ($i -lt $lineCount) {
                $entry = Get-BulletEntry ([string]$Lines[$i])
                if (-not $entry) { break }
                $entries.Add($entry)
                $rawItems.Add($entry.Text)
                $i++
            }
            $sizeClass = Get-ListSizeClass @($rawItems) $pendingListSize
            if ($UseFragments) {
                $html.Add((Render-BulletListHtml $entries $sizeClass))
            }
            else {
                $plainItems = foreach ($entry in $entries) {
                    [pscustomobject]@{ Level = $entry.Level; Text = $entry.Text }
                }
                $listHtml = Render-BulletListHtml $plainItems $sizeClass
                $listHtml = $listHtml -replace ' class="fragment"', ''
                $html.Add($listHtml)
            }
            $pendingListSize = 'auto'
            continue
        }

        $paragraphLines = New-Object System.Collections.Generic.List[string]
        while ($i -lt $lineCount) {
            $rawCandidate = [string]$Lines[$i]
            $candidate = $rawCandidate.Trim()
            if (-not $candidate -or $candidate -match '^\[(?:Image|Plot|PlotFull|ListSize):' -or $candidate -eq '<hr>' -or $candidate -match '^<button\s+href=' -or $candidate -match '^###\s+' -or $candidate -match '^####\s+' -or $candidate -match '^\s*-\s+') {
                break
            }
            $paragraphLines.Add($rawCandidate)
            $i++
        }

        if (@($paragraphLines | Where-Object { $_.Trim() -ne '' }).Count -gt 0) {
            $html.Add((Get-ParagraphHtml (($paragraphLines -join "`n")) $ParagraphAttributes))
        }
    }

    return ($html -join "`n")
}

function Parse-Segments([string[]]$Lines) {
    [object[]]$Lines = @($Lines)
    $segments = New-Object System.Collections.Generic.List[object]
    $i = 0
    $widgetNames = @('portada','kpi','split','tabs','cards','gallery','links','accordion','timeline','alert')
    $lineCount = $Lines.Length

    while ($i -lt $lineCount) {
        $trim = ([string]$Lines[$i]).Trim()
        if (-not $trim) { $i++; continue }

        if ($trim -match '^<map\b') {
            $segments.Add([pscustomobject]@{ Type = 'map'; Content = $trim })
            $i++
            continue
        }

        if ($trim.StartsWith('|')) {
            $tableLines = New-Object System.Collections.Generic.List[string]
            while ($i -lt $lineCount -and ([string]$Lines[$i]).Trim().StartsWith('|')) {
                $tableLines.Add(([string]$Lines[$i]).Trim())
                $i++
            }
            $segments.Add([pscustomobject]@{ Type = 'table'; Lines = @($tableLines) })
            continue
        }

        if ($trim -match '^<([a-zA-Z0-9_-]+)\b') {
            $name = $matches[1].ToLowerInvariant()
            if ($widgetNames -contains $name) {
                $rawLines = New-Object System.Collections.Generic.List[string]
                do {
                    $rawLines.Add($Lines[$i])
                    $i++
                } while ($i -lt $lineCount -and ([string]$Lines[$i - 1]).Trim() -notmatch "</$name>")
                $segments.Add([pscustomobject]@{ Type = $name; Content = ($rawLines -join "`n") })
                continue
            }
        }

        $textLines = New-Object System.Collections.Generic.List[string]
        while ($i -lt $lineCount) {
            $candidate = ([string]$Lines[$i]).Trim()
            $isSpecial = $candidate.StartsWith('|') -or $candidate -match '^<map\b' -or $candidate -match '^<(portada|kpi|split|tabs|cards|gallery|links|accordion|timeline|alert)\b'
            if ($isSpecial) { break }
            $textLines.Add($Lines[$i])
            $i++
        }
        $segments.Add([pscustomobject]@{ Type = 'text'; Lines = @($textLines) })
    }

    return $segments.ToArray()
}

function Render-Portada([string]$Raw) {
    $lines = Get-WidgetInnerLines $Raw 'portada'
    $parts = New-Object System.Collections.Generic.List[object]
    $buffer = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        $trim = $line.Trim()
        if ($trim -eq '---') {
            $partLines = @($buffer | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
            $parts.Add($partLines)
            $buffer = New-Object System.Collections.Generic.List[string]
            continue
        }
        $buffer.Add($line)
    }
    $finalPartLines = @($buffer | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
    $parts.Add($finalPartLines)

    $title = if ($parts.Count -gt 0 -and $parts[0].Count -gt 0) {
        (($parts[0] | ForEach-Object { Convert-InlineMarkdown $_ }) -join '<br>')
    } else { 'Presentación' }
    $subtitle = if ($parts.Count -gt 1) {
        (($parts[1] | ForEach-Object { Convert-InlineMarkdown $_ }) -join '<br>')
    } else { '' }
    $meta = if ($parts.Count -gt 2) {
        (($parts[2] | ForEach-Object { Convert-InlineMarkdown $_ }) -join '<br>')
    } else { '' }

    $subtitleHtml = if ($subtitle) { '<h2 class="cover-subtitle">' + $subtitle + '</h2>' } else { '' }
    $metaHtml = if ($meta) { '<div class="cover-meta">' + $meta + '</div>' } else { '' }

    return '<section class="cover-slide"><div class="cover-main"><h1 class="cover-title">' + $title + '</h1><div class="hr-soft" style="margin: 28px auto; width: 34%;"></div>' + $subtitleHtml + '</div>' + $metaHtml + '</section>'
}

function Get-WidgetInnerLines([string]$Raw, [string]$WidgetName) {
    $normalized = Normalize-Newlines $Raw
    $normalized = $normalized -replace ('(?s)^<'+[regex]::Escape($WidgetName)+'[^>]*>\s*'), ''
    $normalized = $normalized -replace ('(?s)\s*</'+[regex]::Escape($WidgetName)+'>\s*$'), ''
    return @(($normalized -split "`n") | ForEach-Object { $_.TrimEnd() })
}

function Render-Kpi([string]$Raw) {
    $lines = Get-WidgetInnerLines $Raw 'kpi'
    $colorMap = @{ rojo = '#e74c3c'; naranja = '#f39c12'; amarillo = '#d4a017'; verde = '#27ae60' }
    $items = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        if (-not $line.Trim()) { continue }
        $parts = @($line.Split('|') | ForEach-Object { $_.Trim() })
        $value = $parts[0]
        $desc = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        $color = if ($parts.Count -gt 2 -and $colorMap.ContainsKey($parts[2])) { ' style="color: ' + $colorMap[$parts[2]] + ';"' } else { '' }
        $items.Add('<div class="kpi-box fragment"><div class="kpi-val"' + $color + '>' + (Convert-InlineMarkdown $value) + '</div><div class="kpi-desc">' + (Convert-InlineMarkdown $desc) + '</div></div>')
    }
    return '<div class="kpi-container">' + ($items -join '') + '</div>'
}

function Render-Split([string]$Raw) {
    $lines = Get-WidgetInnerLines $Raw 'split'
    $separatorIndex = [Array]::IndexOf($lines, '---')
    if ($separatorIndex -lt 0) { $separatorIndex = [Math]::Floor($lines.Count / 2) }
    $left = if ($separatorIndex -gt 0) { $lines[0..($separatorIndex - 1)] } else { @() }
    $rightStart = [Math]::Min($separatorIndex + 1, $lines.Count)
    $right = if ($rightStart -lt $lines.Count) { $lines[$rightStart..($lines.Count - 1)] } else { @() }
    return '<div class="split-layout"><div class="col">' + (Render-TextLines $left) + '</div><div class="col">' + (Render-TextLines $right) + '</div></div>'
}

function Render-Tabs([string]$Raw) {
    $script:TabGroupCounter++
    $group = $script:TabGroupCounter
    $lines = Get-WidgetInnerLines $Raw 'tabs'
    $tabs = New-Object System.Collections.Generic.List[object]
    $currentTitle = ""
    $currentLines = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        $trim = $line.Trim()
        if ($trim -match '^\[Tab:\s*(.+?)\]$') {
            if ($currentTitle) {
                $tabs.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
            }
            $currentTitle = $matches[1]
            $currentLines = New-Object System.Collections.Generic.List[string]
            continue
        }
        $currentLines.Add($line)
    }
    if ($currentTitle) {
        $tabs.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
    }

    $buttons = for ($i = 0; $i -lt $tabs.Count; $i++) {
        $active = if ($i -eq 0) { ' active' } else { '' }
        '<div class="tab-btn' + $active + '" onclick="switchTab' + $group + '(' + $i + ')">' + (Convert-InlineMarkdown $tabs[$i].Title) + '</div>'
    }
    $contents = for ($i = 0; $i -lt $tabs.Count; $i++) {
        $active = if ($i -eq 0) { ' active' } else { '' }
        '<div class="tab-content' + $active + '" id="tab-' + $group + '-' + $i + '">' + (Render-TextLines $tabs[$i].Lines '' $false) + '</div>'
    }
    return '<div class="tabs-container" data-tab-group="' + $group + '"><div class="tabs-header">' + ($buttons -join '') + '</div>' + ($contents -join '') + '</div>'
}

function Render-Accordion([string]$Raw) {
    $script:AccordionGroupCounter++
    $group = $script:AccordionGroupCounter
    $lines = Get-WidgetInnerLines $Raw 'accordion'
    $items = New-Object System.Collections.Generic.List[object]
    $currentTitle = ""
    $currentLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        $trim = $line.Trim()
        if ($trim -match '^\*\*(.+?)\*\*$') {
            if ($currentTitle) {
                $items.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
            }
            $currentTitle = $matches[1]
            $currentLines = New-Object System.Collections.Generic.List[string]
            continue
        }
        $currentLines.Add($line)
    }
    if ($currentTitle) {
        $items.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
    }

    $rendered = for ($i = 0; $i -lt $items.Count; $i++) {
        $open = if ($i -eq 0) { ' open' } else { '' }
        $initialOpen = if ($i -eq 0) { 'true' } else { 'false' }
        '<div class="acc-item' + $open + '" data-initial-open="' + $initialOpen + '"><div class="acc-head" onclick="toggleAcc' + $group + '(this)">' + (Convert-InlineMarkdown $items[$i].Title) + '</div><div class="acc-body">' + (Render-TextLines $items[$i].Lines '') + '</div></div>'
    }
    return '<div class="accordion fragment">' + ($rendered -join '') + '</div>'
}

function Render-Timeline([string]$Raw) {
    $lines = Get-WidgetInnerLines $Raw 'timeline'
    $items = foreach ($line in $lines) {
        $trim = $line.Trim()
        if (-not $trim) { continue }
        $parts = $trim.Split('|', 2)
        $label = $parts[0].Trim()
        $desc = if ($parts.Count -gt 1) { $parts[1].Trim() } else { '' }
        '<div class="t-item fragment"><div class="t-title">' + (Convert-InlineMarkdown $label) + '</div><div class="t-desc">' + (Convert-InlineMarkdown $desc) + '</div></div>'
    }
    return '<div class="timeline">' + ($items -join '') + '</div>'
}

function Render-Cards([string]$Raw) {
    $tagLine = ((Normalize-Newlines $Raw) -split "`n")[0]
    $colsAttr = Get-AttributeValue $tagLine 'cols'
    $compactAttr = Get-AttributeValue $tagLine 'compact'
    $lines = Get-WidgetInnerLines $Raw 'cards'
    $cards = New-Object System.Collections.Generic.List[object]
    $currentTitle = ""
    $currentLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in $lines) {
        $trim = $line.Trim()
        if ($trim -match '^\*\*(.+?)\*\*$') {
            if ($currentTitle) {
                $cards.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
            }
            $currentTitle = $matches[1]
            $currentLines = New-Object System.Collections.Generic.List[string]
            continue
        }
        if ($trim -or $currentLines.Count -gt 0) {
            $currentLines.Add($line)
        }
    }
    if ($currentTitle) {
        $cards.Add([pscustomobject]@{ Title = $currentTitle; Lines = @($currentLines) })
    }

    $cardHtml = foreach ($card in $cards) {
        $link = ''
        $flipImage = ''
        $flipMode = ''
        $flipOverlaySize = ''
        $flipFrontSize = ''
        $flipFrontScale = ''
        $contentLines = New-Object System.Collections.Generic.List[string]
        foreach ($line in $card.Lines) {
            $trim = $line.Trim()
            if (-not $link -and $trim -match '^\[Link:\s*(.+?)\s*\]$') {
                $link = $matches[1].Trim()
                continue
            }
            if (-not $flipImage -and $trim -match '^\[FlipImage:\s*(.+?)\s*\]$') {
                $flipParts = @($matches[1].Split('|') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                $flipImage = if ($flipParts.Count -gt 0) { $flipParts[0] } else { '' }
                $flipOptions = if ($flipParts.Count -gt 1) { @($flipParts[1..($flipParts.Count - 1)]) } else { @() }
                foreach ($flipOption in $flipOptions) {
                    $resizePercent = Get-FlipResizePercent $flipOption
                    if (($flipOption -eq 'resize') -or ($flipOption -eq 'Resize') -or $resizePercent) {
                        $flipMode = 'resize'
                        if ($resizePercent) { $flipOverlaySize = $resizePercent }
                        continue
                    }
                    $frontPercent = Get-FlipFrontPercent $flipOption
                    if ($frontPercent) {
                        $flipFrontSize = $frontPercent
                        continue
                    }
                    $frontScale = Get-FlipFrontScale $flipOption
                    if ($frontScale) {
                        $flipFrontScale = $frontScale
                        continue
                    }
                    if ($flipImage -and (Test-ImagePath $flipOption)) {
                        $flipImage += '|' + $flipOption
                    }
                }
                continue
            }
            $contentLines.Add($line)
        }

        $cardTitle = (Convert-InlineMarkdown $card.Title)
        $cardBody = (Render-TextLines $contentLines '')
        $inner = '<div class="feature-card"><h4>' + $cardTitle + '</h4>' + $cardBody + '</div>'

        if ($flipImage) {
            $flipImagePaths = @($flipImage.Split('|') | Where-Object { $_ })
            $flipSources = @(
                foreach ($flipPath in $flipImagePaths) {
                if ($script:StandaloneMode) { Convert-FileToDataUri $flipPath } else { $flipPath }
                }
            )
            $frontStyleParts = New-Object System.Collections.Generic.List[string]
            if ($flipFrontSize) { $frontStyleParts.Add('--flip-front-size:' + (Escape-HtmlAttribute $flipFrontSize)) }
            if ($flipFrontScale -and -not $flipFrontSize) { $frontStyleParts.Add('--flip-front-size:' + (Escape-HtmlAttribute $flipFrontScale)) }
            $frontSizeAttr = if ($frontStyleParts.Count -gt 0) { ' style="' + (($frontStyleParts.ToArray()) -join ';') + ';"' } else { '' }
            $front = '<div class="feature-card feature-card-front"' + $frontSizeAttr + '><div class="flip-front-inner"><h4>' + $cardTitle + '</h4>' + $cardBody + '</div></div>'
            $back = '<div class="feature-card feature-card-back">' + (Render-FlipBackContent $flipSources $card.Title) + '</div>'
            $modeAttr = if ($flipMode) { ' data-flip-mode="' + (Escape-HtmlAttribute $flipMode) + '"' } else { '' }
            $overlayAttr = if ($flipOverlaySize) { ' data-flip-overlay-size="' + (Escape-HtmlAttribute $flipOverlaySize) + '"' } else { '' }
            $primarySrc = if ($flipSources.Count -gt 0) { $flipSources[0] } else { '' }
            $imgAttr = ' data-flip-image="' + (Escape-HtmlAttribute $primarySrc) + '" data-flip-images="' + (Escape-HtmlAttribute (Get-FlipImagesJson $flipSources)) + '" data-flip-alt="' + (Escape-HtmlAttribute $card.Title) + '"'
            '<div class="feature-card-flip fragment" role="button" tabindex="0"' + $modeAttr + $overlayAttr + $imgAttr + ' aria-label="' + (Escape-HtmlAttribute ('Mostrar imagen de ' + $card.Title)) + '"><div class="feature-card-flip-inner">' + $front + $back + '</div></div>'
        }
        elseif ($link) {
            if ($link.StartsWith('#')) {
                $scrollTarget = $link.Substring(1)
                '<div class="feature-card-link fragment" role="button" tabindex="0" data-scroll-target="' + (Escape-HtmlAttribute $scrollTarget) + '">' + $inner + '</div>'
            }
            else {
                '<a class="feature-card-link fragment" href="' + (Escape-HtmlAttribute $link) + '" target="_blank" rel="noopener noreferrer">' + $inner + '</a>'
            }
        }
        else {
            '<div class="feature-card fragment"><h4>' + (Convert-InlineMarkdown $card.Title) + '</h4>' + (Render-TextLines $contentLines '') + '</div>'
        }
    }
    $gridClasses = New-Object System.Collections.Generic.List[string]
    $gridClasses.Add('cards-grid')

    $cols = 0
    if ([int]::TryParse($colsAttr, [ref]$cols) -and $cols -ge 1 -and $cols -le 6) {
        $gridClasses.Add('cols-' + $cols)
    }

    if ($compactAttr -match '^(?i:true|1|yes|compact)$') {
        $gridClasses.Add('compact')
    }

    return '<div class="' + (($gridClasses.ToArray()) -join ' ') + '">' + ($cardHtml -join '') + '</div>'
}

function Render-Gallery([string]$Raw) {
    $tagLine = ((Normalize-Newlines $Raw) -split "`n")[0]
    $rowSpec = Get-AttributeValue $tagLine 'rows'
    $rowCounts = @()
    if ($rowSpec) {
        $rowCounts = @(
            foreach ($token in @($rowSpec.Split(','))) {
                $trimmed = $token.Trim()
                $parsed = 0
                if ([int]::TryParse($trimmed, [ref]$parsed) -and $parsed -gt 0) {
                    $parsed
                }
            }
        )
    }
    $lines = Get-WidgetInnerLines $Raw 'gallery'
    $items = foreach ($line in $lines) {
        $trim = $line.Trim()
        if (-not $trim) { continue }

        $isFlipDirective = $false
        $parts = @()
        if ($trim -match '^\[FlipImage:\s*(.+?)\s*\]$') {
            $isFlipDirective = $true
            $parts = @($matches[1].Split('|') | ForEach-Object { $_.Trim() })
        }
        else {
            $parts = @($trim.Split('|') | ForEach-Object { $_.Trim() })
        }

        if ($parts.Count -eq 0 -or -not $parts[0]) { continue }

        $path = $parts[0]
        $label = if (-not $isFlipDirective -and $parts.Count -gt 1) { $parts[1] } else { '' }
        $flipPaths = New-Object System.Collections.Generic.List[string]
        $flipMode = ''
        $flipOverlaySize = ''
        $flipFrontSize = ''
        $flipFrontScale = ''
        $startIndex = if ($isFlipDirective) { 1 } else { 2 }

        if ($isFlipDirective -and $parts.Count -gt 1) {
            $second = $parts[1]
            $secondResizePercent = Get-FlipResizePercent $second
            if (($second -match '^(?i)resize$') -or $secondResizePercent) {
                $flipMode = 'resize'
                if ($secondResizePercent) { $flipOverlaySize = $secondResizePercent }
                $startIndex = 2
            }
            elseif ($second -match '^(?i)(flip|back)\s*:\s*(.+)$') {
                foreach ($candidate in @($matches[2].Trim().Split(','))) {
                    $trimmed = $candidate.Trim()
                    if ($trimmed) { $flipPaths.Add($trimmed) }
                }
                $startIndex = 2
            }
            elseif (Test-ImagePath $second) {
                $flipPaths.Add($second)
                $startIndex = 2
            }
            else {
                $label = $second
                $startIndex = 2
            }
        }

        if ($parts.Count -gt $startIndex) {
            foreach ($opt in $parts[$startIndex..($parts.Count - 1)]) {
                if (-not $opt) { continue }
                if ($opt -match '^(?i)flip\s*:\s*(.+)$') {
                    foreach ($candidate in @($matches[1].Trim().Split(','))) {
                        $trimmed = $candidate.Trim()
                        if ($trimmed) { $flipPaths.Add($trimmed) }
                    }
                    continue
                }
                if ($opt -match '^(?i)back\s*:\s*(.+)$') {
                    foreach ($candidate in @($matches[1].Trim().Split(','))) {
                        $trimmed = $candidate.Trim()
                        if ($trimmed) { $flipPaths.Add($trimmed) }
                    }
                    continue
                }
                $resizePercent = Get-FlipResizePercent $opt
                if (($opt -eq 'resize') -or ($opt -eq 'Resize') -or $resizePercent) {
                    $flipMode = 'resize'
                    if ($resizePercent) { $flipOverlaySize = $resizePercent }
                    continue
                }
                $frontPercent = Get-FlipFrontPercent $opt
                if ($frontPercent) {
                    $flipFrontSize = $frontPercent
                    continue
                }
                $frontScale = Get-FlipFrontScale $opt
                if ($frontScale) {
                    $flipFrontScale = $frontScale
                    continue
                }
                if ($isFlipDirective -and -not $label) {
                    $label = $opt
                    continue
                }
                if ($isFlipDirective -and (Test-ImagePath $opt)) {
                    $flipPaths.Add($opt)
                }
            }
        }

        if ($isFlipDirective -and $flipPaths.Count -eq 0) {
            $flipPaths.Add($path)
        }

        $src = if ($script:StandaloneMode) { Convert-FileToDataUri $path } else { $path }

        if ($flipPaths.Count -gt 0) {
            $flipSources = @(
                foreach ($flipPath in $flipPaths) {
                    if ($script:StandaloneMode) { Convert-FileToDataUri $flipPath } else { $flipPath }
                }
            )
            $modeAttr = if ($flipMode) { ' data-flip-mode="' + (Escape-HtmlAttribute $flipMode) + '"' } else { '' }
            $overlayAttr = if ($flipOverlaySize) { ' data-flip-overlay-size="' + (Escape-HtmlAttribute $flipOverlaySize) + '"' } else { '' }
            $frontStyleParts = New-Object System.Collections.Generic.List[string]
            if ($flipFrontSize) { $frontStyleParts.Add('--flip-front-size:' + (Escape-HtmlAttribute $flipFrontSize)) }
            if ($flipFrontScale -and -not $flipFrontSize) { $frontStyleParts.Add('--flip-front-size:' + (Escape-HtmlAttribute $flipFrontScale)) }
            $frontSizeAttr = if ($frontStyleParts.Count -gt 0) { ' style="' + (($frontStyleParts.ToArray()) -join ';') + ';"' } else { '' }
            $primarySrc = if ($flipSources.Count -gt 0) { $flipSources[0] } else { '' }
            $attrs = ' data-flip-image="' + (Escape-HtmlAttribute $primarySrc) + '" data-flip-images="' + (Escape-HtmlAttribute (Get-FlipImagesJson $flipSources)) + '" data-flip-alt="' + (Escape-HtmlAttribute $label) + '"'
            '<div class="paper-item paper-item-flip fragment" role="button" tabindex="0"' + $modeAttr + $overlayAttr + $attrs + '><div class="paper-item-flip-inner"><div class="paper-item-face paper-item-front"' + $frontSizeAttr + '><img src="' + (Escape-HtmlAttribute $src) + '" alt="' + (Escape-HtmlAttribute $label) + '"><span>' + (Convert-InlineMarkdown $label) + '</span></div><div class="paper-item-face paper-item-back">' + (Render-FlipBackContent $flipSources $label) + '<span>' + (Convert-InlineMarkdown $label) + '</span></div></div></div>'
        }
        else {
            '<div class="paper-item fragment"><img src="' + (Escape-HtmlAttribute $src) + '" alt="' + (Escape-HtmlAttribute $label) + '"><span>' + (Convert-InlineMarkdown $label) + '</span></div>'
        }
    }

    if ($rowCounts.Count -gt 0 -and $items.Count -gt 0) {
        $rows = New-Object System.Collections.Generic.List[string]
        $cursor = 0

        foreach ($count in $rowCounts) {
            if ($cursor -ge $items.Count) { break }
            $take = [Math]::Min($count, $items.Count - $cursor)
            $end = $cursor + $take - 1
            $rowItems = @($items[$cursor..$end])
            $rows.Add('<div class="papers-gallery-row">' + ($rowItems -join '') + '</div>')
            $cursor = $end + 1
        }

        if ($cursor -lt $items.Count) {
            $rows.Add('<div class="papers-gallery-row">' + (@($items[$cursor..($items.Count - 1)]) -join '') + '</div>')
        }

        return '<div class="papers-gallery papers-gallery-rows">' + ($rows.ToArray() -join '') + '</div>'
    }

    return '<div class="papers-gallery">' + ($items -join '') + '</div>'
}

function Render-Links([string]$Raw) {
    $lines = Get-WidgetInnerLines $Raw 'links'
    $items = foreach ($line in $lines) {
        $trim = $line.Trim()
        if (-not $trim) { continue }
        $parts = @($trim.Split('|', 3) | ForEach-Object { $_.Trim() })
        $url = $parts[0]
        $title = if ($parts.Count -gt 1) { $parts[1] } else { $parts[0] }
        $desc = if ($parts.Count -gt 2) { $parts[2] } else { '' }
        '<a href="' + (Escape-Html $url) + '" target="_blank" class="live-link-card"><div class="ll-img"></div><div class="ll-content"><p class="ll-title">' + (Convert-InlineMarkdown $title) + '</p><p class="ll-desc">' + (Convert-InlineMarkdown $desc) + '</p></div></a>'
    }
    return '<div class="live-links-container">' + ($items -join '') + '</div>'
}

function Render-Alert([string]$Raw) {
    $type = Get-AttributeValue ($Raw -split "`n")[0] 'type'
    $innerLines = Get-WidgetInnerLines $Raw 'alert'
    $border = switch ($type) {
        'warning' { '#f39c12' }
        'success' { '#27ae60' }
        'info' { '#3498db' }
        default { '#c0392b' }
    }
    return '<div class="alert-box fragment" style="border-left-color: ' + $border + ';">' + (Render-TextLines $innerLines '') + '</div>'
}

function Render-Table([string[]]$Lines) {
    [object[]]$Lines = @($Lines)
    if ($Lines.Length -lt 2) { return '' }
    $rows = foreach ($line in $Lines) {
        $trim = $line.Trim()
        if ($trim -match '^\|\s*-') { continue }
        $cells = @($trim.Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        ,$cells
    }
    if ($rows.Count -lt 2) { return '' }
    $header = $rows[0]
    $bodyRows = $rows[1..($rows.Count - 1)]
    $thead = '<thead><tr>' + (($header | ForEach-Object { '<th>' + (Convert-InlineMarkdown $_) + '</th>' }) -join '') + '</tr></thead>'
    $tbodyRows = foreach ($row in $bodyRows) {
        $highlight = $false
        $tds = foreach ($cell in $row) {
            $clean = $cell -replace '\*\*\[HIGHLIGHT\]\*\*\s*', ''
            if ($cell -match '\[HIGHLIGHT\]') { $highlight = $true }
            '<td>' + (Convert-InlineMarkdown $clean) + '</td>'
        }
        $classAttr = if ($highlight) { ' class="row-highlight"' } else { '' }
        '<tr' + $classAttr + '>' + ($tds -join '') + '</tr>'
    }
    return '<table class="reveal-table">' + $thead + '<tbody>' + ($tbodyRows -join '') + '</tbody></table>'
}

function Render-Map([string]$TagLine) {
    $explicitId = Get-AttributeValue $TagLine 'id'
    if ($explicitId) { $mapId = [int]$explicitId } else { $script:MapCounter++; $mapId = $script:MapCounter }
    if ($mapId -gt $script:MapCounter) { $script:MapCounter = $mapId }
    if ($script:MapConfigs | Where-Object { $_.Id -eq $mapId }) {
        throw "ID de mapa duplicado: $mapId. Usa un ID distinto para cada mapa."
    }
    $dataPath = Get-AttributeValue $TagLine 'data' 'data/ejemplo.json'
    $defaultRegion = Get-AttributeValue $TagLine 'default' 'Spain'
    $inlineData = $null
    if ($script:StandaloneMode -or $script:InlineMapDataMode) {
        $inlineData = Read-FileUtf8 (Resolve-RepoFile $dataPath)
        $null = ConvertFrom-Json -InputObject $inlineData -ErrorAction Stop
    }
    $script:MapConfigs.Add([pscustomobject]@{ Id = $mapId; DataPath = $dataPath; DefaultRegion = $defaultRegion; InlineData = $inlineData })
    $defaultDisplay = (Convert-InlineMarkdown $defaultRegion).ToUpper()
    $mapPanelHtml = if ($script:StandaloneMode) {
@"
    <div id="map-$mapId" class="map-panel offline-map-panel">
        <div class="offline-map-shell">
            <div class="offline-map-title">Vista local interactiva</div>
            <p class="offline-map-copy">Selecciona una región para consultar sus indicadores. Esta vista funciona sin conexión.</p>
            <div id="offline-map-grid-$mapId" class="offline-map-grid"></div>
        </div>
    </div>
"@
    }
    else {
        '<div id="map-' + $mapId + '" class="map-panel"></div>'
    }
    $chartHtml = if ($script:StandaloneMode) {
        '<div id="stageChart-' + $mapId + '" class="chart-fallback-ring" aria-label="Distribución de estadiajes"></div>'
    }
    else {
        '<canvas id="stageChart-' + $mapId + '"></canvas>'
    }
    return @"
<div class="map-container">
$mapPanelHtml
    <div class="map-sidebar">
        <div id="region-name-$mapId" class="region-name">$defaultDisplay</div>
        <div class="stat-box"><div style="font-size: 0.7em; color: #777;">PREVAL&#200;NCIA ESTIMADA</div><div id="prev-val-$mapId" class="stat-val">--</div></div>
        <div class="stat-box"><div style="font-size: 0.7em; color: #777;">INFRADIAGN&#210;STIC</div><div id="u-diag-pct-$mapId" style="font-weight: bold;">--</div><div class="u-diag-bar"><div id="u-diag-fill-$mapId" class="u-diag-fill" style="width: 0%;"></div></div></div>
        <div><div style="font-size: 0.7em; color: #777; margin-bottom: 5px;">DISTRIBUCI&#211; D'ESTADIATGES (%)</div><div class="chart-box"><div class="chart-canvas-wrap">$chartHtml</div><div id="chart-legend-$mapId" class="chart-legend"></div></div></div>
        <div style="font-size: 0.7em; color: var(--accent); margin-bottom: 5px;">Retr&#224;s diagn&#242;stic: <span id="delay-val-$mapId">N/D</span></div>
        <div style="height: 180px; overflow-y: auto; border: 1px solid #eee; background: #fafafa; border-radius: 4px;"><table style="font-size: 0.45em; width: 100%; border-collapse: collapse;"><thead style="position: sticky; top: 0; background: var(--maroon); color: white;"><tr><th style="padding: 2px; text-align: left;">Pa&#237;s</th><th style="padding: 2px; text-align: center;">CKD</th><th style="padding: 2px; text-align: center;">Infra.</th><th style="padding: 2px; text-align: center;">Ret.</th></tr></thead><tbody id="data-table-body-$mapId"></tbody></table></div>
    </div>
</div>
"@
}

function Render-Segments([object[]]$Segments) {
    $html = New-Object System.Collections.Generic.List[string]
    foreach ($segment in $Segments) {
        switch ($segment.Type) {
            'text' { $html.Add((Render-TextLines $segment.Lines)) }
            'kpi' { $html.Add((Render-Kpi $segment.Content)) }
            'split' { $html.Add((Render-Split $segment.Content)) }
            'tabs' { $html.Add((Render-Tabs $segment.Content)) }
            'accordion' { $html.Add((Render-Accordion $segment.Content)) }
            'timeline' { $html.Add((Render-Timeline $segment.Content)) }
            'cards' { $html.Add((Render-Cards $segment.Content)) }
            'gallery' { $html.Add((Render-Gallery $segment.Content)) }
            'links' { $html.Add((Render-Links $segment.Content)) }
            'alert' { $html.Add((Render-Alert $segment.Content)) }
            'table' { $html.Add((Render-Table $segment.Lines)) }
            'map' { $html.Add((Render-Map $segment.Content)) }
        }
    }
    return ($html -join "`n")
}

function Extract-SlideSources([string[]]$Lines) {
    [object[]]$Lines = @($Lines)
    $contentLines = New-Object System.Collections.Generic.List[string]
    $sources = New-Object System.Collections.Generic.List[string]

    foreach ($line in $Lines) {
        $trim = ([string]$line).Trim()

        if ($trim -match '^\[Fuente(?:s|\d+)?\s*:\s*(.*)\]$') {
            $source = $matches[1].Trim().Trim('"')
            if ($source) { $sources.Add($source) }
            continue
        }

        if ($trim -match '^\[Fuente(?:s|\d+)?\]\s*"?(.+?)"?$') {
            $source = $matches[1].Trim().Trim('"')
            if ($source) { $sources.Add($source) }
            continue
        }

        $contentLines.Add($line)
    }

    return [pscustomobject]@{
        ContentLines = @($contentLines)
        Sources = @($sources)
    }
}

function Render-Sources([string[]]$Sources) {
    [object[]]$Sources = @($Sources)
    if ($Sources.Length -eq 0) { return '' }

    $sizeClass = if ($Sources.Length -ge 7) {
        ' size-xsmall'
    }
    elseif ($Sources.Length -ge 5) {
        ' size-small'
    }
    else {
        ' size-normal'
    }

    $rows = foreach ($source in $Sources) {
        '<div class="slide-source-item">' + (Convert-InlineMarkdown $source) + '</div>'
    }

    return '<div class="slide-sources' + $sizeClass + '">' + ($rows -join '') + '</div>'
}

function Render-CoverOrClosing([string]$Block, [bool]$IsFirstBlock) {
    $lines = @(((Normalize-Newlines $Block) -split "`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $mainTitle = if ($lines[0] -match '^#\s+(.+)$') { $matches[1] } else { 'Presentaci&#243;n' }
    $subtitle = ""
    if ($lines.Count -gt 1 -and $lines[1] -match '^##\s+(.+)$') { $subtitle = $matches[1] }

    if ($IsFirstBlock) {
        return '<section style="text-align: center; padding-top: 15vh;"><h3>' + (Convert-InlineMarkdown $mainTitle) + '</h3><h1>' + (Convert-InlineMarkdown $subtitle) + '</h1><div class="hr-soft" style="margin: 30px auto; width: 30%;"></div></section>'
    }

    return '<section style="text-align: center; padding-top: 15vh;"><h1>' + (Convert-InlineMarkdown $mainTitle) + '</h1><p>' + (Convert-InlineMarkdown $subtitle) + '</p><a href="#/0" class="btn-primary" style="margin-top: 20px;">Volver al inicio</a></section>'
}

function Build-Slides([string[]]$Blocks) {
    [object[]]$Blocks = @($Blocks)
    $slides = New-Object System.Collections.Generic.List[string]
    for ($index = 0; $index -lt $Blocks.Length; $index++) {
        $block = $Blocks[$index]
        $lines = @(((Normalize-Newlines $block) -split "`n") | ForEach-Object { $_.TrimEnd() })
        $nonEmptyLines = @($lines | Where-Object { $_.Trim() -ne '' })
        if ($nonEmptyLines.Count -eq 0) { continue }
        $firstLine = $nonEmptyLines[0]

        if ($firstLine.Trim() -match '^<portada\b') {
            $slides.Add((Render-Portada $block))
            continue
        }

        if ($firstLine.Trim() -match '^#\s+') {
            $slides.Add((Render-CoverOrClosing $block ($index -eq 0)))
            continue
        }

        $hasTitle = $firstLine.Trim() -match '^##\s+(.+)$'
        $title = if ($hasTitle) { $matches[1] } else { '' }
        $firstLineIndex = [Array]::IndexOf($lines, $firstLine)
        if ($hasTitle) {
            $bodyLines = if ($firstLineIndex -ge 0 -and $firstLineIndex -lt ($lines.Count - 1)) { $lines[($firstLineIndex + 1)..($lines.Count - 1)] } else { @() }
        }
        else {
            $bodyLines = $lines
        }
        $splitBody = Extract-SlideSources $bodyLines
        $segments = Parse-Segments $splitBody.ContentLines
        $bodyHtml = Render-Segments $segments
        $sourcesHtml = Render-Sources $splitBody.Sources
        $titleHtml = if ($title) { '<h2>' + (Convert-InlineMarkdown $title) + '</h2>' } else { '' }
        $slides.Add("<section><div class=`"slide-content`">$titleHtml$bodyHtml$sourcesHtml</div></section>")
    }
    return ($slides -join "`n`n")
}

function Build-GeneratedJs {
    $lines = New-Object System.Collections.Generic.List[string]

    if ($script:TabGroupCounter -gt 0) {
        $lines.Add(@'
function switchTab(group, index) {
    const container = document.querySelector(`[data-tab-group="${group}"]`);
    if (!container) return;
    const btns = container.querySelectorAll('.tab-btn');
    const contents = container.querySelectorAll('.tab-content');
    btns.forEach((btn) => btn.classList.remove('active'));
    contents.forEach((content) => content.classList.remove('active'));
    btns[index].classList.add('active');
    document.getElementById(`tab-${group}-${index}`).classList.add('active');
}
'@)
        for ($i = 1; $i -le $script:TabGroupCounter; $i++) {
            $lines.Add("function switchTab$i(index) { switchTab($i, index); }")
        }
    }

    if ($script:AccordionGroupCounter -gt 0) {
        $lines.Add(@"
function toggleAcc(el) {
    el.parentElement.classList.toggle('open');
}

function setAccordionOpenState(item, shouldOpen) {
    if (!item) return;
    item.classList.toggle('open', !!shouldOpen);
}

function resetAccordion(container) {
    if (!container) return;
    const items = container.querySelectorAll('.acc-item');
    items.forEach((item) => {
        const shouldOpen = item.getAttribute('data-initial-open') === 'true';
        setAccordionOpenState(item, shouldOpen);
    });
}

function closeAccordion(container) {
    if (!container) return;
    container.querySelectorAll('.acc-item.open').forEach((item) => {
        setAccordionOpenState(item, false);
    });
}

function syncAccordionStateForSlide(slide) {
    if (!slide) return;
    const accordions = slide.querySelectorAll('.accordion');
    if (!accordions.length) return;

    const hasVisibleOutsideAccordion = Array.from(slide.querySelectorAll('.fragment.visible'))
        .some((fragment) => !fragment.closest('.accordion'));

    accordions.forEach((container) => {
        if (hasVisibleOutsideAccordion) {
            closeAccordion(container);
            return;
        }
        resetAccordion(container);
    });
}

if (window.Reveal && typeof Reveal.on === 'function') {
    Reveal.on('ready', () => {
        syncAccordionStateForSlide(Reveal.getCurrentSlide());
    });

    Reveal.on('slidechanged', (event) => {
        syncAccordionStateForSlide(event.currentSlide);
    });

    Reveal.on('fragmentshown', (event) => {
        const fragment = event.fragment;
        if (!fragment || fragment.closest('.accordion')) return;
        syncAccordionStateForSlide(Reveal.getCurrentSlide());
    });

    Reveal.on('fragmenthidden', () => {
        syncAccordionStateForSlide(Reveal.getCurrentSlide());
    });
}
"@)
        for ($i = 1; $i -le $script:AccordionGroupCounter; $i++) {
            $lines.Add("function toggleAcc$i(el) { toggleAcc(el); }")
        }
    }

    if ($script:MapConfigs.Count -gt 0) {
        $mapConfigJson = (($script:MapConfigs | ForEach-Object {
            $dataPathValue = if ($script:StandaloneMode -or $script:InlineMapDataMode) { 'null' } else { '"' + ($_.DataPath.Replace('\', '/')) + '"' }
            $parts = @(
                '{ id: ' + $_.Id
                ('dataPath: ' + $dataPathValue)
                'defaultRegion: "' + (Escape-JsString $_.DefaultRegion) + '"'
            )
            if (($script:StandaloneMode -or $script:InlineMapDataMode) -and $_.InlineData) {
                $parts += 'inlineData: ' + $_.InlineData
            }
            ($parts -join ', ') + ' }'
        }) -join ",`n")
        $dataPromiseJs = if ($script:StandaloneMode -or $script:InlineMapDataMode) { 'Promise.resolve(config.inlineData)' } else { 'fetch(config.dataPath).then((response) => response.json())' }
        $mapJs = if ($script:StandaloneMode) {
@'
const mapConfigs = [
__MAP_CONFIGS__
];
const mapStates = {};

function getColor(value) {
    return value > 16 ? '#800026' : value > 14 ? '#BD0026' : value > 12 ? '#E31A1C' : value > 10 ? '#FC4E2A' : '#FD8D3C';
}

function renderLegend(targetId, stages) {
    const colors = ['#82ccdd', '#f8c291', '#e77f67', '#eb2f06', '#1e272e'];
    const labels = ['G1-2', 'G3a', 'G3b', 'G4', 'G5'];
    document.getElementById(targetId).innerHTML = labels.map((label, i) => `
        <div style="display:flex;align-items:center;gap:4px;">
            <span style="width:8px;height:8px;background:${colors[i]};border-radius:1px;"></span>
            <span style="flex:1">${label}</span>
            <strong style="color:var(--maroon)">${stages[i]}%</strong>
        </div>
    `).join('');
}

function renderFallbackChart(targetId, stages) {
    const target = document.getElementById(targetId);
    if (!target) return;
    const colors = ['#82ccdd', '#f8c291', '#e77f67', '#eb2f06', '#1e272e'];
    const total = stages.reduce((sum, value) => sum + value, 0) || 1;
    let offset = 0;
    const radius = 26;
    const circumference = 2 * Math.PI * radius;
    const circles = stages.map((value, index) => {
        const length = circumference * (value / total);
        const circle = `<circle cx="32" cy="32" r="${radius}" fill="none" stroke="${colors[index]}" stroke-width="12" stroke-dasharray="${length} ${circumference - length}" stroke-dashoffset="${-offset}" stroke-linecap="butt"></circle>`;
        offset += length;
        return circle;
    }).join('');
    target.innerHTML = `<svg viewBox="0 0 64 64" aria-hidden="true"><circle cx="32" cy="32" r="${radius}" fill="none" stroke="#f0f2f6" stroke-width="12"></circle>${circles}</svg><div class="chart-fallback-center">KDIGO</div>`;
}

function buildMapTable(id, data) {
    const tbody = document.getElementById(`data-table-body-${id}`);
    if (!tbody) return;
    tbody.innerHTML = '';
    Object.keys(data)
        .sort((a, b) => (data[b].val || 0) - (data[a].val || 0))
        .forEach((country) => {
            const stats = data[country];
            const row = document.createElement('tr');
            row.style.borderBottom = '1px solid #eee';
            row.style.cursor = 'pointer';
            row.innerHTML = `<td style="padding:2px;">${country}</td><td style="padding:2px;text-align:center;">${stats.val}%</td><td style="padding:2px;text-align:center;">${stats.underdiag ? `${stats.underdiag}%` : '-'}</td><td style="padding:2px;text-align:center;">${stats.delay || '-'}</td>`;
            row.onmouseover = () => { row.style.backgroundColor = '#fff5f5'; };
            row.onmouseout = () => { row.style.backgroundColor = 'transparent'; };
            row.onclick = () => updateMapUI(id, country);
            tbody.appendChild(row);
        });
}

function syncOfflineRegionSelection(id, activeRegion) {
    const grid = document.getElementById(`offline-map-grid-${id}`);
    if (!grid) return;
    grid.querySelectorAll('.offline-region-chip').forEach((chip) => {
        chip.classList.toggle('active', chip.getAttribute('data-region') === activeRegion);
    });
}

function renderOfflineRegionGrid(id, data) {
    const grid = document.getElementById(`offline-map-grid-${id}`);
    if (!grid) return;
    const entries = Object.entries(data).sort((a, b) => (b[1].val || 0) - (a[1].val || 0));
    grid.innerHTML = entries.map(([country, stats]) => `
        <button type="button" class="offline-region-chip" data-region="${country}" style="--chip-color:${getColor(stats.val || 0)}">
            <span class="offline-region-chip-name">${country}</span>
            <span class="offline-region-chip-meta">${stats.val}% CKD</span>
        </button>
    `).join('');
    grid.querySelectorAll('.offline-region-chip').forEach((chip) => {
        chip.addEventListener('click', () => updateMapUI(id, chip.getAttribute('data-region')));
    });
}

function updateMapUI(id, name) {
    const state = mapStates[id];
    const data = state.stats[name];
    if (!data) return;
    if (state.lastRegion === name) return;
    state.lastRegion = name;
    document.getElementById(`region-name-${id}`).innerText = name.toUpperCase();
    document.getElementById(`prev-val-${id}`).innerText = `${data.val}%`;
    document.getElementById(`delay-val-${id}`).innerText = data.delay || 'N/D';
    document.getElementById(`u-diag-pct-${id}`).innerText = data.underdiag ? `${data.underdiag}%` : 'N/D';
    document.getElementById(`u-diag-fill-${id}`).style.width = `${data.underdiag || 0}%`;
    renderLegend(`chart-legend-${id}`, data.stages || [0, 0, 0, 0, 0]);
    renderFallbackChart(`stageChart-${id}`, data.stages || [0, 0, 0, 0, 0]);
    syncOfflineRegionSelection(id, name);
}

function initStandaloneMap(config) {
    const state = mapStates[config.id];
    if (state.initialized) return;
    state.initialized = true;
    state.stats = config.inlineData || {};
    buildMapTable(config.id, state.stats);
    renderOfflineRegionGrid(config.id, state.stats);
    const regions = Object.keys(state.stats);
    if (!regions.length) return;
    const firstRegion = state.stats[config.defaultRegion] ? config.defaultRegion : regions[0];
    updateMapUI(config.id, firstRegion);
}

function ensureStandaloneMapsForSlide(slide) {
    if (!slide) return;
    mapConfigs.forEach((config) => {
        if (slide.querySelector(`#map-${config.id}`)) {
            initStandaloneMap(config);
        }
    });
}

mapConfigs.forEach((config) => {
    mapStates[config.id] = { initialized: false, stats: {}, lastRegion: null };
});

if (window.Reveal && typeof Reveal.on === 'function') {
    Reveal.on('ready', () => {
        ensureStandaloneMapsForSlide(Reveal.getCurrentSlide());
    });

    Reveal.on('slidechanged', (event) => {
        ensureStandaloneMapsForSlide(event.currentSlide);
    });
}
else {
    document.addEventListener('DOMContentLoaded', () => {
        mapConfigs.forEach((config) => initStandaloneMap(config));
    });
}
'@
        }
        else {
@'
const mapConfigs = [
__MAP_CONFIGS__
];
const mapStates = {};
Chart.register(ChartDataLabels);

function getColor(value) {
    return value > 16 ? '#800026' : value > 14 ? '#BD0026' : value > 12 ? '#E31A1C' : value > 10 ? '#FC4E2A' : '#FD8D3C';
}

function renderLegend(targetId, stages) {
    const colors = ['#82ccdd', '#f8c291', '#e77f67', '#eb2f06', '#1e272e'];
    const labels = ['G1-2', 'G3a', 'G3b', 'G4', 'G5'];
    document.getElementById(targetId).innerHTML = labels.map((label, i) => `
        <div style="display:flex;align-items:center;gap:4px;">
            <span style="width:8px;height:8px;background:${colors[i]};border-radius:1px;"></span>
            <span style="flex:1">${label}</span>
            <strong style="color:var(--maroon)">${stages[i]}%</strong>
        </div>
    `).join('');
}

function createStageChart(id) {
    return new Chart(document.getElementById(`stageChart-${id}`).getContext('2d'), {
        type: 'doughnut',
        data: {
            labels: ['G1-2', 'G3a', 'G3b', 'G4', 'G5'],
            datasets: [{ data: [45, 25, 15, 10, 5], backgroundColor: ['#82ccdd', '#f8c291', '#e77f67', '#eb2f06', '#1e272e'], borderWidth: 1, borderColor: '#fff' }]
        },
        options: {
            animation: false,
            maintainAspectRatio: false,
            cutout: '50%',
            interaction: { mode: 'nearest', intersect: true },
            plugins: { legend: { display: false }, tooltip: { enabled: true }, datalabels: { color: '#fff', font: { weight: 'bold', size: 9 }, formatter: (val) => val > 5 ? `${val}%` : '' } }
        }
    });
}

function updateMapUI(id, name) {
    const state = mapStates[id];
    const data = state.stats[name];
    if (!data) return;
    if (state.lastRegion === name) return;
    state.lastRegion = name;
    document.getElementById(`region-name-${id}`).innerText = name.toUpperCase();
    document.getElementById(`prev-val-${id}`).innerText = `${data.val}%`;
    document.getElementById(`delay-val-${id}`).innerText = data.delay || 'N/D';
    document.getElementById(`u-diag-pct-${id}`).innerText = data.underdiag ? `${data.underdiag}%` : 'N/D';
    document.getElementById(`u-diag-fill-${id}`).style.width = `${data.underdiag || 0}%`;
    if (state.chart) {
        state.chart.data.datasets[0].data = data.stages;
        state.chart.update('none');
    }
    renderLegend(`chart-legend-${id}`, data.stages);
}

function buildMapTable(id, data) {
    const tbody = document.getElementById(`data-table-body-${id}`);
    tbody.innerHTML = '';
    Object.keys(data).forEach((country) => {
        const stats = data[country];
        const row = document.createElement('tr');
        row.style.borderBottom = '1px solid #eee';
        row.style.cursor = 'pointer';
        row.innerHTML = `<td style="padding:2px;">${country}</td><td style="padding:2px;text-align:center;">${stats.val}%</td><td style="padding:2px;text-align:center;">${stats.underdiag ? `${stats.underdiag}%` : '-'}</td><td style="padding:2px;text-align:center;">${stats.delay || '-'}</td>`;
        row.onmouseover = () => { row.style.backgroundColor = '#fff5f5'; };
        row.onmouseout = () => { row.style.backgroundColor = 'transparent'; };
        row.onclick = () => updateMapUI(id, country);
        tbody.appendChild(row);
    });
}

function initGeoLayer(map, id, stats) {
    return fetch('https://raw.githubusercontent.com/datasets/geo-boundaries-world-110m/master/countries.geojson')
        .then((response) => response.json())
        .then((geoData) => {
            const layer = L.geoJson(geoData, {
                style: (feature) => ({ fillColor: stats[feature.properties.name] ? getColor(stats[feature.properties.name].val) : '#eee', weight: 1, color: 'white', fillOpacity: stats[feature.properties.name] ? 0.7 : 0.2 }),
                onEachFeature: (feature, featureLayer) => {
                    if (stats[feature.properties.name]) {
                        featureLayer.on({
                            mouseover: (e) => { e.target.setStyle({ fillOpacity: 0.9, weight: 2 }); updateMapUI(id, feature.properties.name); },
                            mouseout: (e) => layer.resetStyle(e.target)
                        });
                    }
                }
            }).addTo(map);
            return layer;
        });
}

async function initMap(config) {
    const state = mapStates[config.id];
    if (state.initialized || state.loading) return;
    state.loading = true;
    try {
            const data = await __DATA_PROMISE__;
            state.stats = data;
            state.chart = createStageChart(config.id);
            const map = L.map(`map-${config.id}`).setView([48.0, 10.0], 4);
            state.map = map;
            L.tileLayer('https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png', { attribution: '&copy; OpenStreetMap contributors' }).addTo(map);
            setTimeout(() => map.invalidateSize(), 150);
            buildMapTable(config.id, data);
            const firstRegion = data[config.defaultRegion] ? config.defaultRegion : Object.keys(data)[0];
            if (firstRegion) updateMapUI(config.id, firstRegion);
            state.initialized = true;
            if (config.defaultRegion === 'Catalunya') {
                const catalunya = L.circleMarker([41.59, 1.52], { radius: 10, fillColor: '#c0392b', color: '#fff', weight: 2, fillOpacity: 0.9 }).addTo(map);
                catalunya.on('mouseover', () => updateMapUI(config.id, 'Catalunya'));
            }
            try {
                state.layer = await initGeoLayer(map, config.id, data);
            } catch (error) {
                console.warn(`No se pudo cargar la geografía del mapa ${config.id}; los datos siguen disponibles.`, error);
            }
    } catch (error) {
        state.initialized = false;
        if (state.map) { state.map.remove(); state.map = null; }
        if (state.chart) { state.chart.destroy(); state.chart = null; }
        console.error(`Error loading map ${config.id}:`, error);
    } finally {
        state.loading = false;
    }
}

mapConfigs.forEach((config) => {
    mapStates[config.id] = { initialized: false, stats: {}, layer: null, chart: null, map: null, lastRegion: null };
});

function ensureMapsForSlide(slide) {
    if (!slide) return;
    mapConfigs.forEach((config) => {
        if (slide.querySelector(`#map-${config.id}`) && !mapStates[config.id].initialized) {
            initMap(config);
        }
    });
}
Reveal.on('ready', () => ensureMapsForSlide(Reveal.getCurrentSlide()));
Reveal.on('slidechanged', (event) => ensureMapsForSlide(event.currentSlide));
'@
        }
        $lines.Add($mapJs.Replace('__MAP_CONFIGS__', $mapConfigJson).Replace('__DATA_PROMISE__', $dataPromiseJs))
    }

    return ($lines -join "`n`n")
}

function Build-Presentation([string]$InputFile, [string]$OutputFile) {
    $repoRoot = Get-RepoRoot
    $outputFullPath = Join-Path $repoRoot $OutputFile
    $rendered = Render-PresentationHtml -InputFile $InputFile -UseStandaloneMode $Standalone.IsPresent -UseInlineMapDataMode (-not $Standalone.IsPresent)

    Write-FileUtf8 $outputFullPath $rendered
    Build-ExportPackages -InputFile $InputFile -OutputFile $OutputFile
    $modeLabel = if ($Standalone.IsPresent) { 'standalone' } else { 'standard' }
    Write-Host "Generated $OutputFile from $InputFile ($modeLabel)"
}

function Render-PresentationHtml([string]$InputFile, [bool]$UseStandaloneMode, [bool]$UseInlineMapDataMode = $false) {
    $repoRoot = Get-RepoRoot
    $inputFullPath = (Resolve-Path (Join-Path $repoRoot $InputFile)).Path
    $templatePath = Join-Path $repoRoot 'template.html'

    $script:RepoRoot = $repoRoot
    $script:TabGroupCounter = 0
    $script:AccordionGroupCounter = 0
    $script:MapCounter = 0
    $script:MapConfigs = New-Object System.Collections.Generic.List[object]
    $script:StandaloneMode = $UseStandaloneMode
    $script:InlineMapDataMode = $UseInlineMapDataMode
    $script:StandalonePlotlyScriptContent = $null

    $content = Read-FileUtf8 $inputFullPath
    $template = Read-FileUtf8 $templatePath
    $blocks = @(Split-SlideBlocks $content)
    if ($blocks.Count -eq 0) { throw 'El guion está vacío. Añade al menos una diapositiva.' }
    $slidesHtml = Build-Slides $blocks
    $docTitle = if ($blocks[0] -match '^#\s+(.+)$') { $matches[1] } else { [System.IO.Path]::GetFileNameWithoutExtension($InputFile) }
    $docTitle = Escape-Html $docTitle
    $generatedJs = Build-GeneratedJs

    $rendered = $template.Replace('{{TITLE}}', $docTitle)
    $rendered = $rendered.Replace('            <!-- AGENT: INSERT GENERATED SLIDES HERE -->', $slidesHtml)
    if ($script:StandaloneMode) {
        $rendered = Convert-TemplateToStandalone $rendered
    }
    $scriptCloseIndex = $rendered.LastIndexOf('</script>')
    if ($scriptCloseIndex -lt 0) { throw "No se encontro el bloque <script> final en template.html" }
    $rendered = $rendered.Insert($scriptCloseIndex, "`n$generatedJs`n")
    return $rendered
}

function Prepare-CleanDirectory([string]$Path) {
    $exportRoot = [IO.Path]::GetFullPath((Join-Path $script:RepoRoot 'export')).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $target = [IO.Path]::GetFullPath($Path)
    if (-not $target.StartsWith($exportRoot, [StringComparison]::OrdinalIgnoreCase)) {
        throw "La carpeta de exportación debe estar dentro de $exportRoot"
    }
    if (Test-Path -LiteralPath $target) {
        if ((Get-Item -LiteralPath $target -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "La carpeta de exportación no puede ser un enlace: $target"
        }
        Remove-Item -LiteralPath $target -Recurse -Force
    }
    [void](New-Item -ItemType Directory -Path $target -Force)
}

function Get-RelativeFilePath([string]$BaseDirectory, [string]$TargetPath) {
    $separator = [IO.Path]::DirectorySeparatorChar
    $baseUri = [Uri]([IO.Path]::GetFullPath($BaseDirectory).TrimEnd('\', '/') + $separator)
    $targetUri = [Uri]([IO.Path]::GetFullPath($TargetPath))
    return [Uri]::UnescapeDataString($baseUri.MakeRelativeUri($targetUri).ToString())
}

function Copy-DirectoryIfExists([string]$SourcePath, [string]$DestinationRoot) {
    if (-not (Test-Path $SourcePath)) { return }
    Copy-Item -Path $SourcePath -Destination $DestinationRoot -Recurse
}

function Convert-TemplateToExportPackage([string]$Html) {
    $converted = $Html.Replace('<link rel="stylesheet" href="assets/vendor/reveal.css">', '<link rel="stylesheet" href="assets/vendor/reveal.css">')
    $converted = $converted.Replace('<script src="assets/vendor/reveal.js"></script>', '<script src="assets/vendor/reveal.js"></script>')
    return $converted
}

function Rewrite-PlotHtmlForExportPackage([string]$Html, [string]$PlotFilePath, [string]$PackageRoot) {
    $vendorPlotlyPath = Join-Path (Join-Path $PackageRoot 'assets') 'vendor/plotly.min.js'
    $plotDirectory = Split-Path -Path $PlotFilePath -Parent
    $relativePlotlyPath = (Get-RelativeFilePath $plotDirectory $vendorPlotlyPath).Replace('\', '/')
    return [regex]::Replace(
        $Html,
        '<script[^>]+src="(?:https://cdn\.plot\.ly/plotly-[^"]+\.min\.js|(?:\.\./)*assets/vendor/plotly\.min\.js)"[^>]*>\s*</script>',
        '<script src="' + $relativePlotlyPath + '"></script>',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
}

function Get-ExportBaseName([string]$OutputFile) {
    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($OutputFile)
    if ($baseName -match '^(.*?)(?:_standalone)$') {
        return $matches[1]
    }
    return $baseName
}

function Build-ExportPackageVariant([string]$InputFile, [string]$PackageName, [string]$PackageOutputFile, [bool]$UseStandaloneMode) {
    $repoRoot = Get-RepoRoot
    $script:RepoRoot = $repoRoot
    $exportRoot = Join-Path $repoRoot 'export'
    $packageRoot = Join-Path $exportRoot $packageName
    $assetsVendorRoot = Join-Path (Join-Path $packageRoot 'assets') 'vendor'

    if (-not (Test-Path $exportRoot)) {
        [void](New-Item -ItemType Directory -Path $exportRoot -Force)
    }
    Prepare-CleanDirectory $packageRoot
    [void](New-Item -ItemType Directory -Path $assetsVendorRoot -Force)

    $packageHtml = Render-PresentationHtml -InputFile $InputFile -UseStandaloneMode $UseStandaloneMode -UseInlineMapDataMode (-not $UseStandaloneMode)
    if (-not $UseStandaloneMode) {
        $packageHtml = Convert-TemplateToExportPackage $packageHtml
    }
    Write-FileUtf8 (Join-Path $packageRoot $PackageOutputFile) $packageHtml

    Copy-DirectoryIfExists (Join-Path $repoRoot 'data') $packageRoot
    Copy-DirectoryIfExists (Join-Path $repoRoot 'image') $packageRoot

    Write-FileUtf8 (Join-Path $assetsVendorRoot 'reveal.css') (Get-RepoFileContent 'assets/vendor/reveal.css')
    Write-FileUtf8 (Join-Path $assetsVendorRoot 'reveal.js') (Get-RepoFileContent 'assets/vendor/reveal.js')
    Write-FileUtf8 (Join-Path $assetsVendorRoot 'plotly.min.js') (Get-StandalonePlotlyScriptContent)

    $plotsRoot = Join-Path (Join-Path $packageRoot 'data') 'plots'
    if (Test-Path $plotsRoot) {
        Get-ChildItem -Path $plotsRoot -Filter *.html -Recurse | ForEach-Object {
            $plotHtml = Read-FileUtf8 $_.FullName
            $rewritten = Rewrite-PlotHtmlForExportPackage -Html $plotHtml -PlotFilePath $_.FullName -PackageRoot $packageRoot
            Write-FileUtf8 $_.FullName $rewritten
        }
    }
}

function Build-ExportPackages([string]$InputFile, [string]$OutputFile) {
    $baseName = Get-ExportBaseName $OutputFile
    $normalOutputFile = $baseName + '.html'
    $standaloneOutputFile = $baseName + '_standalone.html'

    Build-ExportPackageVariant -InputFile $InputFile -PackageName $baseName -PackageOutputFile $normalOutputFile -UseStandaloneMode $false
    Build-ExportPackageVariant -InputFile $InputFile -PackageName ($baseName + '_standalone') -PackageOutputFile $standaloneOutputFile -UseStandaloneMode $true
}

Build-Presentation -InputFile $InputPath -OutputFile $OutputPath
