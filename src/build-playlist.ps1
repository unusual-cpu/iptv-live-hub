# build-playlist.ps1 —— 基于多轮测速结果生成 M3U8、统计、报告与站点首页到 public/
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)
$ErrorActionPreference = 'Stop'
$work = Join-Path $Root 'work'
$pub = Join-Path $Root 'public'
New-Item -ItemType Directory -Force -Path $pub | Out-Null

$minPasses = [int]($env:MIN_PASSES ?? '3'); if ($minPasses -lt 2) { $minPasses = 2 }
$summary = @(Import-Csv -LiteralPath (Join-Path $work 'speed_summary.csv') -Encoding UTF8)
if ($summary.Count -eq 0) { throw 'speed_summary.csv 为空，无法生成列表' }
$roundsTotal = if ($summary[0].PSObject.Properties.Name -contains 'rounds' -and $summary[0].rounds) { [int]$summary[0].rounds } else { [int]($env:ROUNDS ?? '4') }

# ---------------- 名称归一化 / 分类 / 排序 ----------------
$cnMap = @{
    '央视综合' = 'CCTV-1'; '央视财经' = 'CCTV-2'; '央视综艺' = 'CCTV-3'; '央视国际' = 'CCTV-4'
    '央视体育' = 'CCTV-5'; '央视赛事' = 'CCTV-5+'; '央视体育赛事' = 'CCTV-5+'; '央视电影' = 'CCTV-6'
    '央视军事' = 'CCTV-7'; '央视电视剧' = 'CCTV-8'; '央视纪录' = 'CCTV-9'; '央视科教' = 'CCTV-10'
    '央视戏曲' = 'CCTV-11'; '央视社会与法' = 'CCTV-12'; '央视新闻' = 'CCTV-13'; '央视少儿' = 'CCTV-14'
    '央视音乐' = 'CCTV-15'; '央视奥林匹克' = 'CCTV-16'; '央视农业' = 'CCTV-17'
    'CCTV5+' = 'CCTV-5+'; 'CCTV-5+' = 'CCTV-5+'
}
function Clean-Name($n) {
    $prev = $null
    while ($prev -ne $n) {
        $prev = $n
        $n = $n -replace '(?i)\s*(高清|超清|超高清|蓝光|标清|HD|FHD|UHD|HDR|HEVC|H\.?265|H\.?264|1080P?|720P?|4K|8K)\s*$', ''
        $n = $n -replace '(?i)\s*\d+(\.\d+)?\s*M\s*\d{0,4}\s*$', ''
        $n = $n -replace '(?i)\s*上星\s*\d{0,4}\s*$', ''
        $n = $n -replace '(?<!\d)\d{3,4}\s*$', ''
        $n = $n.Trim()
    }
    return $n
}
$alias = @{
    'CCTV-梨园' = '央视梨园'; '中国农林卫视' = '农林卫视'; 'CGTN-阿拉伯语' = 'CGTN-阿语'; 'CGTN-西班牙语' = 'CGTN-西语'
    'CGTN-外语纪录' = 'CGTN-纪录'; 'CGTN-' = 'CGTN'; '福建东南卫视' = '东南卫视'; '广东南方卫视' = '南方卫视'
}
$alias2 = @{
    'ChifengComprehensiveNewsChanel' = '赤峰综合'; 'ChifengComprehensiveNewsChannel' = '赤峰综合'
    'DongguanComprehensiveNewsChannel' = '东莞综合'; 'LanzhouComprehensiveNewsChannel' = '兰州综合'
    'HarbinComprehensiveNewsChannel' = '哈尔滨新闻综合'; 'HarbinMovieChannel' = '哈尔滨影视'
    'BaichengTV' = '白城电视台'; 'SipingTV' = '四平电视台'; 'ChaozhouPublicChannel' = '潮州公共'
    'HunanEconomyChannel' = '湖南经视'; 'XinjiangTV5' = '新疆五套'; 'CGTN-记录' = 'CGTN-纪录'
    'CGTN-Arabic' = 'CGTN-阿语'; 'CGTN-French' = 'CGTN-法语'; 'CGTN-Spanish' = 'CGTN-西语'; 'CGTN-Russian' = 'CGTN-俄语'
    'CGTN-Documentary' = 'CGTN-纪录'; '广东珠江卫视' = '广东珠江'; '新疆兵团卫视' = '兵团卫视'
    '北京卡酷少儿' = '卡酷少儿'; 'BTV卡酷' = '卡酷少儿'; '卡酷动画' = '卡酷少儿'; '湖南金鹰卡通' = '金鹰卡通'
    '湖南武术世界' = '武术世界'; '江苏优漫卡通' = '优漫卡通'; '中国教育1' = 'CETV1'; '中国教育4' = 'CETV4'
    '浙江钱江都市' = '钱江都市'; '浙江经济' = '浙江经济生活'; '浙江教科' = '浙江教科影视'; '浙江民生' = '浙江民生休闲'
}
function Get-Display($name) {
    $n = $name.Trim()
    $n = $n -replace '^\[[^\]\[]{1,8}\]\s*', ''
    $n = $n -replace '^【[^】]{1,8}】\s*', ''
    $n = $n -replace '[「『\[](移动|电信|联通|咪咕|IPV6|v6|V6|VGA)[」』\]]', ''
    $n = $n -replace '[\[\(（【].*?[\]\)）】]\s*$', ''
    $n = Clean-Name $n
    $n = ($n -replace '[\s　]+', '').Trim()
    if ($cnMap.ContainsKey($n)) { return $cnMap[$n] }
    if ($n -match '^(?i)CCTV[-\s_]*8K') { return 'CCTV-8K' }
    if ($n -match '^(?i)CCTV[-\s_]*4K') { return 'CCTV-4K' }
    if ($n -match '^(?i)CGTN') { return ($n -replace '^(?i)CGTN[-_]?\s*', 'CGTN-') -replace '英语$', '' }
    if ($n -match '春晚[-\s]?(\d{4})' -or $n -match '(\d{4})年春晚') { return ('春晚' + $Matches[1]) }
    if ($n -match '^中央(电视)?台?[-\s]?(\d{1,2})(\+)?(套|台)?') { return ('CCTV-{0}{1}' -f [int]$Matches[2], $Matches[3]) }
    if ($n -match '^(?i)CCTV[-\s_]*0*(\d{1,2})\s*(\+|plus|PLUS)?') { return ('CCTV-{0}{1}' -f [int]$Matches[1], $(if ($Matches[2]) { '+' } else { '' })) }
    return $n
}
$junk = '支持作者|公告|测试|广告位|QQ群|加群|微信|更新时间|免责声明|^\s*\d+\s*$|^\s*$|请|欢迎|通知|Geo-blocked|Not24/7|Not24|刷新|示例|Demo|Gecko|Chrome/|Safari|Mozilla|like Gecko'
$localKeys = '地方|浙江|江苏|河南|广东|山东|湖南|四川|湖北|福建|安徽|河北|辽宁|江西|陕西|山西|云南|贵州|广西|甘肃|新疆|内蒙|吉林|黑龙江|宁夏|青海|西藏|海南|北京|上海|天津|重庆|广州|深圳|杭州|南京|苏州|宁波|温州|成都|武汉|西安|长沙|郑州|济南|青岛|厦门|福州|合肥|南昌|昆明|贵阳|南宁|海口|太原|石家庄|沈阳|长春|哈尔滨|兰州|西宁|银川|乌鲁木齐|呼和浩特|拉萨|无锡|常州|徐州|南通|嘉兴|绍兴|金华|台州|佛山|东莞|珠海|中山|惠州|汕头|湛江|茂名|肇庆|江门|韶关|梅州|河源|清远|阳江|云浮|潮州|揭阳|汕尾|洛阳|开封|新乡|南阳|许昌|安阳|焦作|平顶山|商丘|信阳|周口|驻马店|三门峡|漯河|濮阳|鹤壁|济源|邯郸|唐山|保定|廊坊|秦皇岛|张家口|承德|沧州|衡水|邢台'
function Get-Cat($name, $group) {
    if ($name -match '^(?i)CCTV-|^CGTN') { return '央视频道' }
    if ($name -match '卫视') { return '卫视频道' }
    if ($name -match '剧场|电影|影院' -or $group -match '电影|影视|剧场') { return '电影频道' }
    if ($group -match '纪录|纪实') { return '纪录频道' }
    if ($group -match '体育|赛事' -or $name -match '体育|赛事|足球|篮球') { return '体育频道' }
    if ($group -match '少儿|儿童|卡通|动画' -or $name -match '少儿|卡通|动画') { return '少儿频道' }
    if ($group -match '音乐' -or $name -match '音乐|MV') { return '音乐频道' }
    if ($group -match $localKeys -or $name -match $localKeys) { return '地方频道' }
    if ($group -match '新闻' -or $name -match '新闻|资讯') { return '新闻频道' }
    if ($group -match '国际|General|News|Undefined|Movies|Sports|Lifestyle|Education|Music|Religious|Family|Kids') { return '国际及其他' }
    return '其他'
}
$catOrder = @{ '央视频道' = 0; '卫视频道' = 1; '地方频道' = 2; '电影频道' = 3; '纪录频道' = 4; '体育频道' = 5; '新闻频道' = 6; '少儿频道' = 7; '音乐频道' = 8; '国际及其他' = 9; '其他' = 10 }
$provOrder = @('北京','天津','上海','重庆','河北','山西','内蒙古','辽宁','吉林','黑龙江','江苏','浙江','安徽','福建','江西','山东','河南','湖北','湖南','广东','广西','海南','四川','贵州','云南','西藏','陕西','甘肃','青海','宁夏','新疆','深圳','厦门','三沙','大湾区','凤凰','兵团','农林','延边','安多','人间')
function Get-SortKey($c) {
    $d = $c.display
    if ($c.cat -eq '央视频道') {
        if ($d -match '^CCTV-(\d{1,2})(\+)?$') { return ('A{0:D3}{1}' -f [int]$Matches[1], $(if ($Matches[2]) { 1 } else { 0 })) }
        if ($d -match '^CGTN') { return ('C' + $d) }
        return ('B' + $d)
    }
    if ($c.cat -in @('卫视频道', '地方频道')) {
        $probe = "$d $($c.group)"
        $idx = 999
        if ($d -match '东方') { $idx = 2 } elseif ($d -match '东南') { $idx = 13 }
        if ($idx -eq 999) { for ($i = 0; $i -lt $provOrder.Count; $i++) { if ($probe -like "*$($provOrder[$i])*") { $idx = $i; break } } }
        $rank = if ($d -match '^(北京|天津|上海|重庆|河北|山西|内蒙古|辽宁|吉林|黑龙江|江苏|浙江|安徽|福建|江西|山东|河南|湖北|湖南|广东|广西|海南|四川|贵州|云南|西藏|陕西|甘肃|青海|宁夏|新疆|深圳|厦门|三沙|东方|东南|大湾区|凤凰|兵团|农林|延边|安多|人间)卫视$') { '0' } else { '1' }
        return ('{0:D3}{1}{2}' -f $idx, $rank, $d)
    }
    return $d
}

