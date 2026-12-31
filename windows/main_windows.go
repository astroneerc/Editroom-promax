//go:build windows

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"syscall"
	"unsafe"

	webview "github.com/jchv/go-webview2"
	"github.com/jchv/go-webview2/webviewloader"
)

func alert(message string) {
	user := syscall.NewLazyDLL("user32.dll")
	title, _ := syscall.UTF16PtrFromString("Editroom Studio")
	text, _ := syscall.UTF16PtrFromString(message)
	user.NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(text)), uintptr(unsafe.Pointer(title)), 0x30)
}

func main() {
	runtime.LockOSThread()
	root, err := os.UserCacheDir()
	if err != nil {
		alert("无法获取本地工作目录，请使用离线 HTML 版。")
		return
	}
	profile := filepath.Join(root, "EditroomStudio", "Windows", "ViewData")
	if err := os.MkdirAll(profile, 0700); err != nil {
		alert(fmt.Sprintf("无法建立本地工作目录。请打开压缩包内的离线 HTML 版。\n%v", err))
		return
	}
	version, err := webviewloader.GetInstalledVersion()
	if version == "" || err != nil {
		alert("没有检测到 Microsoft Edge WebView2 运行时。请用 Edge 或 Chrome 打开压缩包里的 Editroom Studio.html，或安装 WebView2 后再启动。")
		return
	}
	address, server, err := localPage()
	if err != nil {
		alert("无法在本机初始化编辑器。请打开压缩包内的离线 HTML 版。")
		return
	}
	defer server.Close()
	user := syscall.NewLazyDLL("user32.dll")
	width, _, _ := user.NewProc("GetSystemMetrics").Call(0)
	height, _, _ := user.NewProc("GetSystemMetrics").Call(1)
	w := webview.NewWithOptions(webview.WebViewOptions{
		AutoFocus: true, DataPath: profile,
		WindowOptions: webview.WindowOptions{Title: "Editroom Studio  •  Windows 0.1", Width: uint(min(1500, max(880, int(width)-100))), Height: uint(min(960, max(600, int(height)-108))), Center: true, IconId: 1},
	})
	if w == nil {
		alert("未能启动 WebView2，请改用压缩包内的离线 HTML 版。")
		return
	}
	defer w.Destroy()
	w.SetSize(870, 590, webview.HintMin)
	w.Navigate(address)
	w.Run()
}
