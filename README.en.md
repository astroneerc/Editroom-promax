<img src="Editroom/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="88" alt="Editroom promax">

# Editroom promax

**An open-source multitrack video editor for Apple silicon Macs, with a Windows preview in development.** Built on [Editroom 1.3.12](https://github.com/robbietilton/Editroom/tree/v1.3.12), this edition reimplements familiar editing workflows from Jianying (剪映).

[简体中文](README.md) · [Download source ZIP](https://github.com/astroneerc/Editroom-promax/archive/refs/heads/main.zip) · [Build and run](#build-and-run) · [Report an issue](https://github.com/astroneerc/Editroom-promax/issues)

> **Special thanks to Editroom creator [Robbie Tilton](https://github.com/robbietilton) and [everyone who contributed to the original project](https://github.com/robbietilton/Editroom/graphs/contributors).** By open-sourcing Editroom, you made its timeline, playback engine and export tools available for others to build on.

## Release status

**The download currently contains the Mac 1.3.12.7 source.** The two upcoming builds described below have not been uploaded yet. Downloadable builds will appear under [Releases](https://github.com/astroneerc/Editroom-promax/releases).

| Upcoming version | What's changing |
| --- | --- |
| Mac 1.3.12.9 · build 109 | Click a filter or sticker to see it in the main viewer. Click a transition to loop the cut between adjacent shots. Adjust strength or duration, then choose Apply or Add to commit. Press Esc, click the viewer or move the playhead to cancel. |
| Windows 0.1.0 preview | x64 and ARM64 launchers and an offline HTML editor. Import and trim media, style a subtitle track, save a project, relink files and export MP4 or WebM. |
| Shared presets | 98 picture effects, 80 lettering styles, 54 stickers, 48 filters, 68 clip animations and 18 audio EQ presets. Twelve new atmospheric dissolves bring the transition library from 502 to 514 across 21 groups. |

The Windows launchers need WebView2. Video export with sound has been tested in Chromium on macOS. The executables still await native Windows testing. Save manually, retain your media and use copies when moving between platforms. Fonts and rendering can differ. Transcription, advanced retiming, masks, HDR, plugins and AI integration remain Mac features.

## About this edition

Suppose you want to cut a two-second pause from an interview. The subtitles and dialogue need to move with the picture, while the music must stay on the beat. Lock the music track, enable automatic gap closing and all-track linking, then delete the pause on V1. The following subtitles and dialogue move two seconds earlier. The music stays in place.

[@astroneerc](https://github.com/astroneerc) maintains Editroom promax independently. The project uses Jianying as a functional reference and has no affiliation with its developers. The transition renderers run in the editor without bundling Jianying effect assets.

**Development will continue.** To suggest a feature, [open an issue](https://github.com/astroneerc/Editroom-promax/issues) describing how you perform the edit in Jianying and what you want to happen on the timeline.

This repository includes the Swift source, Xcode project, build scripts and test fixture for **1.3.12.7 (build 107)**. There is no DMG installer yet. Manual editing and export work without an AI account. The interface includes Chinese and English labels.

## Editing tools in the current Mac version

| Task | How it works |
| --- | --- |
| Keep a rough cut in sync | **自动收拢** closes gaps after a deletion on V1. **全轨联动** applies the cut to other unlocked tracks, including muted tracks. Lock any track that needs to stay in place. |
| Restore original audio | Right-click a video and choose **恢复原始音频**. The editor fills missing intervals using the source in point, out point and playback speed. It preserves aligned sound. The original file must be available and contain audio. |
| Join adjacent shots | Select the cut between two clips on the same track and open **片段 → 转场库**. Choose from 502 presets in 20 categories and set the duration. |
| Animate one clip | Use **片段 → 片段动画** to animate the start and end of a clip while keeping cut points fixed. |
| Edit bilingual subtitles | **片段 → 导入 SRT 字幕** preserves timecodes and places overlapping cues on separate tracks. Select text clips to export just those cues as SRT. |
| Manage alternate cuts | Pin projects in the library, group clips, mute or disable individual clips, replace media, and rotate or flip a shot. |

## Build and run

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

## Make your first cut

1. Choose **新建工程** in the project library. Pick a save location, frame rate and aspect ratio. Choose 16:9 for landscape, 9:16 for portrait or 1:1 for square.
2. Press **⌘I** to import media and drag a video to V1. Move the playhead to each end of a pause and press **⌘B** to split the clip at each point.
3. Lock tracks that must stay put. Enable **自动收拢** and **全轨联动**, select the middle clip and press **Delete**. Play the cut back. Press **⌘Z** to undo.
4. Press **⌘S** to save and **⌘E** to export MP4 video (H.264 or HEVC) or WAV audio.

> **Keep the source media.** A `.roomstudio` file stores edit decisions and media paths. Copy the media with the project when moving it. This edition can open `.room` and `.cutplay` files. Save edits as `.roomstudio` because upstream Editroom may not recognize the new transitions and extensions.

## Optional AI assistance

In **Settings → Magic**, connect a supported client such as Codex for ChatGPT or Claude Code for Claude. Try a read-only request in the connected client.

> Read my current project. List the media name, start time, end time and duration of each shot on V1 in chronological order. Flag gaps longer than half a second. Leave the timeline unchanged.

The local MCP service is on by default and normally listens at `127.0.0.1:47938`. Apps on this Mac can use it to read and edit the current project. To switch it off, disable **Settings → Magic → Let AI apps edit in Editroom**. Before using an external AI service, review what you can share with it.

## Contributing

Start with [StudioRipple.swift](Editroom/Model/StudioRipple.swift) to explore synchronized edits. [Model](Editroom/Model) contains project data and timeline behavior, [Engine](Editroom/Engine) handles playback and rendering, [UI](Editroom/UI) contains the editing panels, and [App](Editroom/App) holds shortcuts and tests. [MCP](Editroom/MCP) and [Magic](Editroom/Magic) cover agent integrations.

When reporting an issue, provide your system version, steps to reproduce, expected behavior and actual result. Project files can contain media paths and prompt history. Use synthetic media and review screenshots and logs before posting.

Run `./check.sh` from the repository root to build the Debug configuration and test ripple edits, undo and redo, project serialization, subtitles and audio restoration with a [synthetic timeline](Tests/timeline.json). Tests cover timing and serialization for all 502 transition presets. Review rendered effects in the editor.

## License and sources

The project retains Wonder Assembly LLC's copyright notice from [upstream Editroom](https://github.com/robbietilton/Editroom/commit/0e31a5173613426cace47c9794918709bb091ab3). The [MIT license](LICENSE) permits use, modification, commercial use and redistribution. Keep the copyright and permission notices in copies or substantial portions of the software.

Some transition names and default durations are adapted from GuanYixuan's [pyJianYingDraft](https://github.com/GuanYixuan/pyJianYingDraft/blob/main/pyJianYingDraft/metadata/transition_meta.py) under [Apache 2.0](Editroom/Resources/pyJianYingDraft-LICENSE.txt). This edition implements its own groupings, identifiers and renderers. See [third-party notices](Editroom/Resources/NOTICE.txt).
