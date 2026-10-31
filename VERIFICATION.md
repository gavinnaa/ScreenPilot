# ScreenPilot 验证记录

验证日期：2026-10-31（Asia/Shanghai）。

最新进展：已用 Xcode 27.2 / iPhoneOS 27.2 SDK 完成开发签名，并在连接的 iPhone 16 Pro（iOS 27.2）上安装、成功启动 ScreenPilot 1.0（Build 1）。开发者信任已由用户在手机上确认。详见 INSTALLATION.md。下方核心测试记录来自首次交付；真实模型与跨 App 灵动岛链路仍未验收。

## 已执行并通过

| 检查 | 结果 |
| --- | --- |
| 工具链 | Xcode 27.1，Build 27A9275；iPhoneOS 27.1 SDK |
| iOS App 与 Widget 扩展编译 | `BUILD SUCCEEDED`，arm64 / iphoneos，未签名 |
| 原生 iOS 测试目标编译 | `TEST BUILD SUCCEEDED`，包含 App、Widget、ScreenPilotTests |
| 可移植核心测试执行 | **21 项 XCTest，0 failures**，在本机 Mac 执行 |
| 项目、Info.plist 与隐私清单 | `plutil -lint` 通过 |
| 系统 API | 对照本机 ScreenCaptureKit headers / swiftinterface 与 Apple 官方示例，实际 iOS 编译通过 |
| 禁止能力扫描 | 生产源码无 Vision OCR、ReplayKit、SCRecordingOutput、SCClipBufferingOutput，以及相机 / 麦克风 / 相册用途声明 |

可复现命令：

```sh
python3 script/generate_project.py
./script/build.sh device
./script/build.sh test-build
./script/build.sh core
```

受当前执行沙箱的构建缓存权限限制，实际核心测试使用：

```sh
env CLANG_MODULE_CACHE_PATH="$PWD/work/ModuleCache" \
  SWIFTPM_MODULECACHE_OVERRIDE="$PWD/work/ModuleCache" \
  swift test --scratch-path work/swift-build --cache-path work/swift-cache --disable-sandbox
```

核心测试覆盖：结构化与单题 JSON、缺失上下文、无题目、多题、错误响应、图像稳定检测、设置范围、用量估算、两家真实 Provider 的请求与响应格式、认证 / 余额 / 429 错误、拒答 / 截断、手动模式零自动上传、单请求与最新帧合并、暂停与迟到响应、相同缩略图下手动新图不误用缓存。

原生测试源码额外验证 Live Activity Unicode 载荷预算、Intent 不打开 App 和控制命令路由。**这些原生测试只编译通过，尚未执行。**

## 尚未验证

- 没有提供或创建个人服务商 Key，未向 OpenAI / DeepSeek 发送真实请求。生产 Provider 是实际 HTTPS 实现；网络测试仅在测试目标注入 fixture，不能作为真实模型连通性的证明。
- 首次交付时未连接设备；后续已完成 iPhone 16 Pro 的开发签名、安装与进程启动验证，版本为 iOS 27.2。
- 本机 `simctl` 列表没有可用设备 / runtime；最终 Xcode 日志还报告 CoreSimulator 服务版本落后于当前 Xcode build。因此不能启动模拟器运行 UI 或原生测试。
- 未验证「另一 App 的屏幕 → 后台取帧 → 真实模型 → 灵动岛」端到端链路、按钮在后台的实际系统路由、ActivityKit 节流及呈现、设备旋转、锁屏、长时后台、内存与耗电。
- 首次核心验证使用 SDK 27.1；后续安装已使用 SDK 27.2。完整运行链路仍需真实模型 Key 与学习画面验收。

## 实际交互范围

默认手动取帧：开始系统共享后，长按灵动岛，在展开面板点分析。无需截图或切回 ScreenPilot。自动模式可在设置中启用。系统屏幕共享指示保留，不能强制灵动岛永久展开。模型可能答错，不能把主观 confidence 当正确率。

详细签名、安装、隐私配置和真机验收步骤见 README.md。完整构建与核心测试日志随交付放在 `verification/` 中；中间编译产物位于工作目录 `work/`，不包含在源码包里。
