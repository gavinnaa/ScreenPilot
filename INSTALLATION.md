# iPhone 安装结果

日期：2026-10-31（Asia/Shanghai）。

- 设备：iPhone 16 Pro，iOS 27.2。
- 工具链：Xcode 27.2（27B52），iPhoneOS 27.2 SDK。
- App：ScreenPilot 1.0，Build 1。
- Bundle Identifier：`app.screenpilot.personal.b7c504aeb52`。
- 使用用户授权的 Personal Team 自动签名；主 App 与 Live Activity 扩展均包含匹配本设备的开发配置。
- 带签名构建：`BUILD SUCCEEDED`。
- 签名完整性验证：`valid on disk`，`satisfies its Designated Requirement`。
- 设备安装：成功；设备应用列表已确认 ScreenPilot 1.0（Build 1）。
- 首次启动被 iOS 开发者信任检查阻止；用户在手机完成信任后再次启动成功，返回进程 ID 693。
- 个人开发配置有效期至 **2026-11-07 21:29 左右（Asia/Shanghai）**，到期后需用 Xcode 重新签名安装。

## 现在怎么用

1. 在手机打开 ScreenPilot → 设置，选择提供商，填写并保存自己的 API Key。
2. 点击「测试视觉连接」，会向所选服务发送 App 生成的测试题图片，产生 API 用量。
3. 首页开始屏幕共享，完成系统全屏授权，切到学习 App。
4. 长按灵动岛 → 分析；同一面板可暂停或停止共享。

本次确认了真实设备的安装和进程启动，尚未配置服务商 Key，也未验证真实模型调用、跨 App 后台取帧及灵动岛结果更新的完整链路。安装成功不等于该链路已验收。

源码包不包含私钥、API Key、证书导出文件或手机的完整开发配置。
