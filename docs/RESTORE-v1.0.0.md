# 恢复 ScreenPilot v1.0.0

这是 2026-10-31 冻结的 iPhone 16 Pro 可用版本。用户确认该版在自己的手机上高度可用。冻结后不把通知兼容等后续功能混入该版本；后续修改使用新的版本号。

## 下载

在 GitHub 仓库的 Releases 中选择 **v1.0.0**，下载：

- `ScreenPilot-v1.0.0-source.zip`：完整 Xcode 工程、Swift 源码、测试与文档，可长期保存并重新签名。
- `ScreenPilot-v1.0.0-iPhone16Pro-development.ipa`：本次已安装到用户 iPhone 的同一份开发签名 App 与 Widget，用于保留二进制快照。
- `SHA256SUMS.txt`：下载文件的 SHA-256 校验值。

仓库默认是私有的，下载时需要登录获授权的 GitHub 账户。源码及运行逻辑由 Git 标签 `v1.0.0` 固定；以后 main 分支更新不会改变这个标签对应的版本。

## 重新安装原版本

1. 在 Mac 解压源码 ZIP，打开 `ScreenPilot.xcodeproj`，使用兼容 iOS 27 的 Xcode。
2. 登录自己的 Apple 开发者账户，检查签名 Team。保留当前 Bundle Identifier 可以继续安装为同一个 App。
3. 连接并解锁 iPhone，确保开发者模式已开启。Xcode 选择 ScreenPilot 和该手机，按 Command-R。
4. 如首次运行需要开发者信任，在手机系统设置中完成确认。

也可以在解压后的项目目录运行：

```sh
xcrun devicectl list devices
./script/install_on_device.sh <列表中的iPhone-UDID>
# 使用另一开发者团队时，可在最后追加 Apple Team ID。
```

该脚本只构建当前检出的版本、重新签名、安装并打开。它不会删除 App 数据，不会导入或打印 API Key，也不会绕过手机的开发者模式和信任确认。

## 已签名 IPA 的限制

这里保留的 IPA 是个人开发签名，仅对描述文件中登记的手机有效。主 App 的当前签名配置将在 **2026-11-07 21:29 左右（Asia/Shanghai）** 到期。它不是可永久直接安装、适用于任意手机的 App Store 包，也不能通过 Safari 点一下就保证安装。

配置仍有效时可以用 Apple Configurator 等受支持的安装方式尝试恢复；到期后，使用上面的源码重新签名安装，便可保留相同版本代码。不要为了延长有效期修改或共享签名私钥；本仓库和源码 ZIP 不包含私钥。

API Key 位于手机 Keychain 中，不随源码或 IPA 备份。历史记录和用户设置也没有导出到 GitHub；本次备份保存的是代码版本及原始 App 二进制。
