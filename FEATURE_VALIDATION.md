# 新功能逐项验证

验证日期为 2026-12-20。构建环境是已解锁的 macOS arm64 图形会话，Swift Package Manager 使用 macOS 13 SDK，并生成 arm64 + x86_64 universal 应用。

| 功能 | 实现 | 当前验证结果 | 未完成项 |
|---|---|---|---|
| 截图标注 | `MarkupWindow`，红色自由笔、撤销、复制和 PNG 保存 | 真实预览图中拖拽画线、撤销、保存均通过，`~/Pictures/SnapLite/SnapLite-markup-20261219-191858.png` 已生成 | 当前只提供自由笔，未加入箭头、矩形和文字工具 |
| OCR | `Vision.VNRecognizeTextRequest`，中文简体和英文，结果复制到剪贴板 | 真实预览按钮显示 `SnapLite OCR 123` 与中文文本，关闭结果框后状态变为 `OCR 文字已复制` | OCR 结果依赖图片清晰度，未做表格或版面结构化 |
| 延时截图 | 状态栏按钮显示 3、2、1，短生命周期 `Timer` 后进入区域选择 | 真实倒计时后出现全屏遮罩，拖拽选区成功生成新的 ScreenCaptureKit 预览图 | 倒计时秒数目前固定为 3 秒 |
| 滚动截图 | 固定选区分段采集，用户滚动后点击继续，完成后按 80 px 重叠纵向拼接 | 真实面板完成两段采集，点击“完成拼接”生成纵向预览图，结果尺寸为 580×753 | 当前是手动继续与固定重叠，不会自动驱动网页滚动或做内容去重 |
| 视频录制 | macOS 15+ 使用 `SCStream` + `SCRecordingOutput`，旧系统回退 `AVCaptureScreenInput`，保存到 `~/Movies/SnapLite` | 独立 ScreenCaptureKit 录制探针已生成一个 1.6 MB MP4。SnapLite bundle 在系统设置中仍为关闭状态，真实 App 录制会显示明确失败提示 | 需要在系统设置中用 Touch ID 或账户密码打开 SnapLite 后重新验收应用内 MP4 输出 |

## 真实权限与截图路径

- `CGPreflightScreenCaptureAccess()` 在独立探针中返回 `true`，ScreenCaptureKit 全屏和区域截图已在 SnapLite 进程中显示真实桌面内容。
- 新版录屏路径不会再因为旧的 `CGPreflightScreenCaptureAccess()` 前置判断而提前退出，会直接尝试 `SCStream`。系统拒绝时回调失败并提示用户，不会生成伪造文件。
- 本次验证中系统设置修改需要 Touch ID 或账户密码。自动化不能代填该凭据，因此录屏权限开关保持关闭，MOV 结果未声称通过。

## 已执行的通用验证

```text
swift build -c debug                    passed
./Scripts/build_app.sh                  passed
./Scripts/smoke_test.sh                 passed
./Scripts/api_smoke.sh                  passed
./Scripts/feature_source_check.sh       passed
plutil -lint Info.plist                 passed
codesign --verify --deep --strict       passed
universal lipo check                    passed
launch and clean exit                   passed
```

OCR、标注、延时、滚动截图和 ScreenCaptureKit 区域捕获均已在解锁的图形会话中逐项操作。录屏只剩系统隐私开关这一个外部前置条件。
