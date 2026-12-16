# fetch-sources.ps1 —— 下载 config/sources.ps1 中配置的开源 IPTV 列表到 work/sources
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot),
    [int]$Throttle = 6
)
$ErrorActionPreference = 'Stop'
$work = Join-Path $Root 'work'
$dst = Join-Path $work 'sources'
New-Item -ItemType Directory -Force -Path $dst | Out-Null

. (Join-Path $Root 'config/sources.ps1')
# 检测 raw.githubusercontent.com 是否可直连；不可直连时优先走 jsDelivr / 代理
$rawFirst = $true
try {
    $probe = Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/iptv-org/iptv/master/README.md' -TimeoutSec 6 -SkipHttpErrorCheck -MaximumRedirection 2
    if ($probe.StatusCode -ne 200) { $rawFirst = $false }
} catch { $rawFirst = $false }
Write-Host "raw.githubusercontent.com 直连：$(if ($rawFirst) { '可用' } else { '不可用，改用镜像优先' })"

$jobs = @($script:sources | ForEach-Object {
    $urls = @()
    if ($_.url) {
        $urls = @($_.url)
    } else {
        $enc = ($_.path -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
        $raw = "https://raw.githubusercontent.com/$($_.repo)/$($_.branch)/$enc"
        $jsd = "https://cdn.jsdelivr.net/gh/$($_.repo)@$($_.branch)/$enc"
        $prx = "https://gh-proxy.com/https://raw.githubusercontent.com/$($_.repo)/$($_.branch)/$enc"
        $urls = if ($rawFirst) { @($raw, $jsd, $prx) } else { @($jsd, $prx, $raw) }
    }
    [pscustomobject]@{ name = $_.name; urls = $urls }
})
Write-Host "待下载 $($jobs.Count) 份开源列表"

$res = $jobs | ForEach-Object -Parallel {
    $j = $_
    $dstDir = $using:dst
    $out = Join-Path $dstDir $j.name
    if (Test-Path -LiteralPath $out) {
        $sz = (Get-Item -LiteralPath $out).Length
        if ($sz -gt 100) { return [pscustomobject]@{ file = $j.name; ok = $true; bytes = $sz; note = 'skip' } }
    }
    $lastErr = ''
    for ($try = 0; $try -lt 2; $try++) {
        foreach ($u in $j.urls) {
            $tmp = "$out.part"
            try {
                $r = Invoke-WebRequest -Uri $u -TimeoutSec 20 -SkipHttpErrorCheck -OutFile $tmp -PassThru
                $sz = if (Test-Path -LiteralPath $tmp) { (Get-Item -LiteralPath $tmp).Length } else { 0 }
                if ($r.StatusCode -eq 200 -and $sz -gt 100) {
                    Move-Item -LiteralPath $tmp -Destination $out -Force
                    $hostName = try { ([uri]$u).Host } catch { '' }
                    return [pscustomobject]@{ file = $j.name; ok = $true; bytes = $sz; note = $hostName }
                }
                $lastErr = "HTTP$($r.StatusCode)"
                if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
            } catch {
                $lastErr = 'ERR'
                if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
            }
        }
        Start-Sleep -Milliseconds (300 + $try * 400)
    }
    return [pscustomobject]@{ file = $j.name; ok = $false; bytes = 0; note = $lastErr }
} -ThrottleLimit $Throttle

$ok = @($res | Where-Object { $_.ok })
$fail = @($res | Where-Object { -not $_.ok })
Write-Host "下载完成：成功 $($ok.Count) / 失败 $($fail.Count)"
$res | Sort-Object file | Export-Csv -LiteralPath (Join-Path $work 'download_status.csv') -NoTypeInformation -Encoding UTF8
if ($fail.Count) { Write-Host ("失败清单：" + (($fail | ForEach-Object { $_.file }) -join ', ')) }
if ($ok.Count -lt 5) { throw "下载成功的列表过少（$($ok.Count)），停止后续流程" }