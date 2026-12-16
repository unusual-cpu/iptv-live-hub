# parse-sources.ps1 —— 解析 work/sources 下的 m3u / txt 列表，按 URL 去重生成 work/candidates.csv
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)
$ErrorActionPreference = 'Stop'
$work = Join-Path $Root 'work'
$srcDir = Join-Path $work 'sources'
$outFile = Join-Path $work 'candidates.csv'

function Get-Norm([string]$name) {
    $n = $name -replace '\s+', ''
    $n = $n -replace '(?i)(高清|超清|蓝光|标清|HD|FHD|UHD|[24]K|1080P?|720P?|HEVC|H\.?26[45])', ''
    $n = $n -replace '[（(].*?[)）]', ''
    return $n.Trim()
}

$seen = @{}
$all = [System.Collections.Generic.List[object]]::new()

foreach ($f in (Get-ChildItem -LiteralPath $srcDir -File | Where-Object { $_.Extension -in '.m3u', '.m3u8', '.txt' } | Sort-Object Name)) {
    $text = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
    $lines = $text -split "`r?`n"
    $isM3u = ($text -match '#EXTM3U') -or ($text -match '(?m)^#EXTINF')
    $pending = $null
    foreach ($raw in $lines) {
        $t = $raw.Trim()
        if ($t -eq '') { continue }
        if ($isM3u) {
            if ($t -match '^#EXTINF') {
                $g = if ($t -match 'group-title="([^"]*)"') { $Matches[1] } else { '' }
                $n = if ($t -match 'tvg-name="([^"]*)"') { $Matches[1] } else { '' }
                $l = if ($t -match 'tvg-logo="([^"]*)"') { $Matches[1] } else { '' }
                if ($t -match '^#EXTINF:[^,]+,\s*[A-Za-z-]+="') { $disp = ($t -split ',')[-1] } else { $disp = ($t -split ',', 2)[-1] }
                if (-not $n) { $n = $disp }
                $show = if ($disp -and $disp.Trim() -ne '') { $disp.Trim() } else { $n }
                if (-not $show) { $show = $n }
                $pending = [pscustomobject]@{ group = $g; name = $show; logo = $l }
            }
            elseif ($t -notmatch '^#' -and $t -match '^https?://' -and $pending) {
                if (-not $seen.ContainsKey($t)) {
                    $seen[$t] = $true
                    $all.Add([pscustomobject]@{
                        source = $f.Name; group = $pending.group; name = $pending.name; logo = $pending.logo
                        url = $t; nname = (Get-Norm $pending.name)
                    })
                }
                $pending = $null
            }
            continue
        }
        # TXT 风格：频道名,地址1#地址2#...
        if ($t -match '^#') { continue }
        if ($t -match '^[^,]*,#genre#$') { continue }
        if ($t -notmatch ',') { continue }
        $idx = $t.IndexOf(',')
        $name = $t.Substring(0, $idx).Trim()
        $rest = $t.Substring($idx + 1).Trim()
        if ($name -match '^\s*\d+$') { continue }
        if ($name -match '^(更新时间|注意|声明|http)') { continue }
        foreach ($u in ($rest -split '#')) {
            $u = $u.Trim()
            if ($u -notmatch '^https?://') { continue }
            if ($seen.ContainsKey($u)) { continue }
            $seen[$u] = $true
            $all.Add([pscustomobject]@{
                source = $f.Name; group = ''; name = $name; logo = ''; url = $u; nname = (Get-Norm $name)
            })
        }
    }
}

$all | Export-Csv -LiteralPath $outFile -NoTypeInformation -Encoding UTF8
$fileCount = @(Get-ChildItem -LiteralPath $srcDir -File).Count
Write-Host "解析完成：文件 $fileCount 份 -> 去重候选 $($all.Count) 条 / 频道名 $(@($all | Group-Object nname).Count) 个"