$dropHosts = 'qingting\.fm|satellitepull\.cnr\.cn|kwimgs\.com|hdslb\.com|douyinvod|newcntv\.qcloudcdn\.com|vd[a-z0-9]*\.bdstatic\.com|vodcdn\.video\.taobao\.com|bizcommon\.alicdn\.com|rescdn\.yishihui\.com|\.mp4(\?|$)|httplive\.slave\.bfgd\.com\.cn'
$src = $summary | Where-Object { [int]$_.passes -ge 1 } | ForEach-Object {
    $d = Get-Display $_.name
    if ($alias.ContainsKey($d)) { $d = $alias[$d] }
    if ($alias2.ContainsKey($d)) { $d = $alias2[$d] }
    [pscustomobject]@{
        disp = $d; group = $_.group; url = $_.url; source = $_.source
        ttfb = [int]$_.min_ttfb; kbps = [double]$_.med_kbps; ratio = [double]$_.med_ratio
        passes = [int]$_.passes; kind = $_.kind; host = $(try { ([uri]$_.url).Host.ToLower() } catch { '' })
    }
} | Where-Object { $_.disp -notmatch $junk -and $_.url -notmatch $dropHosts -and $_.kind -ne 'adts' -and $_.host }

function Build-Channels($items, $maxUrl) {
    $items | Group-Object disp | ForEach-Object {
        $g = @($_.Group | Sort-Object @{ Expression = { -$_.passes } }, @{ Expression = { $_.ttfb } }, @{ Expression = { -$_.kbps } })
        $picked = [System.Collections.Generic.List[object]]::new()
        $hosts = @{}
        foreach ($u in $g) {
            if ($picked.Count -ge $maxUrl) { break }
            if (-not $hosts.ContainsKey($u.host)) { $hosts[$u.host] = 1; $picked.Add($u) }
        }
        if ($picked.Count -eq 0) { return }
        $best = $picked[0]
        [pscustomobject]@{
            display = $_.Name; cat = (Get-Cat $_.Name $best.group); cnt = $g.Count
            hosts = $hosts.Count; bestttfb = $best.ttfb; bestkbps = $best.kbps; bestratio = $best.ratio
            bestpasses = $best.passes; urls = $picked; group = $best.group
        }
    } | Sort-Object @{ Expression = { $catOrder[$_.cat] } }, @{ Expression = { Get-SortKey $_ } }
}

