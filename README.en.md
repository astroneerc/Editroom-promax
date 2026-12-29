# Editroom Studio

[简体中文](README.md) · Apple silicon · macOS 14+ · Swift

Editroom Studio is an independently maintained community edition of [Editroom 1.3.12](https://github.com/robbietilton/Editroom/tree/v1.3.12). This repository contains the source for **1.3.12.7, build 107**. The interface includes both English and Chinese labels.

## Editing in Studio

- **Synchronized edits.** Enable **自动收拢** and **全轨联动** to close a cut on V1 across unlocked tracks. Lock a track to keep it in place.
- **Original audio.** Right-click a video and choose **恢复原始音频** to fill gaps in its original sound, preserving aligned audio and accounting for source offsets and speed.
- **Transitions and animation.** Choose from 502 transition presets at cuts between adjacent shots. Use **片段动画** to animate one clip without moving the cut.
- **Subtitles.** Import and export SRT subtitles. Overlapping cues occupy separate tracks.
- **Project management.** Pin projects, group clips, replace media, mute or disable individual clips, and rotate or flip a shot.

## Build and run

Use a Mac with Apple silicon, macOS 14 or later and a full installation of Xcode. This project was tested with Xcode 26.6 in Swift 5 language mode. Complete Xcode's first-run setup before building.

```bash
git clone https://github.com/astroneerc/EditroomStudio.git
cd EditroomStudio
./build.sh
open "build/Build/Products/Release/Editroom Studio.app"
```

Alternatively, open `EditroomStudio.xcodeproj`, select **EditroomStudio** and **My Mac**, and press ⌘R. The build uses local ad hoc signing and has no Swift package dependencies. It does not include automatic updates or a notarized installer.

For formats AVFoundation cannot open, Studio can use a separately installed [FFmpeg](https://ffmpeg.org/) executable. Install it with `brew install ffmpeg` if needed. The repository does not distribute FFmpeg binaries.

Keep your original `.room` and `.cutplay` projects. Save Studio edits as `.roomstudio` because upstream Editroom may not recognize Studio transitions and extensions.

The local MCP service is on by default and normally listens at `127.0.0.1:47938`. Apps on the Mac can use it to read and change the current project. Disable **Settings → Magic → Let AI apps edit in Editroom** if you do not use this integration. External AI services require their own clients and accounts. Review what you share before using them.

## Development

Run `./check.sh` for a Debug build and regression checks using a [synthetic timeline](Tests/timeline.json). The suite covers ripple edits, undo and redo, serialization, overlapping SRT cues, original-audio restoration and transition timing. It checks the timeline logic of all 502 presets without comparing rendered frames.

Start in [Model](Editroom/Model) for project and timeline behavior, [Engine](Editroom/Engine) for playback and rendering, [UI](Editroom/UI) for interaction, and [App](Editroom/App) for shortcuts and tests. [MCP](Editroom/MCP) and [Magic](Editroom/Magic) contain agent integrations.

For bug reports, include macOS and Xcode versions, steps to reproduce and the expected result. Project files can contain media paths and prompt history. Reproduce issues with synthetic media and review screenshots and logs before sharing.

## Credits and licenses

The project uses the [MIT license](LICENSE), retaining the original copyright notice for Wonder Assembly LLC. The upstream baseline is [0e31a51](https://github.com/robbietilton/Editroom/commit/0e31a5173613426cace47c9794918709bb091ab3).

Some transition names and default durations are adapted from GuanYixuan's [pyJianYingDraft](https://github.com/GuanYixuan/pyJianYingDraft/blob/main/pyJianYingDraft/metadata/transition_meta.py) under [Apache 2.0](Editroom/Resources/pyJianYingDraft-LICENSE.txt). Studio supplies its own groupings, identifiers and renderers. See [third-party notices](Editroom/Resources/NOTICE.txt).
