# 更新日志 · Changelog

## [Mac 1.3.12.9 (109) · Windows 0.1.0 preview](https://github.com/astroneerc/Editroom-promax/releases/tag/v1.3.12.9)

### 下载与试剪 · Downloads

- [Windows 0.1.0 预览版 · x64 和 ARM64](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0.zip) ｜ [Windows 独立源码](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0-Source.zip)
- [Mac 1.3.12.9 · Apple 芯片 · macOS 14+](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-macOS-1.3.12.9-arm64.zip)
- [SHA-256 校验值](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/SHA256SUMS.txt) ｜ [中文指南](https://github.com/astroneerc/Editroom-promax/blob/v1.3.12.9/README.md) ｜ [English guide](https://github.com/astroneerc/Editroom-promax/blob/v1.3.12.9/README.en.md)
- [《山海之间》5 秒样片](https://raw.githubusercontent.com/astroneerc/Editroom-promax/v1.3.12.9/Examples/Mountains.mp4) ｜ [示例工程](https://github.com/astroneerc/Editroom-promax/blob/v1.3.12.9/Examples/Mountains.roomstudio)

### 更新内容

- **Mac 主画面预览**　单击滤镜或贴纸，直接在主画面试看。单击转场，循环预览相邻两个镜头的接缝。试看期间可以调强度或时长。点「应用」或「添加」才写入工程。按 Esc、点击画面或移动播放头即可退出。
- 两个平台提供 98 款画面特效、80 款花字、54 款贴纸、48 款滤镜、68 个片段动画和 18 个音频均衡预设。新增 12 个氛围叠化，转场库现有 21 类、514 个转场。
- 在 Mac 的「片段 → 创作素材」中叠加特效，调整生效区间和强度。移除花字时还原原有文字样式。
- 首次提供 Windows 预览版。用「试剪示例」打开《山海之间》，改标题、换转场、按 Ctrl+E 导出 MP4 或 WebM。导入 SRT 后可以整轨统一字幕样式。
- Mac 和 Windows 可交换基础剪辑数据。迁移时请同时保留原素材和工程副本。Windows 尚未移植自动转录、复杂变速、蒙版、HDR、插件、AI 或 MCP。

### 使用前请注意

Mac 包使用临时签名，未经 Apple 公证。Windows 程序未签名，需 WebView2，实机启动待验证。也可用新版 Edge 或 Chrome 打开包内的 `Editroom Studio.html`。Windows 预览版没有自动存档，退出前请按 Ctrl+S 并确认工程已保存。

### English

**Mac viewer** · Click a filter or sticker to see it in the main viewer. Click a transition to loop the cut between adjacent shots. Adjust strength or duration, then choose Apply or Add to commit. Press Esc, click the viewer or move the playhead to cancel.

This update brings the first Windows preview and a shared catalog of 98 picture effects, 80 lettering styles, 54 stickers, 48 filters, 68 animations, 18 EQ presets and 514 transitions. Try the five-second demo, restyle the title and export a short video. Keep project copies and the original media for relinking.

The Mac build is ad hoc signed without Apple notarization. The unsigned Windows launchers need WebView2 and await native Windows testing. The bundled HTML editor was tested in Chromium on macOS, including MP4 and WebM export with sound. Use Ctrl+S to save before closing.

特别感谢原作者 [Robbie Tilton](https://github.com/robbietilton) 和[所有贡献者](https://github.com/robbietilton/Editroom/graphs/contributors)。

## [Mac 1.3.12.7 (107)](https://github.com/astroneerc/Editroom-promax/tree/0b724917d244d9ecf0da6f93116f34220a2626c0)

首次开源 Mac 版源码和 Xcode 工程，提供多轨联动、原声恢复、字幕编辑及 20 类共 502 个转场。

Initial public Mac source release with synchronized editing, original audio restoration, subtitles and 502 transitions across 20 groups.