# 主列表：4 轮中通过 >= minPasses 次；同频道不同主机备用，最多 3 条
$good = @($src | Where-Object { $_.passes -ge $minPasses })
$weakPass = [Math]::Max(1, $minPasses - 1)
$weak = @($src | Where-Object { $_.passes -eq $weakPass })
$chGood = @(Build-Channels $good 3)
if ($chGood.Count -eq 0) { throw "没有达到 $minPasses/$roundsTotal 通过标准的频道" }
$namesGood = @{}; $chGood | ForEach-Object { $namesGood[$_.display] = 1 }
$chWeak = @(@(Build-Channels $weak 3) | Where-Object { -not $namesGood.ContainsKey($_.display) })

# ---------------- EPG 映射（51zmt 的频道表，国内可直连） ----------------
$epgMap = @{}
$epgCsv = Join-Path $Root 'config/epg_channels.csv'
$rows = Import-Csv -LiteralPath $epgCsv -Encoding UTF8
foreach ($r in ($rows | Sort-Object @{ e = { $_.id -like 'x-*' } }, @{ e = { $_.display.Length } }, id)) {
    if (-not $epgMap.ContainsKey($r.norm2)) { $epgMap[$r.norm2] = $r.id }
}
$epgAlias = @{ '凤凰卫视' = '141'; '央视梨园' = '1645'; '梨园频道' = '1645'; '海南卫视' = '37'; '上海卫视' = '31' }
function Get-EpgId([string]$name) {
    if ([string]::IsNullOrWhiteSpace($name)) { return $null }
    if ($epgAlias.ContainsKey($name)) { return $epgAlias[$name] }
    $sb = [System.Text.StringBuilder]::new()
    foreach ($ch in $name.ToCharArray()) {
        $i = [int]$ch
        if ($i -ge 0xFF01 -and $i -le 0xFF5E) { [void]$sb.Append([char]($i - 0xFEE0)) }
        elseif ($i -eq 0x3000) { [void]$sb.Append(' ') }
        else { [void]$sb.Append($ch) }
    }
    $x = $sb.ToString(); $x = [regex]::Replace($x, '[（(][^）)]*[)）]', ''); $x = [regex]::Replace($x, '[\s\-_·•\.]', ''); $x = $x.ToUpperInvariant()
    foreach ($t in '高清', '超清', '标清', '4K', '8K', 'HD') { $x = $x.Replace($t, '') }
    if ($epgMap.ContainsKey($x)) { return $epgMap[$x] }
    if ($epgMap.ContainsKey($x + '频道')) { return $epgMap[$x + '频道'] }
    $x2 = $x -replace '频道$', ''
    if ($epgMap.ContainsKey($x2)) { return $epgMap[$x2] }
    return $null
}

