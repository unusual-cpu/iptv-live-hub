# 开源 IPTV 播放列表来源配置（全部为 GitHub 上公开仓库）
# 新增来源只需在文件末尾追加 Add-Source 调用。
$script:sources = [System.Collections.Generic.List[object]]::new()
function Add-Source {
    param([string]$Name, [string]$Repo, [string]$Branch, [string]$Path, [string]$Url)
    $script:sources.Add([pscustomobject]@{
        name = $Name; repo = $Repo; branch = $Branch; path = $Path; url = $Url
    })
}

# ---- yonsm/IPTV ----
Add-Source 'yonsm_lists.m3u8' 'yonsm/IPTV' 'main' 'lists.m3u8'
foreach ($n in 'bfsc','dsdq','dsjx','gwjx','gyds','jdds','kcds','kczb','khzb','lyzb','ydds','yyds','zbdq','zhjx','zmzb') {
    Add-Source "yonsm_$n.m3u8" 'yonsm/IPTV' 'main' "online/$n.m3u8"
}

# ---- iptv-org（GitHub Pages 直连）----
foreach ($c in 'cn','hk','mo','tw') { Add-Source "iptvorg_$c.m3u" '' '' '' "https://iptv-org.github.io/iptv/countries/$c.m3u" }
Add-Source 'iptvorg_zho.m3u' '' '' '' 'https://iptv-org.github.io/iptv/languages/zho.m3u'

# ---- Guovin ----
Add-Source 'guovin_result.m3u' 'Guovin/iptv-api' 'gd' 'output/result.m3u'
Add-Source 'guovin_result.txt' 'Guovin/iptv-api' 'gd' 'output/result.txt'

# ---- fanmingming ----
Add-Source 'fanmingming_index.m3u' 'fanmingming/live' 'main' 'tv/m3u/index.m3u'
Add-Source 'fanmingming_itv.m3u' 'fanmingming/live' 'main' 'tv/m3u/itv.m3u'

# ---- mzky/checklist ----
foreach ($f in 'itvlist.m3u','beijing1.m3u','beijing2.m3u','beijng3.m3u','dalian.m3u','yingkou.m3u') {
    Add-Source "mzky_$f" 'mzky/checklist' 'master' $f
}

# ---- peterhchina/IPTV ----
Add-Source 'peterhchina_cctv4.m3u' 'peterhchina/IPTV' 'main' 'CCTV-V4.m3u'
Add-Source 'peterhchina_cntv4.m3u' 'peterhchina/IPTV' 'main' 'CNTV-V4.m3u'
Add-Source 'peterhchina_v4.m3u' 'peterhchina/IPTV' 'main' 'IPTV-V4.m3u'
Add-Source 'peterhchina_live.m3u' 'peterhchina/IPTV' 'main' 'Live.m3u'

# ---- ET6jt3 / vbskycn ----
Add-Source 'et6jt3_v4.m3u' 'ET6jt3/IPTV' 'master' 'tv/iptv4.m3u'
Add-Source 'vbskycn_v4.m3u' 'vbskycn/IPTV' 'master' 'tv/iptv4.m3u'

# ---- Kimentanm/aptv ----
Add-Source 'kimentanm_aptv.m3u' 'Kimentanm/aptv' 'master' 'm3u/iptv.m3u'
Add-Source 'kimentanm_ya.m3u' 'Kimentanm/aptv' 'master' 'm3u/ya.m3u'
Add-Source 'kimentanm_yqk.m3u' 'Kimentanm/aptv' 'master' 'm3u/yqk.m3u'
Add-Source 'kimentanm_yu.m3u' 'Kimentanm/aptv' 'master' 'm3u/yu.m3u'

