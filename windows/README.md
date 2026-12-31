# Editroom Studio for Windows · 0.1.0 预览版

[返回项目首页](../README.md) · [中文操作指南](Quickstart.zh-CN.txt) · [English](../README.en.md) · [第三方组件](Licenses/NOTICE.txt)

## 先试剪 5 秒

解压 Windows 版，Intel 和 AMD 电脑运行 `Editroom Studio.exe`，Windows on Arm 电脑运行 `Editroom Studio ARM64.exe`。两者都需要 [Microsoft Edge WebView2](https://developer.microsoft.com/microsoft-edge/webview2/)。也可以用较新的桌面版 Edge 或 Chrome 打开同包的 `Editroom Studio.html`。

1. 点「试剪示例」，播放《山海之间》。示例用纯色、花字和特效生成，不需要另找素材。
2. 选中 V2 的标题，在右侧改字。点击左侧「花字」更换样式，在「动画」里更换循环动画。
3. 选中 V1 右侧片段，进入「转场」搜索「初雪溶解」，点击预设，回放两个镜头的接缝。
4. 按 **Ctrl+S** 下载一份工程，再按 **Ctrl+E** 选择 720p 导出。确认下载完成后再关闭窗口。

![Windows 预览版的时间线、花字和参数区](../docs/windows-preview.png)

## 剪自己的素材

| 操作 | 方法 |
| --- | --- |
| 把视频放到轨道 | 新建工程，导入文件。单击缩略图添加到时间线，或拖放到指定轨道。 |
| 修剪镜头 | 拖动两端裁剪。按空格播放或暂停，方向键逐帧移动，Ctrl+B 分割，Ctrl+Z 撤销。 |
| 叠加特效 | 选中画面，点特效卡片。右侧可改变顺序、作用区间与起始强度。 |
| 统一字幕样式 | 导入 UTF-8 SRT，选中一条字幕，套用花字并点「样式应用到同轨文字」。各条时码和位置保留。 |
| 导出字幕 | 选中文字，点「导出本轨 SRT」。SRT 只记录文本和时码，视觉样式请保存到工程。 |
| 重开工程 | 打开 `.roomstudio`，再导入原始素材进行关联。同名文件需逐个指定。 |

**兼容性**　目标平台为 Windows 10/11，程序未做发布者签名，Windows 真机启动及设备编解码仍待验证。效果预览依赖 WebGL 2，视频导出依赖 WebCodecs。可选择 MP4（H.264 / AAC）或 WebM（VP9 或 VP8 / Opus）。混音和编码会使用内存，长片建议先分段试导。

**工程迁移**　Mac 和 Windows 可交换基础的剪辑数据。字体与渲染结果可能有差异。尚未移植 Mac 的自动转录字幕、复杂变速、蒙版、HDR、插件、AI 和 MCP 功能。请留好原工程，跨平台编辑时另存副本。预览版没有自动存档。

**运行方式**　Go 外壳将离线编辑器嵌入 EXE，启动时仅在本机回环地址提供这一页，关闭时停止。素材由用户在编辑器内选择。该服务不提供文件读写或上传接口。

## 从源码构建

依赖 Go 1.27.5 或更新版本、Python 3.10+、Node.js 和 npm。以下命令从仓库根目录开始，在 PowerShell 中执行。首次准备依赖需要联网。

```powershell
cd windows
npm ci --ignore-scripts
python -X utf8 pack.py
go test -v .
$env:CGO_ENABLED = "0"
$env:GOOS = "windows"
$env:GOARCH = "amd64"
go build -buildvcs=false -trimpath -ldflags "-s -w -H=windowsgui" -o "Editroom Studio.exe" .
$env:GOARCH = "arm64"
go build -buildvcs=false -trimpath -ldflags "-s -w -H=windowsgui" -o "Editroom Studio ARM64.exe" .
```

在 macOS 或 Linux 上进入 `windows`，运行 `npm ci --ignore-scripts` 和 `bash build-win.sh`。生成的 `studio.html` 可独立打开。在分发包中它叫 `Editroom Studio.html`。请保留 [Licenses](Licenses) 下的许可与来源说明。

## 维护预设

日常构建使用已提交的渲染数据。更新 Mac 预设后，在装有完整 Xcode 的 Mac 上执行以下命令重新提取和打包。

```bash
cd windows
npm ci --ignore-scripts
python3 extract.py
python3 pack.py --assets
python3 pack.py
go test -v .
```

`extract.py` 从 Swift 源码提取画面特效、转场、经典滤镜和光影配方。`pack.py --assets` 同步其他预设与应用图标。更改图标或版本信息后可使用 LLVM 重建两个资源对象。

```bash
llvm-rc /fo studio.res studio.rc
llvm-cvtres /machine:x64 /out:icon_windows_amd64.syso studio.res
llvm-cvtres /machine:arm64 /out:icon_windows_arm64.syso studio.res
```

[预设检查脚本](../Tests/windows-presets.js) 可在加载了离线编辑器的 Playwright 页面上运行，检查所有预设的静态缩略图。相同动画的入场与出场可能在某一帧看起来一样。还应实测视频、图片、独立音轨、SRT、保存后重连和两种格式的导出。
