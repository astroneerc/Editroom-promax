<img src="Editroom/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="88" alt="Editroom promax">

# Editroom promax

**An open-source multitrack video editor for Apple silicon Macs and Windows (preview).** Based on [Editroom 1.3.12](https://github.com/robbietilton/Editroom/tree/v1.3.12), this edition takes inspiration from Jianying (剪映). You can cut footage, apply effects and export locally without signing in.

[简体中文](README.md) · [Release notes](https://github.com/astroneerc/Editroom-promax/releases/tag/v1.3.12.9) · [Full source](https://github.com/astroneerc/Editroom-promax/archive/refs/heads/main.zip) · [Changelog](CHANGELOG.md) · [Report an issue](https://github.com/astroneerc/Editroom-promax/issues)

## Downloads

| System | Download | After extracting the ZIP |
| --- | --- | --- |
| Windows 10 / 11 · Intel or AMD 64-bit | [Windows 0.1.0 preview](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0.zip) | Run `Editroom Studio.exe` |
| Windows on Arm | [Same Windows ZIP](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0.zip) | Run `Editroom Studio ARM64.exe` |
| Apple silicon · macOS 14+ | [Mac 1.3.12.9 · build 109](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-macOS-1.3.12.9-arm64.zip) | Open `Editroom Studio.app` or [build from source](#build-and-run-on-macos) |

[SHA-256 checksums](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/SHA256SUMS.txt) · [Standalone Windows source](https://raw.githubusercontent.com/astroneerc/Editroom-promax/downloads/v1.3.12.9/Editroom-Studio-Windows-0.1.0-Source.zip) · [Windows guide](windows/README.md)

The Mac download is ad hoc signed and has no Apple notarization. The Windows executables require [WebView2](https://developer.microsoft.com/microsoft-edge/webview2/). They are unsigned and still await a native Windows launch test. You can also open `Editroom Studio.html` from the same ZIP in a recent desktop version of Edge or Chrome.

## What's new

| Presets | Count | What to try |
| --- | ---: | --- |
| Picture effects | 98 | Stack snow, film grain, light leaks or split screens. Change their order, timing and intensity. |
| Lettering styles | 80 | Use outlines, gradients, depth or speech bubbles on editable text. |
| Stickers | 54 | Add arrows, markers or expressions at the playhead. Adjust position and duration. |
| Filters | 48 | Mix 8 classic and 40 new looks with the original shot. |
| Transitions | 514 | Pick from 21 groups, including 12 new atmospheric dissolves. |
| Clip animations | 68 | Choose from 28 entrances, 28 exits and 12 loops. |
| Audio EQ | 18 | Select a starting point for speech or ambience. |

## Preview in the Mac viewer

Click a filter or sticker to see it in the main viewer. Click a transition to loop the cut between adjacent shots. Adjust strength or duration, then choose Apply or Add to commit. Press Esc, click the viewer or move the playhead to cancel.

- Open **片段 → 创作素材** for picture effects, filters, editable lettering and stickers. You can also double-click a preset to apply it. Previews don't add clips or undo steps.
- If no video or image is selected, filters preview the shot under the playhead. Select the intended clip before applying.
- Select a cut or two adjacent clips to preview their transition. A **示例预览** badge identifies sample footage. With Reduce Motion on, moving presets show a still.
- On Windows, select a clip and click a preset in the left panel. Rendering and typefaces can differ between platforms.

![Transition in the Mac viewer](docs/mac-viewer.png)

 The project doesn't ship Jianying's premium assets, cloud templates or online AI services.

![Mac lettering, picture effects and sticker panels](docs/mac-presets.png)

## Try the Windows preview

![Windows preview, title styles and timeline](docs/windows-preview.png)

Choose **试剪示例** or open the [five-second sample](Examples/Mountains.roomstudio). Select the title on V2 and try a different lettering style. Select the right-hand clip on V1 to change its transition. Press Space to play. The sample requires no external media. [View the exported MP4](https://raw.githubusercontent.com/astroneerc/Editroom-promax/v1.3.12.9/Examples/Mountains.mp4)

- **Editing** · Import video, still images, audio or SRT. Drag clip edges to trim. Use Ctrl+B to split and Ctrl+Z to undo.
- **Captions** · Select one cue, apply a style and choose **样式应用到同轨文字** to update the track. **导出本轨 SRT** saves text and timing.
- **Saving** · Ctrl+S downloads a project copy. Ctrl+E exports MP4 or WebM. The preview has no autosave. Check that the download has finished before closing.
- **Moving projects** · Keep the source media and relink it after opening a `.roomstudio` file. Work on a copy. Automatic transcription, advanced retiming, masks, HDR, plugins, AI and MCP remain Mac features.

Tests in Chromium on macOS covered import, editing, captions, relinking and video export with audio. The preview uses WebGL 2 for rendering and WebCodecs for encoding. Codec availability depends on your device. Try exporting a short sequence first.

> **Special thanks to Editroom creator [Robbie Tilton](https://github.com/robbietilton) and [everyone who contributed to the original project](https://github.com/robbietilton/Editroom/graphs/contributors).** By open-sourcing Editroom, you made its timeline, playback engine and export tools available for others to build on.

## About this edition

Suppose you want to cut a two-second pause from an interview on the Mac. The subtitles and dialogue need to move with the picture, while the music must stay on the beat. Lock the music track, enable automatic gap closing and all-track linking, then delete the pause on V1. The following subtitles and dialogue move two seconds earlier. The music stays in place.

[@astroneerc](https://github.com/astroneerc) maintains Editroom promax independently. The project uses Jianying as a functional reference and has no affiliation with its developers. The transition renderers run in the editor without bundling Jianying effect assets.

**Development will continue.** To suggest a feature, [open an issue](https://github.com/astroneerc/Editroom-promax/issues) describing how you perform the edit in Jianying and what you want to happen on the timeline.

## Editing on macOS

| Task | How it works |
| --- | --- |
| Keep a rough cut in sync | **自动收拢** closes gaps after a deletion on V1. **全轨联动** applies the cut to other unlocked tracks, including muted tracks. Lock any track that needs to stay in place. |
| Restore original audio | Right-click a video and choose **恢复原始音频**. The editor fills missing intervals using the source in point, out point and playback speed. It preserves aligned sound. The original file must be available and contain audio. |
| Join adjacent shots | Select the cut between two clips on the same track and open **片段 → 转场库**. Choose from 514 presets in 21 categories and set the duration. |
| Animate one clip | Use **片段 → 片段动画** to animate the start and end of a clip while keeping cut points fixed. |
| Edit bilingual subtitles | **片段 → 导入 SRT 字幕** preserves timecodes and places overlapping cues on separate tracks. Select text clips to export just those cues as SRT. |
| Manage alternate cuts | Pin projects in the library, group clips, mute or disable individual clips, replace media, and rotate or flip a shot. |

## Build and run on macOS

Use an **Apple silicon Mac with macOS 14 or later** and a full installation of Xcode. Complete Xcode's first-run setup. The project was tested with Xcode 26.6 in Swift 5 language mode.

The Xcode project retains the name `EditroomStudio`, and the build produces `Editroom Studio.app`.

**In Xcode**, [download the source](https://github.com/astroneerc/Editroom-promax/archive/refs/heads/main.zip), unzip it and open `EditroomStudio.xcodeproj`. Select **EditroomStudio** and **My Mac**, then press ⌘R.

**In Terminal**, run these commands for a Release build.

```bash
git clone https://github.com/astroneerc/Editroom-promax.git
cd Editroom-promax
./build.sh
open "build/Build/Products/Release/Editroom Studio.app"
```

The app uses local ad hoc signing without a development team. Automatic updates are disabled. For formats AVFoundation cannot read, install [FFmpeg](https://ffmpeg.org/) separately. With Homebrew, run `brew install ffmpeg`. No FFmpeg binary is included.

## Make your first cut on macOS

1. Choose **新建工程** in the project library. Pick a save location, frame rate and aspect ratio. Choose 16:9 for landscape, 9:16 for portrait or 1:1 for square.
2. Press **⌘I** to import media and drag a video to V1. Move the playhead to each end of a pause and press **⌘B** to split the clip at each point.
3. Lock tracks that must stay put. Enable **自动收拢** and **全轨联动**, select the middle clip and press **Delete**. Play the cut back. Press **⌘Z** to undo.
4. Press **⌘S** to save and **⌘E** to export MP4 video (H.264 or HEVC) or WAV audio.

> **Keep the source media.** A `.roomstudio` file stores edit decisions and media paths. Copy the media with the project when moving it. This edition can open `.room` and `.cutplay` files. Save edits as `.roomstudio` because upstream Editroom may not recognize the new transitions and extensions.

## Optional AI assistance on macOS

In **Settings → Magic**, connect a supported client such as Codex for ChatGPT or Claude Code for Claude. Try a read-only request in the connected client.

> Read my current project. List the media name, start time, end time and duration of each shot on V1 in chronological order. Flag gaps longer than half a second. Leave the timeline unchanged.

The local MCP service is on by default and normally listens at `127.0.0.1:47938`. Apps on this Mac can use it to read and edit the current project. To switch it off, disable **Settings → Magic → Let AI apps edit in Editroom**. Before using an external AI service, review what you can share with it.

## Contributing

See the [Windows development guide](windows/README.md) for builds and preset synchronization. On macOS, run `./package-mac.sh` to test and package the app in `dist/`.

Start with [StudioRipple.swift](Editroom/Model/StudioRipple.swift) to explore synchronized edits. [Model](Editroom/Model) contains project data and timeline behavior, [Engine](Editroom/Engine) handles playback and rendering, [UI](Editroom/UI) contains the editing panels, and [App](Editroom/App) holds shortcuts and tests. [MCP](Editroom/MCP) and [Magic](Editroom/Magic) cover agent integrations.

When reporting an issue, provide your system version, steps to reproduce, expected behavior and actual result. Project files can contain media paths and prompt history. Use synthetic media and review screenshots and logs before posting.

Run `./check.sh` from the repository root to build the Debug configuration and test ripple edits, undo and redo, project serialization, subtitles and audio restoration with a [synthetic timeline](Tests/timeline.json). Tests cover timing and serialization for all 514 transitions, style restoration after removing a lettering preset, stacked effects and intensity interpolation. Review rendered effects in the editor.

## License and sources

The project retains Wonder Assembly LLC's copyright notice from [upstream Editroom](https://github.com/robbietilton/Editroom/commit/0e31a5173613426cace47c9794918709bb091ab3). The [MIT license](LICENSE) permits use, modification, commercial use and redistribution. Keep the copyright and permission notices in copies or substantial portions of the software.

Some transition names and default durations are adapted from GuanYixuan's [pyJianYingDraft](https://github.com/GuanYixuan/pyJianYingDraft/blob/main/pyJianYingDraft/metadata/transition_meta.py) under [Apache 2.0](Editroom/Resources/pyJianYingDraft-LICENSE.txt). This edition implements its own groupings, identifiers and renderers. See [third-party notices](Editroom/Resources/NOTICE.txt).

The Windows edition uses WebView2, Go, Mediabunny and Phosphor Icons. See [Windows third-party notices](windows/Licenses/NOTICE.txt) for licenses and source links.