# ---- yuechan/Live ----
Add-Source 'yuechan_live.m3u' 'yuechan/Live' 'main' 'IPTV.m3u'
Add-Source 'yuechan_hunan.txt' 'yuechan/Live' 'main' 'Hunan.txt'
Add-Source 'yuechan_cutv.txt' 'yuechan/Live' 'main' 'CUTV.txt'
Add-Source 'yuechan_gntv.m3u' 'yuechan/Live' 'main' 'GNTV.m3u'

# ---- YanG-1989/m3u ----
Add-Source 'yang1989_gather.m3u' 'YanG-1989/m3u' 'main' 'Gather.m3u'
Add-Source 'yang1989_migu.m3u' 'YanG-1989/m3u' 'main' 'Migu.m3u'

# ---- 其他仓库 ----
Add-Source 'ssili126_iptv.txt' 'ssili126/tv' 'main' 'temp/IPTV.txt'
Add-Source 'burningc4_v4.m3u' 'BurningC4/Chinese-IPTV' 'master' 'TV-IPV4.m3u'
Add-Source 'ngo5_ipv4.m3u' 'ngo5/IPTV' 'main' 'm3u/ipv4.m3u'
Add-Source 'ngo5_hlj_mobile_pltv.txt' 'ngo5/IPTV' 'main' 'm3u/Heilongjiangipv4chinamobilePLTV.txt'
Add-Source 'suxuang_ipv4.m3u' 'suxuang/myIPTV' 'main' 'ipv4.m3u'
Add-Source 'suxuang_mobile.m3u' 'suxuang/myIPTV' 'main' '移动IPTV.m3u'
Add-Source 'suxuang_lvmang.txt' 'suxuang/myIPTV' 'main' '榴芒电视.txt'
Add-Source 'suxuang_aptv.m3u' 'suxuang/myIPTV' 'main' 'APTV手机专享.m3u'
Add-Source 'akiralereal_iptv.m3u' 'akiralereal/iptv' 'main' 'IPTV.m3u'
Add-Source 'xisohi_live.txt' 'xisohi/CHINA-IPTV' 'main' 'TV/live.txt'
foreach ($f in 'cnTV_AutoUpdate.m3u8','cnTV1_ALL.m3u8','cnTV1_GuoJi.m3u8','cnTV2_GuoNei.m3u8','grouped.m3u8','HongKong.m3u8','TaiWan.m3u8','Global.m3u8') {
    Add-Source ("hjg_" + ($f -replace '\.m3u8$','.m3u')) 'hujingguang/ChinaIPTV' 'main' $f
}
foreach ($f in 'cn_all.m3u8','cn_cctv.m3u8','cn_pay.m3u8','cn_province.m3u8') {
    Add-Source ("bestfan_" + ($f -replace '\.m3u8$','.m3u')) 'best-fan/iptv-sources' 'main' $f
}
foreach ($f in 'hk.m3u','hk_full.m3u','playlist.m3u','playlist_full.m3u','verified.m3u') {
    Add-Source "titancar_$f" 'Titancar98/hk-iptv' 'main' $f
}
Add-Source 'qq4039_mytv.m3u8' 'qq4039/myTv' 'main' 'mytv.m3u8'
Add-Source 'davikee_iptv.m3u' 'DaviKee/iptv-cn' 'main' 'iptv-cn.m3u'
Add-Source 'meroser_demo.m3u' 'Meroser/IPTV' 'main' 'IPTV-demo.m3u'
Add-Source 'joevess_extra.txt' 'joevess/IPTV' 'main' 'extra.txt'

# ---- SPX372928/MyIPTV：config/spx-files.txt 中的 txt 文件 ----
$spxList = Join-Path $PSScriptRoot 'spx-files.txt'
if (Test-Path -LiteralPath $spxList) {
    $i = 0
    foreach ($f in (Get-Content -LiteralPath $spxList -Encoding UTF8)) {
        $f = $f.Trim()
        if (-not $f) { continue }
        $i++
        Add-Source ("spx_{0:D3}.txt" -f $i) 'SPX372928/MyIPTV' 'master' $f
    }
}