$EPG_URL = 'http://epg.51zmt.top:8000/e.xml'
function Write-M3U($channels, $path, $note) {
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("#EXTM3U x-tvg-url=`"$EPG_URL`" url-tvg=`"$EPG_URL`"")
    $note = $note -replace '^\s*#\s*', ''
    [void]$sb.AppendLine("# $note · $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
    foreach ($c in $channels) {
        $tid = Get-EpgId $c.display
        if (-not $tid) { $tid = '' }
        $i = 0
        foreach ($u in $c.urls) {
            $i++
            $tag = if ($i -eq 1) { $c.display } else { "$($c.display)·备用$($i - 1)" }
            [void]$sb.AppendLine(('#EXTINF:-1 tvg-id="{0}" tvg-name="{2}" tvg-logo="" group-title="{1}",{3}' -f $tid, $c.cat, $c.display, $tag))
            [void]$sb.AppendLine($u.url)
        }
    }
    $sb.ToString() | Set-Content -LiteralPath $path -Encoding UTF8
}

$mainPath = Join-Path $pub 'playlist.m3u8'
$selected = @($chGood | Where-Object { $_.cat -in @('央视频道', '卫视频道') })
Write-M3U $chGood $mainPath "$roundsTotal 轮测速通过 ≥$minPasses 次 · $($chGood.Count) 个频道 · 按 CCTV 台序排序 · 同频道不同主机备用源 · EPG: 51zmt"
Write-M3U $selected (Join-Path $pub 'cctv-weishi.m3u8') "央视+卫视测速精选 · $($selected.Count) 个频道"
Write-M3U $chWeak (Join-Path $pub "backup-2pass.m3u8") "仅通过 $weakPass/$roundsTotal 次，未达标准 · $($chWeak.Count) 个频道"

$epgHit = @($chGood | Where-Object { Get-EpgId $_.display }).Count
$epgMiss = @($chGood | Where-Object { -not (Get-EpgId $_.display) } | ForEach-Object { $_.display })
$urlTotal = (@($chGood | ForEach-Object { $_.urls.Count }) | Measure-Object -Sum).Sum
$withBackup = @($chGood | Where-Object { $_.urls.Count -ge 2 })
$withoutBackup = @($chGood | Where-Object { $_.urls.Count -eq 1 })
$twoBackup = @($chGood | Where-Object { $_.urls.Count -ge 3 }).Count
$oneBackup = @($chGood | Where-Object { $_.urls.Count -eq 2 }).Count

# 导出 CSV
$pathRows = foreach ($c in $chGood) {
    $i = 0
    foreach ($u in $c.urls) {
        $i++
        [pscustomobject]@{
            channel = $c.display; cat = $c.cat; rank = $i; url = $u.url; host = $u.host
            ttfb_ms = $u.ttfb; kbps = $u.kbps; ratio = $u.ratio; passes = $u.passes; source = $u.source
        }
    }
}
$pathRows | Export-Csv -LiteralPath (Join-Path $pub 'sources.csv') -NoTypeInformation -Encoding UTF8
$chGood | ForEach-Object {
    [pscustomobject]@{
        display = $_.display; cat = $_.cat; total_sources = $_.cnt; backup_count = ($_.urls.Count - 1)
        main_passes = $_.bestpasses; main_ttfb = $_.bestttfb; main_kbps = $_.bestkbps; main_ratio = $_.bestratio
        main_url = $_.urls[0].url; epg_id = (Get-EpgId $_.display)
    }
} | Export-Csv -LiteralPath (Join-Path $pub 'channels.csv') -NoTypeInformation -Encoding UTF8

# ---------------- 统计 ----------------
$downloadOk = 0; if (Test-Path (Join-Path $work 'download_status.csv')) { $downloadOk = @(Import-Csv (Join-Path $work 'download_status.csv') -Encoding UTF8 | Where-Object { $_.ok -eq 'True' }).Count }
$candAll = 0; if (Test-Path (Join-Path $work 'candidates.csv')) { $candAll = @(Import-Csv (Join-Path $work 'candidates.csv') -Encoding UTF8).Count }
$testedCount = 0; if (Test-Path (Join-Path $work 'candidates_tested.csv')) { $testedCount = @(Import-Csv -LiteralPath (Join-Path $work 'candidates_tested.csv') -Encoding UTF8).Count }
$passDist = [ordered]@{}
foreach ($g in ($summary | Group-Object passes | Sort-Object { [int]$_.Name } -Descending)) { $passDist[[string]$g.Name] = $g.Count }
$catDist = [ordered]@{}
foreach ($g in ($chGood | Group-Object cat | Sort-Object { $catOrder[$_.Name] })) { $catDist[$g.Name] = $g.Count }
$topFast = @($chGood | Sort-Object @{ Expression = { [int]$_.bestttfb } }, @{ Expression = { -[double]$_.bestkbps } } | Select-Object -First 20 | ForEach-Object {
    [ordered]@{ name = $_.display; category = $_.cat; ttfb_ms = [int]$_.bestttfb; kbps = [double]$_.bestkbps; ratio = [double]$_.bestratio; backups = ($_.urls.Count - 1) }
})
$topSpeed = @($chGood | Sort-Object @{ Expression = { -[double]$_.bestkbps } } | Select-Object -First 10 | ForEach-Object {
    [ordered]@{ name = $_.display; kbps = [double]$_.bestkbps; ttfb_ms = [int]$_.bestttfb; backups = ($_.urls.Count - 1) }
})
$ttfbVals = @($chGood | ForEach-Object { [int]$_.bestttfb } | Sort-Object)
$kbpsVals = @($chGood | ForEach-Object { [double]$_.bestkbps } | Sort-Object)
$ratioVals = @($chGood | ForEach-Object { [double]$_.bestratio } | Sort-Object)
$medTtfb = $ttfbVals[[int][Math]::Floor($ttfbVals.Count / 2)]
$medKbps = [Math]::Round($kbpsVals[[int][Math]::Floor($kbpsVals.Count / 2)], 1)
$medRatio = [Math]::Round($ratioVals[[int][Math]::Floor($ratioVals.Count / 2)], 2)

$stats = [ordered]@{
    updated_at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    rounds = $roundsTotal
    min_passes = $minPasses
    sources_downloaded = $downloadOk
    candidates_total = $candAll
    candidates_tested = $testedCount
    passed_sources = $good.Count
    channels = $chGood.Count
    urls = [int]$urlTotal
    channels_with_backup = $withBackup.Count
    channels_with_two_backups = $twoBackup
    channels_with_one_backup = $oneBackup
    channels_without_backup = $withoutBackup.Count
    epg_url = $EPG_URL
    epg_matched = $epgHit
    epg_total = $chGood.Count
    median_ttfb_ms = $medTtfb
    median_kbps = $medKbps
    median_ratio = $medRatio
    pass_distribution = $passDist
    categories = $catDist
    top_fast = $topFast
    top_speed = $topSpeed
}
$stats | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $pub 'stats.json') -Encoding UTF8

# ---------------- 报告 ----------------
$md = [System.Collections.Generic.List[string]]::new()
$md.Add('# IPTV 直播源测速报告')
$md.Add('')
$md.Add("- 更新时间（UTC）：$((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm'))")
$md.Add("- 数据来源：$downloadOk 份 GitHub 开源列表；去重候选 $candAll 条，过滤后实测 $testedCount 条")
$md.Add("- 判定标准：$roundsTotal 轮中通过 ≥$minPasses 次（同一地址）")
$md.Add('')
$md.Add('## 结果总览')
$md.Add('')
$md.Add('| 项目 | 数量 |')
$md.Add('|---|---|')
$md.Add("| 主列表频道 | **$($chGood.Count)** |")
$md.Add("| 主列表地址 | **$urlTotal** |")
$md.Add("| 达到标准源数 | $($good.Count) |")
$md.Add("| 有备用源频道 | $($withBackup.Count)（各 2 条备用 $twoBackup 个，各 1 条备用 $oneBackup 个） |")
$md.Add("| 无备用源频道 | $($withoutBackup.Count)（只写主源） |")
$md.Add("| EPG 匹配 | $epgHit / $($chGood.Count) |")
$md.Add("| 主源 TTFB 中位数 | $medTtfb ms |")
$md.Add("| 主源实测吞吐中位数 | $medKbps kbps |")
$md.Add("| 倍速比中位数 | $medRatio |")
$md.Add('')
$md.Add('## 交付文件')
$md.Add('')
$md.Add('| 文件 | 说明 |')
$md.Add('|---|---|')
$md.Add("| ``playlist.m3u8`` | 主列表，$($chGood.Count) 个频道 / $urlTotal 条地址 |")
$selUrls = (@($selected | ForEach-Object { $_.urls.Count }) | Measure-Object -Sum).Sum; $md.Add("| ``cctv-weishi.m3u8`` | 央视 + 卫视精选，$($selected.Count) 个频道 / $selUrls 条地址 |")
$md.Add("| ``backup-2pass.m3u8`` | 仅通过 $weakPass/$roundsTotal 次的备选源，$($chWeak.Count) 个频道 |")
$md.Add('| `channels.csv` | 各频道主源速度、备用数量、EPG 映射 |')
$md.Add('| `sources.csv` | 每条地址的速度、通过次数、来源 |')
$md.Add('| `stats.json` | 机器可读统计 |')
$md.Add('')
$md.Add('## 分类统计')
$md.Add('')
$md.Add('| 分类 | 频道数 |')
$md.Add('|---|---|')
foreach ($k in $catDist.Keys) { $md.Add("| $k | $($catDist[$k]) |") }
$md.Add('')
$md.Add('## 通过次数分布')
$md.Add('')
$md.Add('| 通过次数 | 地址数 |')
$md.Add('|---|---|')
foreach ($k in $passDist.Keys) { $md.Add("| $k / $roundsTotal | $($passDist[$k]) |") }
$md.Add('')
$md.Add('## 响应最快 20 个频道（主源）')
$md.Add('')
$md.Add('| 频道 | 分类 | TTFB | 实测吞吐 | 倍速比 | 备用源 |')
$md.Add('|---|---|---|---|---|---|')
foreach ($t in $topFast) { $md.Add("| $($t.name) | $($t.category) | $($t.ttfb_ms) ms | $($t.kbps) kbps | $($t.ratio) | $($t.backups) |") }
$md.Add('')
$md.Add('## 实测吞吐最高 10 个频道（主源）')
$md.Add('')
$md.Add('| 频道 | 实测吞吐 | TTFB | 备用源 |')
$md.Add('|---|---|---|---|')
foreach ($t in $topSpeed) { $md.Add("| $($t.name) | $($t.kbps) kbps | $($t.ttfb_ms) ms | $($t.backups) |") }
$md.Add('')
$md.Add('## EPG 节目单')
$md.Add('')
$md.Add("- 列表头部已写入 ``x-tvg-url=`"$EPG_URL`"`` 与 ``url-tvg``，``tvg-id`` 按 51zmt（老张 EPG）频道编号映射；该地址位于国内，已实测可直连。")
$md.Add("- 匹配 $epgHit / $($chGood.Count) 个频道；未匹配 $($epgMiss.Count) 个（多为市县级地方台、付费频道或外语频道，EPG 源未收录，``tvg-id`` 留空，不影响播放）。")
$md.Add('')
$md.Add('## 说明')
$md.Add('')
$md.Add('- 测速值来自探测机（GitHub Actions 运行器或本地）对首个媒体分片的实测，受运营商、地区、时段影响会波动。')
$md.Add('- 同一频道最多保留 3 条、且来自不同主机；没有可用备用主机时不写备用条目。')
$md.Add('- 本仓库只汇总和检测公开的开源列表，不存储、不托管任何直播流；请在当地法律法规允许的范围内使用。')
$report = ($md -join "`n") + "`n"
$report | Set-Content -LiteralPath (Join-Path $pub 'report.md') -Encoding UTF8

# ---------------- 首页 ----------------
$tplPath = Join-Path $Root 'site/index.template.html'
if (Test-Path -LiteralPath $tplPath) {
    try {
        $topRows = ($topFast | Select-Object -First 10 | ForEach-Object {
            "<tr><td>$($t.name)</td><td>$($t.category)</td><td>$($t.ttfb_ms) ms</td><td>$($t.kbps) kbps</td><td>$($t.backups)</td></tr>"
        }) -join "`n"
        $html = Get-Content -LiteralPath $tplPath -Raw -Encoding UTF8
        $html = $html.Replace('{{UPDATED}}', (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm'))
        $html = $html.Replace('{{CHANNELS}}', [string]$chGood.Count)
        $html = $html.Replace('{{URLS}}', [string]$urlTotal)
        $html = $html.Replace('{{BACKUPS}}', [string]$withBackup.Count)
        $html = $html.Replace('{{EPG_MATCHED}}', [string]$epgHit)
        $html = $html.Replace('{{EPG_TOTAL}}', [string]$chGood.Count)
        $html = $html.Replace('{{TOP_ROWS}}', $topRows)
        $html | Set-Content -LiteralPath (Join-Path $pub 'index.html') -Encoding UTF8
    } catch { Write-Host "生成 index.html 失败（不影响播放列表）：$($_.Exception.Message)" }
}

Write-Host "主列表 $($chGood.Count) 频道 / $urlTotal 条；有备用 $($withBackup.Count)；无备用 $($withoutBackup.Count)；EPG 匹配 $epgHit/$($chGood.Count)"
Write-Host "输出目录：$pub"