# test-sources.ps1 —— 对候选源做多轮可用性 + 播放速度探测，输出 work/speed_summary.csv
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)
$ErrorActionPreference = 'Stop'
$work = Join-Path $Root 'work'
$cs = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'prober2.cs') -Raw
if (-not ('Prober2' -as [type])) { Add-Type -TypeDefinition $cs -Language CSharp }

$roundsTotal = [int]($env:ROUNDS ?? '4'); if ($roundsTotal -lt 3) { $roundsTotal = 3 }
$concFirst = [int]($env:FIRST_CONCURRENCY ?? '192')
$concRe = [int]($env:RECHECK_CONCURRENCY ?? '96')
$maxCand = [int]($env:MAX_CANDIDATES ?? '0')
$waitSec = [int]($env:ROUND_WAIT_SECONDS ?? '30')

# ---------- 1. 过滤待测候选 ----------
$junk = '支持作者|公告|测试|广告位|QQ群|加群|微信|更新时间|免责声明|Geo-blocked|Not24/7|Not24|刷新|示例|Demo|^\s*\d+\s*$|Gecko|Chrome/|Safari|Mozilla|like Gecko'
$dropHosts = 'qingting\.fm|satellitepull\.cnr\.cn|kwimgs\.com|hdslb\.com|douyinvod|newcntv\.qcloudcdn\.com|vd[a-z0-9]*\.bdstatic\.com|vodcdn\.video\.taobao\.com|bizcommon\.alicdn\.com|rescdn\.yishihui\.com|\.mp4(\?|$)|httplive\.slave\.bfgd\.com\.cn'
$excludeSrc = @('kimentanm_yu.m3u', 'kimentanm_ya.m3u', 'kimentanm_yqk.m3u')
$all = @(Import-Csv -LiteralPath (Join-Path $work 'candidates.csv') -Encoding UTF8)
$cand = @($all | Where-Object {
    $_.url -match '^https?://' -and
    $_.url -notmatch '^https?://\[' -and
    $_.source -notin $excludeSrc -and
    $_.url -notmatch $dropHosts -and
    $_.nname -notmatch $junk
})
if ($maxCand -gt 0 -and $cand.Count -gt $maxCand) {
    # 均匀抽样，避免只测到前几个来源
    $step = $cand.Count / $maxCand
    $cand = @(0..($maxCand - 1) | ForEach-Object { $cand[[int]($_ * $step)] })
}
Write-Host "候选总池 $($all.Count) -> 待测 $($cand.Count)（已剔除直播房间/纯 IPv6/音频站/点播片段/垃圾名）"
Write-Host "涉及来源 $(@($cand | Group-Object source).Count) 份，频道名 $(@($cand | Group-Object nname).Count) 个"
$cand | Export-Csv -LiteralPath (Join-Path $work 'candidates_tested.csv') -NoTypeInformation -Encoding UTF8

function Invoke-ProbeRound($items, $tag, $roundFile, $prober, $conc, $chunk) {
    $out = [System.Collections.Generic.List[object]]::new()
    $have = @{}
    if (Test-Path -LiteralPath $roundFile) {
        foreach ($x in @(Import-Csv -LiteralPath $roundFile -Encoding UTF8)) { $out.Add($x); $have[$x.url] = $true }
        Write-Host ("[{0}] 续跑：已有 {1} 条" -f $tag, $out.Count)
    }
    $todo = @($items | Where-Object { -not $have.ContainsKey($_.url) })
    for ($i = 0; $i -lt $todo.Count; $i += $chunk) {
        $take = [Math]::Min($chunk, $todo.Count - $i)
        $slice = @($todo[$i..($i + $take - 1)] | ForEach-Object { $_.url })
        $r = $prober.Run($slice, $conc)
        for ($j = 0; $j -lt $take; $j++) {
            $o = $r[$j]
            $out.Add([pscustomobject]@{
                url = $slice[$j]; ok = [bool]$o.Ok; verdict = $o.Verdict; status = $o.Status
                ttfb = [int]$o.Ttfb; kbps = [Math]::Round([double]$o.Kbps, 1)
                reqkbps = [Math]::Round([double]$o.ReqKbps, 1); ratio = [Math]::Round([double]$o.Ratio, 2)
                dur = [Math]::Round([double]$o.Dur, 2); bytes = $o.Bytes; kind = $o.Kind
            })
        }
        $okc = @($out | Where-Object { $_.ok -eq 'True' -or $_.ok -eq $true }).Count
        Write-Host ("[{0}] {1}/{2}  累计通过 {3}  {4}" -f $tag, [Math]::Min($i + $take, $todo.Count), $todo.Count, $okc, (Get-Date -Format 'HH:mm:ss'))
        $out.ToArray() | Export-Csv -LiteralPath $roundFile -NoTypeInformation -Encoding UTF8
    }
    return $out.ToArray()
}

