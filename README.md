# IPTV Live Hub · IPTV 直播源自动测速与发布

> 自动抓取 GitHub 开源 IPTV 列表 → 多轮可用性与播放速度检测 → 发布带 EPG、备用源的 M3U8  
> 仓库地址：<https://github.com/unusual-cpu/iptv-live-hub>

一个完全运行在 **GitHub Actions** 上的开源 IPTV 直播源项目：自动抓取 GitHub 上公开的开源直播源列表，对每条地址做多轮可用性 + 播放速度检测，筛选出稳定可用的源，生成带 **EPG 节目单** 与 **备用源** 的 M3U8 播放列表，并自动发布到 GitHub。

> 只用 PowerShell 7 + .NET 内置 HttpClient 实现，**无需 Python / Node 依赖**，Windows、Linux、macOS 和 GitHub Actions 均可直接运行。

## 特性

- **自动抓取**：`config/sources.ps1` 汇总了 30+ 个活跃开源仓库（iptv-org、Guovin、yonsm/IPTV、suxuang/myIPTV、best-fan 等）的 170+ 份列表，直接多线路下载。
- **反复测试**：每条地址最多测 **4 轮**（首轮全量初筛 + 3 轮复核），同一地址 **4 轮中通过 ≥3 次** 才收录。
- **播放速度**：探针完整走完 `master → 变体列表 → 首个媒体分片`，校验真实媒体字节，并记录：
  - **TTFB**：拿到首个媒体数据的响应时间；
  - **实测吞吐**：读取分片时的下载速度（kbps）；
  - **倍速比**：实测下载速度 ÷ 由 `#EXTINF` 反推的流码率（≥1 表示跟得上播放）。
- **备用源与同名合并**：同一频道自动选取来自**不同主机**的备用源（最多 3 条，主源 + 备用1 + 备用2）；主源与备用源使用完全相同的频道名与 `tvg-id` 连续输出，支持同名/同 `tvg-id` 合并的播放器会自动把后续线路作为备用线路；没有可用备用主机时不写备用条目，不硬凑。
- **排序规范**：`CCTV-1 → CCTV-2 → … → CCTV-5 → CCTV-5+ → … → CCTV-17 → CGTN`，然后按行政区顺序排列卫视与地方频道。
- **EPG 节目单**：列表头写入国内可直连的 `x-tvg-url="http://epg.51zmt.top:8000/e.xml"`，`tvg-id` 按 51zmt（老张 EPG）频道编号自动映射（CCTV 全量 + 主要卫视覆盖）。
- **自动发布**：每天定时检测（北京时间 06:00 / 18:00），也可手动触发；结果自动推送到 `gh-pages` 分支并上传 Artifact。

## 订阅地址（国内可用镜像）

> 主列表、精选列表、备选列表、报告、统计在所有地址上都同步更新；任选一个能打开的即可。

### 国内镜像（优先推荐）

| 镜像 | 主列表 `playlist.m3u8` | 说明 |
|---|---|---|
| **gh-proxy（国内推荐）** | `https://gh-proxy.com/https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/playlist.m3u8` | GitHub 文件反代，实测更新即时 |
| **ghproxy.net** | `https://ghproxy.net/https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/playlist.m3u8` | GitHub 文件反代，实测更新即时 |
| **GitHub Pages** | `https://unusual-cpu.github.io/iptv-live-hub/playlist.m3u8` | 首页 `https://unusual-cpu.github.io/iptv-live-hub/` |
| **jsDelivr（gcore）** | `https://gcore.jsdelivr.net/gh/unusual-cpu/iptv-live-hub@gh-pages/playlist.m3u8` | 国内实测可直连，分支缓存可能延迟数小时 |
| **jsDelivr（fastly）** | `https://fastly.jsdelivr.net/gh/unusual-cpu/iptv-live-hub@gh-pages/playlist.m3u8` | jsDelivr 备选节点，同样有缓存延迟 |

精选列表 `cctv-weishi.m3u8` 把上面的 `playlist.m3u8` 换成 `cctv-weishi.m3u8` 即可，例如：

```text
https://gh-proxy.com/https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/cctv-weishi.m3u8
https://ghproxy.net/https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/cctv-weishi.m3u8
https://unusual-cpu.github.io/iptv-live-hub/cctv-weishi.m3u8
```

### GitHub 源地址

| 文件 | 说明 | 地址 |
|---|---|---|
| `playlist.m3u8` | 主列表（全部可用频道，含备用源） | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/playlist.m3u8` |
| `cctv-weishi.m3u8` | 央视 + 卫视精选 | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/cctv-weishi.m3u8` |
| `backup-2pass.m3u8` | 仅通过 2 轮的备选源（不保证稳定） | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/backup-2pass.m3u8` |
| `report.md` | 本次测速报告 | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/report.md` |
| `stats.json` | 机器可读统计 | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/stats.json` |
| `channels.csv` | 各频道主源速度、备用数量、EPG | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/channels.csv` |
| `sources.csv` | 每条地址的速度、通过次数、来源 | `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/sources.csv` |

**EPG 节目单地址**：`http://epg.51zmt.top:8000/e.xml`（国内可直连，已写入播放列表头部，一般无需手动填写）。

> 51zmt 也是国内 IPTV 播放器常用的老张 EPG，支持 XMLTV 格式，更新及时。

> 仓库 `main` 分支的 `public/` 目录里也放了一份初始结果（本地测试生成），在 Actions 首次跑完前可以先用：  
> `https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/main/public/playlist.m3u8`  
> 镜像：`https://gcore.jsdelivr.net/gh/unusual-cpu/iptv-live-hub@main/public/playlist.m3u8`

