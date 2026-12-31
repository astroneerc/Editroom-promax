<img src="Editroom/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="88" alt="Editroom promax">

# Editroom promax

**开源多轨视频剪辑器，支持 Apple 芯片 Mac 和 Windows 预览版。** 基于 [Editroom 1.3.12](https://github.com/robbietilton/Editroom/tree/v1.3.12) 开发，参考剪映的操作流程。手动剪辑、添加特效和导出视频都可以在本地完成，无需登录。

[版本说明](https://github.com/astroneerc/Editroom-promax/releases/tag/v1.3.12.9) · [完整源码](https://github.com/astroneerc/Editroom-promax/archive/refs/heads/main.zip) · [更新日志](CHANGELOG.md) · [反馈与建议](https://github.com/astroneerc/Editroom-promax/issues) · [English](README.en.md)

## 下载

| 设备 | 下载 | 启动方式 |
| --- | --- | --- |
| Windows 10 / 11 · Intel 或 AMD 64 位 | [Windows 0.1.0 预览版](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0.zip) | 解压后运行 `Editroom Studio.exe` |
| Windows on Arm | [同一个 Windows 压缩包](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0.zip) | 解压后运行 `Editroom Studio ARM64.exe` |
| Apple 芯片 Mac · macOS 14+ | [Mac 1.3.12.9 · 构建 109](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-macOS-1.3.12.9-arm64.zip) | 解压后打开 `Editroom Studio.app`，也可以[从源码构建](#在-mac-上从源码运行) |

[下载校验值](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/SHA256SUMS.txt) · [Windows 独立源码包](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0-Source.zip) · [Windows 操作指南](windows/README.md)

Mac 包使用本机临时签名，未做 Apple 公证。Windows 两个程序均未做发布者签名，尚未在 Windows 实机验证启动。若系统拦截，可在 Mac 上自行编译，或在 Windows 上用新版 Edge / Chrome 打开压缩包里的 `Editroom Studio.html`。桌面程序需要 [WebView2](https://developer.microsoft.com/microsoft-edge/webview2/)。

## 这次更新了什么

| 功能 | 数量 | 用法 |
| --- | ---: | --- |
| 画面特效 | 98 | 叠加飘雪、漏光、胶片颗粒、分屏等效果，调整顺序、起止位置和强度变化。 |
| 花字 | 80 | 选择描边、渐变、立体字或气泡样式，文字仍可编辑。 |
| 贴纸 | 54 | 在播放头位置添加箭头、标记或表情，调整位置和时长。 |
| 滤镜 | 48 | 包含 8 款经典滤镜和 40 款新增滤镜，可调混合强度。 |
| 转场 | 514 | 21 类，新增初雪溶解、樱花交叠等 12 个氛围叠化。 |
| 片段动画 | 68 | 入场、出场各 28 个，另有 12 个循环动画。 |
| 音频均衡 | 18 | 给人声和环境声选预设，再按需要微调。 |

## 在 Mac 的主画面试看

单击滤镜或贴纸，直接在主画面试看。单击转场，循环预览相邻两个镜头的接缝。试看期间可以调强度或时长。点「应用」或「添加」才写入工程。按 Esc、点击画面或移动播放头即可退出。

- 在「片段 → 创作素材」中打开滤镜、特效、花字或贴纸。双击卡片也可以直接应用。预览期间不会添加片段，也不会产生撤销记录。
- 滤镜优先预览选中的视频或图片。没选片段时，先试看播放头下的画面。应用滤镜前请选中要修改的片段。
- 预览转场时，选中接缝或相邻的两个片段。没有可用接缝时会显示「示例预览」。动态效果在系统开启「减弱动态效果」时显示静帧。
- 在 Windows 上先选中片段，再单击左侧预设。两个平台的字体和渲染实现有差异。

![Mac 主播放器中的转场预览](docs/mac-viewer.png)

本项目不提供剪映会员素材、云端模板或在线 AI 服务。

![Mac 版花字、画面特效与贴纸面板](docs/mac-presets.png)

## 在 Windows 上试剪

![Windows 编辑器的花字、预览和时间线](docs/windows-preview.png)

点「试剪示例」或打开[《山海之间》示例工程](Examples/Mountains.roomstudio)，选中 V2 的标题换一款花字。点 V1 右侧的镜头更换转场，按空格回放。示例时长 5 秒，不需额外素材。[查看导出样片](https://raw.githubusercontent.com/astroneerc/Editroom-promax/v1.3.12.9/Examples/Mountains.mp4)

- **剪辑**　导入视频、图片、音频或 SRT。拖动片段两端裁剪，Ctrl+B 分割，Ctrl+Z 撤销。
- **字幕**　选中一条字幕，套用花字后点「样式应用到同轨文字」。点「导出本轨 SRT」保留文本和时码。
- **保存**　Ctrl+S 下载工程副本，Ctrl+E 导出 MP4 或 WebM。预览版没有自动存档，请确认下载完成再退出。
- **跨平台**　`.roomstudio` 只记录剪辑信息。保留原始素材，重开工程后重新关联。建议用副本测试。Windows 尚未移植自动转录字幕、复杂变速、蒙版、HDR、插件及 Mac 的 AI / MCP 功能。

Windows 编辑器已在 macOS 上的 Chromium 中验证导入、剪辑、字幕、工程重连和带声音的视频导出。WebGL 2 用于渲染，WebCodecs 决定设备可用的编码格式。长项目建议先做短片试导。

> **特别感谢 Editroom 原作者 [Robbie Tilton](https://github.com/robbietilton) 和[所有贡献者](https://github.com/robbietilton/Editroom/graphs/contributors)。** 正是因为你们开源了 Editroom，promax 版才得以沿用原有的时间线、播放引擎和导出功能，继续打磨剪辑体验。

## 项目背景

在 Mac 上剪采访时，删掉两秒停顿，后面的字幕和同期声要跟着画面走，铺在底下的音乐却要留在原位。在 Editroom promax 里，锁定音乐轨，打开「自动收拢」和「全轨联动」，再删掉主轨上的停顿，字幕和同期声就会一起前移两秒。

promax 版围绕这类剪辑需求，增加了多轨联动、片段编组、原声恢复、转场、片段动画和字幕编辑等功能。这个版本由 [@astroneerc](https://github.com/astroneerc) 独立维护，与剪映官方无关联。转场效果由项目自行渲染，未打包剪映的特效素材。

**项目后续会持续更新。** 欢迎在 [Issues](https://github.com/astroneerc/Editroom-promax/issues) 留下你最希望补上的功能。描述一下你在剪映里怎么操作、希望时间线发生什么变化，就能帮助我们复现你的剪辑场景。

## Mac 版常用操作

| 剪辑任务 | 操作与效果 |
| --- | --- |
| 修改粗剪，保持音画同步 | 在 V1 主轨删除片段时，「自动收拢」合上空隙，「全轨联动」同步裁切其他未锁定轨道。静音轨也会参与，想让素材留在原位请锁轨。 |
| 找回误删的同期声 | 右键视频，选择「恢复原始音频」。软件根据原素材的入点、出点和速度补齐缺失的声音，保留已对齐的部分。原素材需在线且含有音频。 |
| 衔接两个镜头 | 选中同一轨道上两个相邻镜头的接缝，打开「片段 → 转场库」。可在 21 类、514 个转场预设中选择并调整时长。 |
| 给单张照片添加动画 | 选中照片，打开「片段 → 片段动画」，设置入场和出场。动画在片段内部完成，剪辑点保持不动。 |
| 处理双语字幕 | 「片段 → 导入 SRT 字幕」按原时码添加可编辑的字幕。时间重叠的条目自动分轨。选中文本片段后可单独导出 SRT。 |
| 管理多版剪辑 | 在工程库置顶常用工程。在时间线上可以编组、停用单个片段、静音、替换素材、旋转或翻转画面。 |

## 在 Mac 上从源码运行

需要 **Apple 芯片 Mac、macOS 14 或更高版本、完整版 Xcode**。已在 Xcode 26.6 的 Swift 5 语言模式下验证。第一次使用 Xcode，请先打开它并完成组件安装。

Xcode 工程名仍是 `EditroomStudio`，编译后生成 `Editroom Studio.app`。

**使用 Xcode**　[下载并解压源码](https://github.com/astroneerc/Editroom-promax/archive/refs/heads/main.zip)，打开 `EditroomStudio.xcodeproj`，选择 **EditroomStudio** 和 **My Mac**，按 ⌘R 运行。

**使用终端**　运行以下命令构建并打开 Release 版。

```bash
git clone https://github.com/astroneerc/Editroom-promax.git
cd Editroom-promax
./build.sh
open "build/Build/Products/Release/Editroom Studio.app"
```

应用使用本机临时签名，无需填写开发团队。当前版本没有自动更新。若部分素材无法通过 AVFoundation 读取，可另行安装 [FFmpeg](https://ffmpeg.org/)。使用 Homebrew 时运行 `brew install ffmpeg`。仓库不附带 FFmpeg 二进制文件。

## 在 Mac 上剪出第一段视频

1. 在「工程库」点「新建工程」，选好保存位置、画面比例和帧率。横屏用 16:9，竖屏用 9:16，也可以选择 1:1 方形。
2. 按 **⌘I** 导入素材，把视频拖到 V1。将播放头放在要删除的停顿两端，分别按 **⌘B** 分割。
3. 锁定要保留原位的轨道，打开「自动收拢」和「全轨联动」，选中中间的片段按 **Delete**。回放检查剪辑点，按 **⌘Z** 可以撤销。
4. 按 **⌘S** 保存工程。按 **⌘E** 打开导出面板，选择 MP4 视频或 WAV 音频。视频支持 H.264 和 HEVC。

> **保留原素材。** `.roomstudio` 工程记录剪辑操作和素材路径。迁移工程时请一起拷贝素材。promax 版可以打开 `.room` 和 `.cutplay`，建议另存为 `.roomstudio`，因为上游 Editroom 可能无法读取新增的转场和其他扩展。

## Mac 版可选的 AI 辅助剪辑

在 **Settings → Magic** 中可以连接支持的 AI 客户端，例如通过 Codex 使用 ChatGPT，或通过 Claude Code 使用 Claude。连接后，可先在客户端试一条只读请求。

> 读取当前工程，按时间顺序列出 V1 上每个镜头的素材名、起止时间和时长。标出相邻镜头间超过半秒的空隙，先不要修改时间线。

应用默认开启本机 MCP 服务，通常监听 `127.0.0.1:47938`。本机应用可以通过它读取和修改当前工程。不需要时，在 **Settings → Magic** 关闭 **Let AI apps edit in Editroom**。使用外部 AI 服务前，请确认所选内容可以分享给该服务。

## 参与开发

Windows 的构建步骤、渲染数据同步方法和预设检查见 [Windows 开发指南](windows/README.md)。Mac 发布包可用 `./package-mac.sh` 构建，产物位于 `dist/`。

想改动联动剪辑的规则，可以从 [StudioRipple.swift](Editroom/Model/StudioRipple.swift) 看起。反馈问题时请附上系统版本、复现步骤、预期效果和实际结果。工程可能含有本地路径和历史提示词，建议用合成素材复现，并检查截图和日志后再公开。

| 想修改的功能 | 源码入口 |
| --- | --- |
| 工程数据、跨轨剪辑、字幕、原声恢复 | [Model](Editroom/Model) |
| 播放、合成、转场渲染、声音、导出 | [Engine](Editroom/Engine) |
| 时间线交互、工程库、转场面板 | [UI](Editroom/UI) |
| 快捷键、应用入口、回归测试 | [App](Editroom/App) |
| 外部客户端连接、辅助剪辑 | [MCP](Editroom/MCP) · [Magic](Editroom/Magic) |

提交 Pull Request 前，可以在项目根目录运行 `./check.sh`。脚本会构建 Debug 版，用[合成时间线](Tests/timeline.json)检查跨轨裁切、撤销与重做、工程读写、字幕和原声恢复。测试覆盖 514 个转场的时长和序列化、花字移除后的样式还原、叠加特效和强度插值。实际渲染效果请再用素材回放确认。

## 许可与来源

原版 [Editroom](https://github.com/robbietilton/Editroom/commit/0e31a5173613426cace47c9794918709bb091ab3) 的版权声明中保留了 Wonder Assembly LLC 的署名。本项目沿用 [MIT 许可证](LICENSE)，允许使用、修改、商用和再分发。分发软件副本或实质性部分时，请保留原版权声明及许可声明。

部分转场名称和默认时长改编自 GuanYixuan 的 [pyJianYingDraft](https://github.com/GuanYixuan/pyJianYingDraft/blob/main/pyJianYingDraft/metadata/transition_meta.py)，这部分数据适用 [Apache 2.0 许可证](Editroom/Resources/pyJianYingDraft-LICENSE.txt)。转场分组、标识和渲染由 promax 版独立实现。相关来源及改动见[第三方说明](Editroom/Resources/NOTICE.txt)。

Windows 版使用 WebView2、Go、Mediabunny 和 Phosphor Icons 等组件，许可和对应源码地址见 [Windows 第三方说明](windows/Licenses/NOTICE.txt)。
