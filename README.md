<img src="Editroom/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="88" alt="Editroom Studio">

# Editroom Studio

[English](README.en.md) · macOS 14+ · Apple 芯片 · Swift

Editroom Studio 是基于 [Editroom 1.3.12](https://github.com/robbietilton/Editroom/tree/v1.3.12) 独立开发的社区增强版。这个仓库提供 **1.3.12.7（构建 107）** 的源码，重点是多轨剪辑、转场、字幕和原声恢复。Studio 与上游项目分别维护。

## 试试这几个操作

| 剪辑任务 | 操作 |
| --- | --- |
| 删掉一段画面，让字幕和声音同步合拢 | 打开「自动收拢」和「全轨联动」，再删除 V1 上的片段。需要原地保留的轨道请先锁定。 |
| 补回剪掉的同期声 | 右键视频，选择「恢复原始音频」。Studio 根据入点、出点和速度补齐缺失区间，保留已对齐的声音。 |
| 给两个镜头加转场 | 在同一轨道的相邻镜头之间选中接缝，打开转场库。目录包含 502 个转场预设，可调整时长。 |
| 只让一张照片淡入或推近 | 选择「片段动画」，单独设置入场或出场。动画在片段内部播放，不移动剪辑点。 |
| 导入有重叠的双语字幕 | 选择「导入 SRT 字幕」。重叠条目会分配到不同轨道。可用「导出 SRT 字幕」保存字幕。 |

工程库支持置顶和最近打开的项目。时间线还支持编组、单片段静音或停用、替换素材、旋转和翻转。

## 从源码运行

需要 Apple 芯片 Mac、macOS 14 或更高版本和完整版 Xcode。已在 Xcode 26.6、Swift 5 语言模式下编译。首次使用 Xcode 时，请先完成它的组件安装。

```bash
git clone https://github.com/astroneerc/EditroomStudio.git
cd EditroomStudio
./build.sh
open "build/Build/Products/Release/Editroom Studio.app"
```

也可以直接打开 `EditroomStudio.xcodeproj`，选择 **EditroomStudio** 和 **My Mac**，按 ⌘R。项目使用本机临时签名，无需填写开发团队或下载 Swift 包。此版本没有自动更新，也没有附带经公证的安装包。

- **可选格式支持**　AVFoundation 无法读取部分素材时，Studio 会尝试调用本机的 [FFmpeg](https://ffmpeg.org/)。可用 `brew install ffmpeg` 安装。仓库不包含 FFmpeg 二进制文件。
- **工程兼容性**　支持打开 `.room` 和 `.cutplay`。请把修改保存为 `.roomstudio`，为上游 Editroom 保留原文件。它可能无法读取 Studio 的转场和其他扩展。
- **本机连接**　默认启用本机 MCP 服务，通常使用 `127.0.0.1:47938`。本机应用可以通过它读写当前工程。无需此功能时，在 **Settings → Magic → Let AI apps edit in Editroom** 关闭。外部 AI 功能依赖对应客户端和账号，使用前请确认素材适合交给所选服务。

## 验证修改

```bash
./check.sh
```

脚本构建 Debug 版，使用 [合成时间线](Tests/timeline.json) 检查跨轨裁切、撤销和重做、工程读写、双语 SRT、原声补齐、转场时长和序列化。测试不需要个人工程或媒体文件。转场测试覆盖全部 502 个预设的时间线逻辑，不逐帧判断视觉效果。

| 需要修改的功能 | 源码入口 |
| --- | --- |
| 工程数据、时间线、字幕、原声恢复 | [Model](Editroom/Model) |
| 播放、合成、转场渲染、音频、导出 | [Engine](Editroom/Engine) |
| 时间线交互、工程库、转场面板 | [UI](Editroom/UI) |
| 应用入口、快捷键和回归测试 | [App](Editroom/App) |
| 本机代理连接与辅助剪辑 | [MCP](Editroom/MCP) · [Magic](Editroom/Magic) |

提交问题时请附上 macOS 版本、Xcode 版本、复现步骤和预期结果。工程文件可能包含素材路径和历史提示词，请用合成素材复现并检查截图和日志。

## 许可和来源

本项目沿用 [MIT 许可证](LICENSE)，保留原作者 Wonder Assembly LLC 的版权声明。上游基线为 [0e31a51](https://github.com/robbietilton/Editroom/commit/0e31a5173613426cace47c9794918709bb091ab3)。

部分转场名称和默认时长改编自 GuanYixuan 的 [pyJianYingDraft](https://github.com/GuanYixuan/pyJianYingDraft/blob/main/pyJianYingDraft/metadata/transition_meta.py)，适用 [Apache 2.0](Editroom/Resources/pyJianYingDraft-LICENSE.txt)。分组、标识及渲染实现由 Studio 单独编写。详见[第三方说明](Editroom/Resources/NOTICE.txt)。
