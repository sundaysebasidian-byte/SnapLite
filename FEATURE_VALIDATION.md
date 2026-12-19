# 新功能逐项验证

验证日期为 2026-12-19。构建环境是 macOS arm64，Swift Package Manager 使用 macOS 13 SDK，并生成 arm64 + x86_64 universal 应用。

| 功能 | 实现 | 当前验证结果 | 未完成项 |
|---|---|---|---|
| 截图标注 | `MarkupWindow`，红色自由笔、撤销、复制和 PNG 保存 | Swift release build、应用包签名和启动/退出通过 | 锁屏阻止了鼠标拖动与最终图片目视检查 |
| OCR | `Vision.VNRecognizeTextRequest`，中文简体和英文，结果复制到剪贴板 | 生成 `SnapLite OCR 123` 测试图，Vision API smoke 识别成功，预览窗口按钮接入 | 未在当前锁定图形会话中验证真实截图文字识别准确率 |
| 延时截图 | 状态栏按钮显示 3、2、1，短生命周期 `Timer` 后进入区域选择 | Timer 入口、生命周期和 release build 通过 | 未在锁屏会话中验证倒计时视觉反馈 |
| 滚动截图 | 固定选区分段采集，用户滚动后点击继续，完成后按 80 px 重叠纵向拼接 | `ScrollCaptureSession`、`ScrollImageAssembler`，100×100 两段合成 100×175 API smoke 通过 | 未在真实网页上验证滚动距离与重叠质量，当前不会自动驱动页面滚动 |
| 视频录制 | `AVCaptureScreenInput` + `AVCaptureMovieFileOutput`，保存到 `~/Movies/SnapLite` | AVFoundation API smoke 初始化成功，录制菜单接入 | 屏幕录制权限和锁屏状态阻止了真实 `.mov` 录制验收 |

## 已执行的通用验证

```text
swift build -c release --arch arm64       passed
swift build -c release --arch x86_64      passed
./Scripts/build_app.sh                    passed
./Scripts/smoke_test.sh                   passed
plutil -lint Info.plist                   passed
codesign --verify --deep --strict         passed
universal lipo check                      passed
launch and clean exit                     passed
idle sampling                             passed
Scripts/api_smoke.sh                      passed
```

当前进程可以在锁定会话中启动并干净退出。图形交互、屏幕录制权限和 OCR 的真实内容结果仍需要解锁 macOS 会话后进行一次手动验收。不会把编译通过写成真实媒体路径已经通过。
