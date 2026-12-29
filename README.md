<div align="center">

<img src="assets/AppIcon-1024.png" width="112" alt="岛仔 · Daozai for macOS" />

# 岛仔 · Daozai for macOS

**一座小岛，装下 macOS 桌面日常。**

使用原生 **Swift + SwiftUI + AppKit** 打造的 macOS 桌面信息岛，致敬开源项目 [Renly1994/xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai)。

[![Latest Release](https://img.shields.io/github/v/release/keer6/daozai-macos?color=7955b8&label=最新版本)](https://github.com/keer6/daozai-macos/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon%20%2F%20Intel)-000000?logo=apple)](https://github.com/keer6/daozai-macos/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/badge/License-MIT-3cbf91)](LICENSE)
[![Inspired By](https://img.shields.io/badge/Inspired%20by-xiaotang--daozai-7955b8)](https://github.com/Renly1994/xiaotang-daozai)

**简体中文** · [English](README_EN.md) · **[下载 macOS 成品版](https://github.com/keer6/daozai-macos/releases/latest)** · [更新记录](CHANGELOG.md) · [开源致敬声明](NOTICE)

</div>

> **开源致敬声明**：本项目是面向 macOS 平台的独立原生复刻实现，视觉设计、刘海廓形、皮肤体系、矢量小岛宠物与交互理念均致敬并适配自优秀开源项目 **[岛仔 · xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai)**（MIT License，原版面向 Windows / Rust + egui）。本项目并非原仓库官方版本；如果你使用 Windows，请前往原仓库支持原作者并点亮 Star！完整归属声明见 [NOTICE](NOTICE)。

![八款原生与动态皮肤及形态预览](assets/preview-skins.png)

![十四大效率模块与 Apple Silicon 硬件监控预览](assets/preview-pages.png)

---

## 核心特性

### 1. 原生 macOS 灵动岛、多边停靠与交互升级
- **非激活置顶浮窗（`NSPanel`）**：操作切歌、喝水打卡、复制剪贴板不抢占前台应用焦点；支持全屏 Space、岛外精准点击穿透、可选「在截图和录屏中隐藏」（`NSWindow.sharingType = .none`）。
- **MacBook 物理刘海左右翼适配与自定义**：在带刘海的 MacBook 屏幕上自动读取物理刘海宽度，收起态以左右翼自然包裹摄像头；支持**收起两翼高度（自动 / 28–40pt）与对齐方式（内靠 / 均衡）自定义**，窄屏自动折叠低优先级常驻项并显示 **`+N` 溢出徽章**，绝不遮挡或裁切。在外接显示器上自动切回紧凑横排形态。
- **多边停靠（顶部 / 左侧 / 右侧）**：除顶部刘海/胶囊外，支持停靠屏幕左/右边缘并收起为 `36pt` 纵向信息条，点击或手势呼出 `464 × 232` 向内滑出卡片。
- **双屏 / 多屏切换与鼠标跟随**：支持固定到任意显示器，或开启「跟随鼠标所在屏幕」自动切换，并实时适配每块屏幕的几何尺寸。
- **触控板双指手势 & 拖入即显投放区**：支持双指水平轻扫翻页（智能惯性防抖并避让横向滚动条）、收起态双指下滑展开 / 顶部栏上滑收起；拖拽文件靠近停靠边缘 `44pt` 捕获带时秒显置物架投放区，移出未投放自动回弹收起。
- **窗口遮挡避让、OLED 像素偏移 & 能效优化**：零权限检测浏览器或指定窗口遮挡并自动缩为极简胶囊；支持可选 **OLED 像素偏移**防烧屏、系统「减弱动态效果」适配、收起态轻柔悬停反馈，以及闲时自动停用高频轮询与硬件采样的低功耗调度。
- **八款皮肤 × 两种形态**：**经典黑、奶油、毛玻璃·浅、毛玻璃·深、液态玻璃（macOS 26+ 原生 `NSGlassEffectView` 折射）、悬浮云**（随专辑封面主色与光标律动，致敬原版 `@hanhb123` 创意），以及全新 **雪夜落雪、听雨细雨** 两款动态氛围皮肤；全部支持 **刘海（外翻肩廓形）** 与 **胶囊** 两种形态，支持 80%–140% 自适应屏幕缩放、极简收起、折叠刘海纯黑融合与「降低透明度 / 减弱动态效果」无障碍退化。
- **消息未读提醒（Dock 角标）与会议免打扰**：授予「辅助功能」权限后读取微信、QQ、企业微信、飞书、钉钉、Telegram、Discord、Slack 的 Dock 未读角标，在小岛提示并一键切窗（不读取聊天正文）；会议进行中或摄像头/麦克风活跃时自动静音非关键提醒。
- **macOS 生态联动（`daozai://` URL Scheme + 快捷指令 + 专注模式）**：注册原生 `daozai://` 协议（支持 `toast` / `page` / `timer` / `cmd` / `toggle` / `minimal` / `passthrough` / `awake` / `pickcolor`），终端脚本、AI Hook、Raycast、Alfred 与 Apple 快捷指令可一键向小岛推送通知与控制指令；工具箱内置 **Apple 快捷指令启动器**（支持置顶与一键运行）；**零权限自动感应 macOS 专注模式 / 勿扰状态**，自动静音非关键弹窗并在收起栏显示月牙标。
- **原生系统能力与正式版体验**：展开卡片默认采用统一固定尺寸（`464 × 232`，切页零跳动），**展开态同样实时显示可交互悬浮提醒（含一键入会 / 复制按钮）**，充电时清晰展示 `⚡百分比`；支持可自定义全局快捷键（`⌥Space` / `⌃Space` / `⌘⇧D`，展开后 `←`/`→` 翻页、`1`–`9` 直达模块、音乐页 `Space` 播停、`Esc` 收起）与**独立动作热键（`⌃⌥M` 极简细线 · `⌃⌥P` 鼠标穿透 · `⌃⌥C` 取色 · `⌃⌥W` 工作台）**、**鼠标穿透模式**、**悬停圆点切页**、**设置窗口实时搜索**、**全模块中/英文双语切换**、**首次启动 3 步新手引导**、**非敏感配置导出/恢复**、**应用内 SHA-256 校验一键更新（含异常自动回滚）**、全屏视频/游戏自动避让、一键防休眠、`SMAppService` 开机自启与锁屏/休眠自动恢复。

### 2. 岛仔矢量宠物伙伴
- 忠实移植原版 [pet.rs](https://github.com/Renly1994/xiaotang-daozai/blob/main/src/pet.rs) 的状态机与表情细节：目光跟随鼠标移动、自然眨眼、听歌戴蓝色耳机拿麦克风唱歌、专注时眯眼、低电量抱电池、高 CPU 负载吹小风扇、深夜盖被子打盹冒 `z`、喝水/完成待办触发互动反馈。

### 3. 十四大内置功能页（支持拖拽排序、箭头、圆点、键盘、鼠标水平滚轮与双指手势翻页）
1. **音乐与歌词**：原生联动 Apple Music / Spotify / 网易云播放控制、**收起态迷你专辑封面 + 2pt 底部实时播放进度细线**、**音乐页主色环境光晕与丝滑切歌过渡**、进度条拖动、**无播放时快捷启动常用播放器**、**点击专辑封面直达播放器**、音量微调、**CoreAudio 音频输出设备一键切换**与**页内歌词时间偏移微调（±0.5s）**；安装 `media-control`（`brew install media-control`）后自动启用全局「正在播放」桥接（支持 Chrome / Safari / B站 / QQ 音乐 / 网易云等）；自动拉取 LRCLIB 与网易云同步 LRC 歌词，支持 5 行同步歌词与「岛上单行歌词」。
2. **番茄专注**：专注 / 休息双模式圆环倒计时，收起态常驻进度，完成时播放提示音并发送系统通知。
3. **健康提醒**：饮水目标进度环（喝一口 / 撤销 / 定时提醒）与久坐活动提醒。
4. **文件置物架 & 剪贴板历史（内置端侧 OCR / PDF 合并 / 多文件拖出）**：拖拽文件到小岛临时收集（支持**拖入后保持展开**、**多选操作**与排序）、点击打开 / 访达定位 / **原生 `NSDraggingSession` 多文件一次拖出**或**一键隔空投送（AirDrop）**；内置**批处理导出工具**（一键打包 ZIP、JPEG 压缩、**HEIC/WebP/JPG 无损转 PNG**、PNG 半缩、纵向拼图、**`PDFKit` 多份 PDF 合并**导出至 `~/Downloads/岛仔导出/`）与基于苹果原生 **Vision + PDFKit 的 100% 离线图片/截图 OCR 与 PDF 文本提取（支持一键复制或转为待办）**；自动记录最近 30 条文字与**图片/截图缩略图**（跳过密码管理器敏感项）、识别高亮 4–8 位验证码，并提供**严格显式手动确认的剪贴板 AI 翻译 / 润色**（复用钥匙串中的 DeepSeek / 中转站密钥）。
5. **待办清单**：支持单次、每天、工作日、每周重复规则，**支持定时提醒时间（`HH:mm`）与按提醒时间排序**，新的一天自动重置并持久化，支持右键排序与一键清除已完成。
6. **日程与农历**：原生接入 macOS EventKit 系统日历（iCloud / Google / 飞书等）+ **HTTPS / `webcal://` `.ics` 订阅日历** + 本机新建日程，自动识别腾讯会议 / 飞书 / 钉钉 / Zoom / Google Meet / Teams 等会议链接并提供**一键入会**与**日程临近提前 5/10/15 分钟岛顶提醒**，月历完整支持 5/6 周月份并自带中国农历与传统节日。
7. **当地天气**：支持 **Open-Meteo（免费免 Key）** 与 **和风天气（QWeather，专属 Host + 钥匙串 API Key，内置每月 5,000 次预算保护）** 双数据源切换；支持自动定位与**多城市快捷切换**（最多保存 5 个常用城市），展示体感/湿度/风速、**点击切换日出日落太阳弧线视图**及 7 日高低温双曲线，支持离线缓存与常驻温度。
8. **时光之岛**：将未来 16 小时逐小时天气预报、今日日程（含一键入会）与待办清单融合在一条可点选与**「一键漫游」**的天色时间轴里，随所选时刻自动切换晨昏天色，并可在岛内直接勾选完成待办。
9. **系统性能（Apple Silicon 深度适配）**：原生 Mach / IOKit / `getifaddrs` 实时采样 CPU（分核柱状图 + SoC 核心温度）、Apple Silicon GPU 占用与显存、整机实时功率（W）、内存、磁盘读写与实时网速波形；支持**收起栏自由选配常驻指标（CPU / 内存 / 网速 / 功耗）**，**点击 CPU / 内存卡片原地切入 Top 5 进程占用榜**。
10. **无线设备与蓝牙**：通过 IOKit HID 与蓝牙服务展示妙控键鼠、AirPods（左/右耳 + **充电盒电量**）及常见蓝牙外设电量圆环，支持**上次电量缓存防闪烁、重连防抖弹窗、电量常驻收起岛与低电量（≤20%）充电提醒**。
11. **AI 额度监控**：支持 DeepSeek、GLM Coding Plan、MiniMax Coding Plan、OpenCode Go、NewAPI / OneAPI / Sub2API / 通用中转站（含协议自动探测），以及本机 Codex、Kimi Code、Kiro、Claude Code 只读用量读取；提供环形进度、可调小数位余额、重置倒计时、账号排序与过期提示，支持主账号收起态常驻显示。
12. **IMAP 邮箱与验证码**：纯原生 `Network.framework` TLS IMAP4rev1 客户端，支持 QQ、163、126、腾讯企业邮、iCloud、Gmail 与自定义 993+ 服务器；支持岛内搜索、**仅未读 / 仅验证码筛选**、正文阅读、**一键打开网页版邮箱**、标记已读/移至废纸篓，自动识别中英日韩多语言验证码并提供一键复制、岛顶弹窗与系统通知。
13. **办公工作台（速记指令 × 一键日报 × 随手便签）**：一句话自然语言速记待办/日程/倒计时或执行快捷系统指令（切皮肤、防休眠、鼠标穿透等）；一键聚合今日待办、日程、专注与饮水生成 Markdown 日报并复制；内置可置顶的随手便签本。
14. **效率工具箱（多组倒计时 × 世界时钟 × 零权限屏幕取色 × Apple 快捷指令）**：独立于番茄钟的 `1m/3m/5m/10m/15m` 快捷倒计时（收起态常驻读秒）；支持最多 6 座国际城市多时区实时对照；内置 macOS 原生 `NSColorSampler` 屏幕吸管（零录屏权限），一键复制 `HEX` / `RGB` / `HSL`；支持浏览、置顶并一键执行本机 **Apple 快捷指令（Shortcuts）**。

### 4. `daozai://` URL Scheme 自动化与系统 HUD
- **自动化协议**：支持 `daozai://toast?title=...&detail=...&icon=...&color=...`、`daozai://page/<模块>`、`daozai://timer?m=10&label=泡茶`、`daozai://cmd?q=...` 以及 `toggle / minimal / passthrough / awake / pickcolor / settings`，便于与终端构建脚本、Raycast、Alfred 或快捷指令无缝联动。
- **系统状态 HUD**：调节系统音量 / 静音、屏幕亮度调节、**输入法中 / 英切换**、切换大写锁定、电源充放电切换、蓝牙连接/低电量、macOS 专注模式状态、防休眠开关与 Wi-Fi / 以太网连接状态变化均在小岛顶部平滑提示。

---

## 下载安装（推荐）

### 方式一：Homebrew 一行安装（推荐）

```bash
brew tap keer6/daozai https://github.com/keer6/daozai-macos
brew install --cask daozai
```

### 方式二：从 GitHub Releases 下载

前往 **[GitHub Releases 最新版本](https://github.com/keer6/daozai-macos/releases/latest)** 下载由 GitHub Actions 自动编译打包的通用二进制成品：

| 下载文件 | 说明 |
| --- | --- |
| `Daozai-v版本号-macos-*.dmg` | **推荐**。双击挂载后将 `Daozai.app` 拖入 `Applications` 即可使用 |
| `Daozai-v版本号-macos-*.zip` | 免安装压缩包，解压后直接运行 |
| `SHA256SUMS.txt` | 校验文件，可用 `shasum -a 256 -c SHA256SUMS.txt` 验证完整性 |

> **首次打开说明**：当前开源免费版本暂未做商业 Apple Developer ID 公证，首次打开若提示无法验证开发者，可右键 App →「打开」，或在终端执行 `xattr -cr /Applications/Daozai.app`。

---

## 从源码构建与发布

环境要求：**macOS 14+**、**Xcode（Swift 5.10+）**，零第三方依赖。

```bash
git clone https://github.com/keer6/daozai-macos.git
cd daozai-macos

# 运行核心单元测试
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test

# （推荐，仅需执行一次）生成本机固定签名证书，让重新编译后系统权限不再重复弹窗
chmod +x scripts/setup-local-cert.sh scripts/bundle.sh
./scripts/setup-local-cert.sh

# 编译 Release 版本、打包为 build/Daozai.app 并立即启动
./scripts/bundle.sh --release --run

# 本地生成发布产物（build/dist/ 下的 .dmg、.zip 与 SHA256SUMS.txt）
./scripts/bundle.sh --release --dist
```

推送版本标签（例如 `git tag v1.0.0 && git push origin v1.0.0`）后，[release.yml](.github/workflows/release.yml) 会自动运行测试、编译通用二进制、从 [CHANGELOG.md](CHANGELOG.md) 提取该版本更新记录并发布到 GitHub Releases。

---

## 隐私与权限说明

- 本机配置、待办、饮水记录、剪贴板历史、天气与歌词缓存均保存在 `~/Library/Application Support/Daozai`，不设自建云端服务器；AI 额度、IMAP 邮箱及和风天气密钥全部保存在本机 macOS 登录钥匙串中，绝不写入明文配置或日志，且邮件正文仅驻留内存不写盘。
- **日历权限**：按需授权，用于通过 macOS EventKit 读取系统日历日程。
- **自动化权限（Apple Events）**：控制 Apple Music / Spotify 播放时由系统弹窗请求授权。
- **蓝牙权限**：用于读取已连接蓝牙外设及耳机电量。
- **零录音 / 零相机 / 零录屏采集**：应用不包含麦克风录音、摄像头画面采集或屏幕录制权限请求。

---

## 开源许可与致谢

- 本项目原创代码遵循 **[MIT License](LICENSE)**。
- 衷心感谢 **[Renly1994/xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai)** 原作者与社区贡献者（详见 [NOTICE](NOTICE)）。
- 感谢 Open-Meteo 与 LRCLIB 提供的开放公共接口。