### 全部订阅链接

- 主页（含统计、说明、链接）：`https://unusual-cpu.github.io/iptv-live-hub/`
- 国内反代订阅（推荐）：`https://gh-proxy.com/https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/playlist.m3u8`
- 国内 CDN 订阅（有缓存延迟）：`https://gcore.jsdelivr.net/gh/unusual-cpu/iptv-live-hub@gh-pages/playlist.m3u8`
- GitHub 原始订阅：`https://raw.githubusercontent.com/unusual-cpu/iptv-live-hub/gh-pages/playlist.m3u8`

### 播放器使用

- **TVBox / 影视仓**：配置地址填主列表 `playlist.m3u8` 的链接；设置里把 EPG 地址设为 `http://epg.51zmt.top:8000/e.xml`。
- **APTV / DIYP / 电视家类播放器**：添加 M3U 播放列表链接即可，列表自带 `tvg-id` 与 EPG 地址。
- **PotPlayer / VLC**：打开网络串流，填主列表链接；VLC 可在「媒体 → 打开网络串流」里粘贴。
- 频道打不开时，在支持同名/同 `tvg-id` 合并的播放器里会自动启用备用线路；若播放器不自动合并，会把同名频道显示为多条，手动切换下一条即可。

## Fork 与自建（可选）

本仓库已发布在 <https://github.com/unusual-cpu/iptv-live-hub>，直接订阅即可。想用自己的仓库跑一份：

1. Fork 本仓库（或复制项目文件新建仓库），修改 `README.md`、`site/index.template.html` 里的用户名/仓库名。
2. 在仓库 `Settings → Actions → General → Workflow permissions` 选择 **Read and write permissions**。
3. 运行 `Actions → Update IPTV Playlist → Run workflow`。
4. `Settings → Pages → Branch` 选择 `gh-pages` 分支的 `/ (root)` 并保存，即可获得自己的 Pages 地址。

> 工作流使用内置 `GITHUB_TOKEN` 推送 `gh-pages` 分支，无需额外配置 Secret。

## 工作流说明

`.github/workflows/update-playlist.yml`：

- 触发方式：每天 UTC 22:00 / 10:00（北京时间 06:00 / 18:00）、手动 `workflow_dispatch`、以及 `main` 分支上修改脚本/配置/模板后的 push。
- 任务：`src/run-all.ps1` 依次执行抓取 → 解析 → 多轮测速 → 生成产物；随后把报告写入 Actions Summary、上传 Artifact，并通过 `peaceiris/actions-gh-pages` 发布到 `gh-pages` 分支。
- 单次运行约 20–60 分钟（取决于候选数量和网络情况），工作流超时设为 330 分钟。

### 目录结构

```text
.
├─ .github/workflows/update-playlist.yml   # GitHub Actions 工作流
├─ config/
│  ├─ sources.ps1                           # 开源列表来源配置
│  ├─ spx-files.txt                         # SPX372928/MyIPTV 的文件清单
│  └─ epg_channels.csv                      # 51zmt 频道 id 映射表
├─ src/
│  ├─ prober2.cs                            # C# 测速探针（HLS 解析 + 字节校验 + TTFB/吞吐）
│  ├─ run-all.ps1                           # 一键流水线
│  ├─ fetch-sources.ps1                     # 下载开源列表
│  ├─ parse-sources.ps1                     # 解析 m3u/txt 为候选 CSV
│  ├─ test-sources.ps1                      # 多轮测速与汇总
│  └─ build-playlist.ps1                    # 归一化/排序/备用源/EPG/报告/站点生成
├─ site/index.template.html                 # Pages 首页模板
├─ public/                                  # 初始发布产物（工作流每次覆盖）
└─ work/                                    # 运行时临时目录（已 .gitignore）
```

## 本地运行

需要 PowerShell 7+（`pwsh`）：

```powershell
# 完整跑一遍
pwsh ./src/run-all.ps1

# 快速调试（只抽样 500 条候选，不下载太多）
$env:MAX_CANDIDATES = '500'
$env:ROUND_WAIT_SECONDS = '10'
pwsh ./src/run-all.ps1
```

可调环境变量：

| 变量 | 默认 | 说明 |
|---|---|---|
| `ROUNDS` | `4` | 测试轮数（最少 3） |
| `MIN_PASSES` | `3` | 收录所需的最少通过次数 |
| `FIRST_CONCURRENCY` | `192` | 首轮全量初筛并发 |
| `RECHECK_CONCURRENCY` | `96` | 后续复核轮并发（过高易误判超时） |
| `ROUND_WAIT_SECONDS` | `30` | 轮次之间的等待秒数 |
| `MAX_CANDIDATES` | `0` | 只抽样测试 N 条（0 = 全量） |

## 注意事项与免责声明

- **运行器地区**：GitHub Actions 托管运行器位于海外，很多国内 IPTV 源对海外 IP 有区域限制或速度较慢，Actions 上的通过率与速度**不代表国内家庭宽带**的实际效果。如果希望测出国内真实可用性，可给仓库添加一台国内 `self-hosted` runner，并把工作流 `runs-on` 改成 `self-hosted`。
- 测速值随运营商、时段、并发负载变化，列表只代表检测时刻的结果。
- 直播源具有时效性，失效后请等待下一次自动更新，或切换列表里的同名备用线路。
- 本项目只汇总和检测公开的开源列表，**不存储、不托管任何直播流**；如有侵权请联系删除。请在当地法律法规允许的范围内使用，仅供技术学习与测试。

## License

MIT