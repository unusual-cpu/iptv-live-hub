# run-all.ps1 —— 一条命令跑完：抓取 → 解析 → 多轮测速 → 生成 M3U8/报告/站点
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)
$ErrorActionPreference = 'Stop'
$started = Get-Date
Write-Host "========== IPTV 自动测速流水线 $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =========="
& (Join-Path $PSScriptRoot 'fetch-sources.ps1') -Root $Root
& (Join-Path $PSScriptRoot 'parse-sources.ps1') -Root $Root
& (Join-Path $PSScriptRoot 'test-sources.ps1') -Root $Root
& (Join-Path $PSScriptRoot 'build-playlist.ps1') -Root $Root
$mins = [Math]::Round(((Get-Date) - $started).TotalMinutes, 1)
Write-Host "========== 完成，用时 $mins 分钟 =========="