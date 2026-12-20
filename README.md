# SnapLite

SnapLite 是一款轻量化的原生 macOS 截图工具，使用 AppKit、ScreenCaptureKit 和状态栏菜单实现。macOS 15.2 及以上优先使用 ScreenCaptureKit，旧系统保留 Core Graphics 回退路径。它把系统截图的快捷键习惯、区域选择反馈和常用的复制/保存流程收在一个小型应用里。

## 已实现

- `⇧⌘2` 区域截图，拖动时显示尺寸和蓝色选区边框
- `⇧⌘3` 全屏截图
- 状态栏菜单支持当前窗口截图
- 预览窗口提供红色自由笔标注、撤销和标注图保存
- Vision OCR 识别中英文并自动复制结果
- 3 秒延时区域截图
- 滚动截图手动分段采集和纵向拼接
- macOS 15+ 使用 ScreenCaptureKit 录屏，旧系统使用 AVCaptureScreenInput，保存到 `~/Movies/SnapLite`
- 自动复制到系统剪贴板
- 自动保存最近截图到 `~/Pictures/SnapLite/last.png`
- 预览窗口支持再次复制和保存带时间戳的 PNG
- 预览窗口支持置顶，便于边看边整理内容
- 状态栏菜单、最近截图、首次启动提示
- `Esc` 取消区域选择
- 多屏覆盖窗口和全空间显示
- 屏幕录制权限缺失时显示系统设置路径和失败提示
- 纯 AppKit 实现，无常驻轮询、无网络请求、无第三方运行时

## 本地构建

当前环境只有 Command Line Tools，因此使用 Swift Package Manager 构建。需要 macOS 13 或更高版本。

```bash
./Scripts/build_app.sh
open outputs/SnapLite.app
```

已发布的 universal 构建可从 [GitHub Releases](https://github.com/sundaysebasidian-byte/SnapLite/releases/tag/v0.2.1) 下载。

构建脚本会分别构建 arm64 与 x86_64，再合成为 universal 二进制，并生成一个 ad-hoc 签名的 `.app`。在“系统设置 → 隐私与安全性 → 屏幕录制”中为 SnapLite 开启权限后，区域截图才能读取屏幕内容。正式分发还需要开发者证书、签名和 notarization。

## 验证

```bash
swift build -c release
./Scripts/smoke_test.sh
./Scripts/api_smoke.sh
plutil -lint outputs/SnapLite.app/Contents/Info.plist
codesign --verify --deep --strict outputs/SnapLite.app
```

当前机器的 Command Line Tools 不提供 XCTest 模块，所以没有伪造 `swift test` 结果。`Scripts/smoke_test.sh` 做编译产物和可执行文件检查，应用包还会做 plist 与签名校验。真实截图、标注、OCR、延时和滚动路径已经在解锁图形会话中验证。ScreenCaptureKit 独立录制探针可以生成 MP4，应用内录屏仍需要在“系统设置 → 隐私与安全性 → 屏幕与系统音频录制”中为 SnapLite 打开开关。

## 设计取舍

SnapLite 将截图动作保持在一次拖动和一个预览窗口内，避免复杂编辑器阻塞主流程。应用只在延时截图时创建一个短生命周期定时器，不轮询屏幕、不上传图像，空闲时只保留状态栏与快捷键监听。截图完成后才创建图像、写入 PNG 和预览窗口，因此内存峰值与截图尺寸相关。

## 已知限制

- 当前 release 为 universal 构建，覆盖 Apple Silicon 与 Intel Mac
- 截图依赖 macOS Screen Recording 权限
- 当前未加入云同步、自动滚动网页控制、自动内容去重和音频录制
- 区域截图使用系统屏幕坐标，复杂显示器排列和缩放组合应在目标机器上再验收
- 90% CPU/内存下降无法脱离基线、机器和截图尺寸直接保证。本版本通过移除常驻轮询和网络层降低空闲开销，但正式指标需要在目标机用 Instruments 或统一采样脚本测量

## 调试轮次

十轮定向检查记录在 [`DEBUG_ROUNDS.md`](DEBUG_ROUNDS.md)。

## 优化轮次

十轮流畅度与动效/性能检查记录在 [`OPTIMIZATION_ROUNDS.md`](OPTIMIZATION_ROUNDS.md)。

新功能逐项验证记录在 [`FEATURE_VALIDATION.md`](FEATURE_VALIDATION.md)。
