# ScreenPilot

原生 iPhone 自学屏幕助手，Swift 6 / SwiftUI / ScreenCaptureKit / ActivityKit / WidgetKit / App Intents。**默认由用户在灵动岛手动取帧**，不需要截图，也不需要回到 ScreenPilot。自动识别新画面是可选模式。

## 已冻结版本 v1.0.0

用户已确认当前版本在其 iPhone 16 Pro 上高度可用。此版保存为 **v1.0.0**，后续功能另行迭代，不修改该标签。前往 [v1.0.0 下载页](https://github.com/gavinnaa/ScreenPilot/releases/tag/v1.0.0) 获取完整源码 ZIP 与当前开发签名 IPA。恢复原版本的操作和签名有效期说明见 [恢复指南](docs/RESTORE-v1.0.0.md)。

开发侧已验证 iOS 27.2 签名、安装和启动，以及 21 项核心测试；用户报告的实际可用性与开发侧自动验证记录分别保留。仓库不包含 API Key 或签名私钥。

> 已使用 Xcode 27.2 在连接的 iPhone 16 Pro（iOS 27.2）上完成开发签名、安装并启动。真实 API 与系统采集代码已实现；「跨 App 取帧 → 真实模型 → 灵动岛」完整链路仍需在 App 内配置用户自己的 Key 后验收。最新安装结果见 INSTALLATION.md。

## 使用流程

1. 在设置中选择 OpenAI 或 DeepSeek，填写并保存自己的 API Key。Key 不会回显。
2. 可点击「测试视觉连接」：只发送 App 生成的 `2 + 2` 测试图片，会产生服务商 API 用量。此操作不会截取用户屏幕。
3. 在首页开始共享，阅读隐私提示，然后在 **系统面板中授权全屏共享**。
4. 切换到浏览器、PDF 或其他允许使用 AI 的学习 App，将完整题目放在屏幕内。
5. **长按灵动岛展开 → 点「分析」**。App 使用授权视频流的当前帧，转换为内存中的 JPEG，直接发送到视觉模型。无需手动截图。
6. 同一个实时活动更新为答案；长按查看摘要和关键解析。多题画面最多返回 4 题，灵动岛展示第一题，App 中可看全部。
7. 灵动岛的「暂停」停止上传与图像处理，但系统共享会话仍存在；「停止」同时结束上传、屏幕共享和实时活动。也可用系统共享控制结束。

Compact 模式仅显示图标和短答案；**交互按钮位于 Expanded 模式与锁屏实时活动**，不是 compact 状态上的任意点击热点。不能强制永久展开或保证每次更新都弹出。系统可能要求解锁后才能操作。

手动模式只在点击分析后编码、上传一帧；后台为响应按钮而接收并暂存最新的一个视频缓冲区，并不录制视频。进入 ScreenPilot 自身界面时暂停处理，避免设置页的 Key 被发送；切回学习 App 后恢复待命。

## 工程与构建

直接打开 `ScreenPilot.xcodeproj`，选择共享 Scheme `ScreenPilot`。工程包含主 App、`ScreenPilotWidget` 扩展、`ScreenPilotTests` 原生测试以及本地 Swift Package `ScreenPilotCore`，没有第三方包，也不需要 XcodeGen。

如添加或删除 Swift 文件，可使用 Python 标准库重建工程：

```sh
python3 script/generate_project.py
```

生成器会覆盖工程文件，因此把共用构建配置放在 `Config/*.xcconfig` 中；在 Xcode 手动修改的 target 签名设置，在重新生成前请自行保留。

```sh
# 对真实 iPhone 架构编译主 App 与扩展，不签名、不安装
./script/build.sh device

# 编译原生 iOS 测试；此命令本身不执行测试
./script/build.sh test-build

# 在 Mac 上执行可移植核心测试，不访问真实网络、不使用个人 Key
./script/build.sh core

# 仅编译模拟器版本（需要相应 SDK；运行还需要安装 iOS runtime）
./script/build.sh simulator
```

受限制的执行环境可为核心测试追加 `--disable-sandbox`，并将 Clang / SwiftPM module cache 指向 `work/ModuleCache`。这只影响本地构建，不改变 App 的运行权限。

已安装模拟器时，使用 `xcodebuild test -project ScreenPilot.xcodeproj -scheme ScreenPilot -destination 'platform=iOS Simulator,id=<你的模拟器UDID>' -derivedDataPath work/SimulatorDerivedData CODE_SIGNING_ALLOWED=NO`，或在 Xcode 中按 Command-U。系统屏幕共享的关键验收仍须真机完成。

## iPhone 16 Pro 安装

1. 使用能支持设备系统的 Xcode。最新真机安装使用 **Xcode 27.2 / iPhoneOS 27.2 SDK**（首次无签名构建使用 27.1）。如果 Xcode 提示不支持 iOS 27.2 设备，请升级到支持该系统的 Xcode / Device Support。
2. 连接、解锁 iPhone，信任这台 Mac，在「设置 → 隐私与安全性 → 开发者模式」开启开发者模式并按系统要求重启确认。
3. Xcode → Settings → Accounts 登录自己的 Apple 开发者账户。
4. 在 `Config/Base.xcconfig` 修改 `SCREENPILOT_BUNDLE_PREFIX`，例如改成自己的唯一反向域名标识。当前已配置为 `app.screenpilot.personal.b7c504aeb52`，并使用你授权的 Personal Team 开发签名。
5. 三个 target 的 Signing & Capabilities 选择相同 Team，勾选 Automatically manage signing。App ID 为前缀本身，扩展为 `<前缀>.LiveActivity`，测试为 `<前缀>.Tests`。
6. 选择主 App Scheme `ScreenPilot`，运行目标选择你的 iPhone 16 Pro，按 Command-R。Xcode 会同时安装内嵌的 Widget 扩展。若设备要求信任开发者证书，在系统设置中完成。
7. 允许 ScreenPilot 的实时活动。在设置页保存 Key 并运行视觉连接测试，再按上面的完整流程验证跨 App 取帧。

本次已按你的授权使用 Personal Team 完成开发签名，并安装到连接的 iPhone。源码包不包含私钥、证书导出文件或设备配置描述文件，也未发布到 App Store。当前个人开发配置将于 2026-11-07 21:29（Asia/Shanghai）左右到期，之后需要用 Xcode 重新签名安装。

### Deployment Target、Capabilities 与 Info.plist

| 项目 | 当前配置 |
| --- | --- |
| Deployment Target | iOS **27.0**，使用已验证的 iOS 27 API；可运行在更新系统，27.2 行为待真机验证 |
| App / Extension 设备 | iPhone；主界面 portrait；采集按系统帧的 orientation 元数据处理 |
| Background Modes | `UIBackgroundModes = [screen-capture]` |
| Live Activities | 主 App 的 `NSSupportsLiveActivities = YES`，Widget extension 的 `com.apple.widgetkit-extension` |
| 额外 entitlement | 本实现不需要 App Groups、Keychain Sharing、推送或 ReplayKit Broadcast Extension |
| 相机、麦克风、相册 | 不声明用途字符串、不请求权限、不添加音频后台模式、不添加录制输出 |
| 网络 | 仅 HTTPS 官方 endpoint，ATS 保持默认严格配置 |

`screen-capture` 已写入 `Config/App-Info.plist`，即使某个 Xcode 版本的界面没显示对应复选框，也应保留此项。无需用 `audio` 后台模式维持这个无音频会话。

**不能隐藏系统屏幕共享状态**。没有使用私有 API、遮挡系统指示或伪装后台音频的实现。

## 模块职责

```text
SCContentSharingPicker → SCStream → FrameSampler（串行队列，最新缓冲区）
                                     ├─ 灵动岛 LiveActivityIntent 手动请求一帧（默认）
                                     └─ 可选：1–5 秒采样 → FrameChangeDetector
→ AnalysisCoordinator actor → VisionModelService → AnswerParser
→ MainActor SessionModel → LiveActivityManager → Widget / Dynamic Island
```

- `ScreenPilot/Capture`：系统 picker 授权全屏、SCStream 视频输出、帧状态及方向、Core Image 缩放、JPEG 与灰度缩略图。**没有 Vision OCR 或本地题目文本提取**。
- `Sources/ScreenPilotCore`：纯数据类型、亮度差比较、JSON 解码与语义校验、请求调度、协议和两个真实 Provider。可在 Mac 上单独测试。
- `AnalysisCoordinator`：一个进行中的逻辑请求、一个可被替换的待处理帧；晚到结果不会覆盖用户新点选的不同画面。缓存只包含图像摘要、指纹及答案，不存截图。手动取帧仅对完全相同的 JPEG 摘要复用结果，避免把「只变了一个数字」的题当成旧题。
- `Shared/ScreenPilotControlIntent.swift`：`LiveActivityIntent` 在主 App 进程执行，`openAppWhenRun = false`，按 session ID 路由。Widget 不接触像素或 API Key。若进程已终止或会话过期，按钮返回会话已结束，不能暗中重新授权。
- `LiveActivityManager`：每会话只创建一个活动，状态合并、短文本、UTF-8 限长，预留 4 KB 合计载荷空间，设置 staleDate 并响应活动结束。没有推送服务、强制展开或通知轰炸。
- `Storage`：Keychain 与用户主动保存的历史记录。无图片历史或自动云备份。

`ScreenCaptureController` 按 iOS 27 的官方 `picker.present()` 流程使用返回的 filter。没有调用 iOS 不可用的 `allowedPickerModes`、`minimumFrameInterval`、`queueDepth`、`pixelFormat` 或 `updateConfiguration`。采样限制放在接收端实现。

## 真实 AI 接口

| Provider | Endpoint | 发送内容与输出 |
| --- | --- | --- |
| OpenAI | `https://api.openai.com/v1/responses` | `input_image` + JPEG data URL，`text.format` 严格 JSON Schema，`store=false`；默认 `gpt-4.1-mini` |
| DeepSeek | `https://api.deepseek.com/chat/completions` | `image_url` + JPEG data URL，`response_format: json_object`；默认 `deepseek-flash`，关闭默认 thinking 以限制延迟与输出量 |

两者都直接接收图像。模型可在设置中更换，但不支持图像或相应输出格式时会报错，不会伪造成功。连接测试会真实发送一张合成题目图片，不是仅检查 Key 是否存在。

JSON 根对象为 `hasQuestion / questions / needMoreContext / message`，每题包含 `questionSummary / questionType / shortAnswer / explanation / confidence / needMoreContext / isNewQuestion`。最多 4 题；也兼容原需求中的单题 JSON。结构错误、截断、拒答、信息不足会明确显示，信息不足时覆盖掉猜测答案。新题状态还会与本次会话摘要对照。主观 confidence **不是校准正确率**，也不能保证推理正确。

`VisionModelService` 通过依赖注入与采集、UI 分离。未来后端代理实现该协议，将 `SessionModel.makeService` 替换为自己的 HTTPS 代理即可；移动端只持有代理会话凭证，服务商密钥留在服务器。**本项目没有部署一个虚构的后端代理。**

## 隐私、性能和错误策略

- Keychain 使用 `AfterFirstUnlockThisDeviceOnly`，支持设备已首次解锁后的后台请求，不启用 iCloud 同步。密钥不写 UserDefaults、不打印、不随 Widget 载荷传递。卸载 App 不保证系统删除 Keychain 项，需在卸载前用「清除全部本地数据」移除。
- 图像仅驻留在内存：最新 CVPixelBuffer、当前 JPEG 和一个待处理帧。URLSession 使用 ephemeral configuration，关闭持久缓存、Cookie 和重定向。服务商可能保留输入，`store=false` 不等同于零数据保留承诺。
- 只在显式保留时将题目、答案和解析写入 Application Support，最多 100 条，文件受设备数据保护并排除系统备份。清除操作同时停止共享、删除记录、重置设置及移除两个 Provider 的 Key。
- 手动模式没有周期性 JPEG 编码。可选自动模式每 1–5 秒检查，默认间隔 2 秒，要求相邻两次采样稳定；快速滚动时跳过。缩略图相似度是启发式，**可能漏掉小区域变化**，不能保证每道题都识别。
- 最长边 2048 像素、JPEG 质量可调，单帧最多 2 MiB。请求至少间隔 4 秒，每会话最多 120 次、50 MiB 原图、1 小时；自动上传同样受预算约束。图像数据 URL 的实际网络用量大于原 JPEG，界面提供含 Base64 开销的估算。
- 请求超时 35 秒、资源超时 45 秒；网络 / 超时 / 5xx / 429 最多额外重试一次，带延迟及服务限流处理。认证、余额、模型兼容错误会暂停后续上传；恢复后请重试或重新开始会话。
- 网络断开时暂停并丢弃内存画面，恢复后等新的有效帧；暂停、停止会取消待发与进行中的客户端请求。**已发出的请求可能仍在服务端执行并计费**。
- 系统终止采集、锁屏或受保护内容可能导致黑帧 / 无帧；温度达到 serious / critical 时暂停，内存警告时停止。系统仍可因资源与后台策略终止 App，不承诺永久后台运行。
- 无本地 OCR / 敏感信息识别，因此无法保证识别或遮挡密码和通知。用户须在打开敏感页面前暂停，建议开启勿扰。题目应完整并避开灵动岛展开面板遮挡的区域；无法取得被其他系统 UI 遮住的内容。
- 费用用服务返回的 Token 以及用户自填 USD / 百万 Token 价格估算。未返回的用量、失败请求和缓存优惠无法准确计入；以服务商账单为准。没有写死未经验证的价格。

## 验收清单（需要 iPhone）

1. 验证两家各自的视觉连接测试，检查无效 Key、无余额和非视觉模型提示。
2. 主动授权全屏共享并切到 Safari / PDF，确认系统共享状态存在；等待至少一帧。
3. 长按灵动岛点分析，确认未打开 ScreenPilot，真实 API 请求计数递增，答案更新同一实时活动。
4. 测试题目切换、只改一个数字、模糊图像、多道题、公式、图表、题干不完整及没有题目的页面。
5. 连续快速点击、断网重连、暂停 / 恢复、系统结束共享、关闭实时活动、设备旋转 / 锁屏与资源限制。
6. 确认暂停时请求数不再增加，停止后共享结束；检查相册中没有新增照片或视频。
7. 仅点击保留的题目在重启后出现在历史记录；清除后不存在这些记录和已保存的 Key。

已在 iPhone 16 Pro / iOS 27.2 上完成安装和进程启动验证；尚未配置用户自己的提供商 Key。因此真实模型调用、跨 App 后台取帧、灵动岛交互、系统节流和耗电仍须按此清单验收。可复现验证结果见 `VERIFICATION.md`，最新安装情况见 `INSTALLATION.md`。

## 官方依据

- [Apple：Capturing screen content on iOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)：iOS 27 picker、SCStream、全屏后台模式。
- [Apple：Adding interactivity to widgets and Live Activities](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)：LiveActivityIntent 在主 App 进程运行。
- [Apple：Displaying live data with Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)：展示模式、生命周期、4 KB 合计数据与后台更新。
- [OpenAI：Images and vision](https://developers.openai.com/api/docs/guides/images-vision)、[Structured outputs](https://developers.openai.com/api/docs/guides/structured-outputs)、[GPT-4.1 mini](https://developers.openai.com/api/docs/models/gpt-4.1-mini)。
- [DeepSeek：Vision](https://api-docs.deepseek.com/guides/vision/)、[JSON Output](https://api-docs.deepseek.com/guides/json_mode/)、[Thinking Mode](https://api-docs.deepseek.com/guides/thinking_mode/)。