# ---------- 2. 第 1 轮：全量初筛 ----------
$pFirst = New-Object Prober2 $concFirst
Write-Host "=== 第 1 轮开始：$($cand.Count) 条  并发 $concFirst  $(Get-Date -Format 'HH:mm:ss') ==="
$r1 = @(Invoke-ProbeRound $cand 'R1' (Join-Path $work 'round1.csv') $pFirst $concFirst 400)
$r1ok = @($r1 | Where-Object { $_.ok -eq 'True' -or $_.ok -eq $true })
Write-Host "=== 第 1 轮结束：通过 $($r1ok.Count) / $($r1.Count)  $(Get-Date -Format 'HH:mm:ss') ==="
if ($roundsTotal -eq 1 -or $r1ok.Count -eq 0) { $rounds = 1 } else { $rounds = $roundsTotal }

# ---------- 3. 后续轮次：仅对上一轮通过者复核 ----------
$pRe = New-Object Prober2 $concRe
$passMap = @{}; foreach ($x in $r1ok) { $passMap[$x.url] = $true }
$current = @($cand | Where-Object { $passMap.ContainsKey($_.url) })
for ($rd = 2; $rd -le $rounds; $rd++) {
    if ($rd -gt 2) { Write-Host ("等待 $waitSec 秒..."); Start-Sleep -Seconds $waitSec }
    Write-Host "=== 第 $rd 轮开始：$($current.Count) 条  并发 $concRe  $(Get-Date -Format 'HH:mm:ss') ==="
    $res = @(Invoke-ProbeRound $current "R$rd" (Join-Path $work "round$rd.csv") $pRe $concRe 200)
    $ok = @($res | Where-Object { $_.ok -eq 'True' -or $_.ok -eq $true })
    Write-Host "=== 第 $rd 轮结束：通过 $($ok.Count) / $($res.Count)  $(Get-Date -Format 'HH:mm:ss') ==="
    $pm = @{}; foreach ($x in $ok) { $pm[$x.url] = $true }
    $current = @($current | Where-Object { $pm.ContainsKey($_.url) })
}

# ---------- 4. 汇总 ----------
$roundFiles = @(1..$rounds | ForEach-Object { Join-Path $work "round$_.csv" })
$maps = @{}
for ($rd = 1; $rd -le $rounds; $rd++) {
    $m = @{}
    $f = $roundFiles[$rd - 1]
    if (Test-Path -LiteralPath $f) {
        foreach ($x in @(Import-Csv -LiteralPath $f -Encoding UTF8)) { if ($x.url) { $m[$x.url] = $x } }
    }
    $maps[$rd] = $m
}
$rows = foreach ($x in $cand) {
    $passes = 0; $minT = 99999; $kbpsList = @(); $ratioList = @(); $lastV = ''; $kind = ''; $flags = @()
    for ($rd = 1; $rd -le $rounds; $rd++) {
        $m = $maps[$rd]
        if (-not $m.ContainsKey($x.url)) { $flags += '0'; continue }
        $r = $m[$x.url]
        $isOk = ($r.ok -eq 'True' -or $r.ok -eq $true)
        if ($isOk) {
            $flags += '1'; $passes++
            if ([int]$r.ttfb -gt 0 -and [int]$r.ttfb -lt $minT) { $minT = [int]$r.ttfb }
            if ([double]$r.kbps -gt 0) { $kbpsList += [double]$r.kbps }
            if ([double]$r.ratio -gt 0) { $ratioList += [double]$r.ratio }
            if ($r.kind) { $kind = $r.kind }
        } else { $flags += '0'; $lastV = $r.verdict }
    }
    $medK = 0; if ($kbpsList.Count) { $s = $kbpsList | Sort-Object; $medK = [Math]::Round($s[[int][Math]::Floor($s.Count / 2)], 1) }
    $medR = 0; if ($ratioList.Count) { $s2 = $ratioList | Sort-Object; $medR = [Math]::Round($s2[[int][Math]::Floor($s2.Count / 2)], 2) }
    [pscustomobject]@{
        name = $x.name; nname = $x.nname; group = $x.group; source = $x.source; url = $x.url
        passes = $passes; rounds = $rounds; last_verdict = $lastV
        min_ttfb = $(if ($minT -eq 99999) { 0 } else { $minT })
        med_kbps = $medK; med_ratio = $medR; kind = $kind; flags = ($flags -join '')
    }
}
$rows | Sort-Object @{ Expression = { -[int]$_.passes } }, @{ Expression = { [int]$_.min_ttfb } } |
    Export-Csv -LiteralPath (Join-Path $work 'speed_summary.csv') -NoTypeInformation -Encoding UTF8

Write-Host ''
Write-Host "== 通过次数分布（共 $rounds 轮）=="
$rows | Group-Object passes | Sort-Object Name -Descending | ForEach-Object { Write-Host ("{0}/{1} 通过: {2,6}" -f $_.Name, $rounds, $_.Count) }