<p align="center">
  <img src="docs/app-icon.png" alt="CarCanvas" width="128" height="128" />
</p>

<h1 align="center">CarCanvas</h1>

<p align="center">
  <a href="README.md">English</a> ·
  <strong>简体中文</strong> ·
  <a href="README.ja.md">日本語</a>
</p>

用自己的照片替换 CarPlay 壁纸，支持原始缓存备份与恢复。基于 [worse_query](https://github.com/forcequitOS/worse_query)。

## 使用要求

- iOS **26.0–26.7.2** 或 **27.0–27.2.1**。
- 未签名 IPA 需用支持 App Group 的工具签名，例如 SideStore、AltStore 或 Impactor。

## 安装

未签名 IPA 需要自备 Apple ID 签名。用软件源最省事，装一次之后随版本更新：

```
https://linkpass888.github.io/Sideload/source.json
```

在 [AltStore](https://altstore.io/)、SideStore 或 Feather 里添加这个源，之后直接在源里安装与更新。也可以打开 [侧载入口页](https://linkpass888.github.io/Sideload/) 点按钮自动加源。源里还有 Kazumi 与 AirBeep。

也可以从 [Releases](https://github.com/LinkPass888/CarCanvas/releases/latest) 手动下载 `CarCanvas-v*-unsigned.ipa`，用支持 App Group 的工具签名安装。

## 五步上手

1. 在 CarPlay **设置 → 壁纸**中选择图案壁纸生成缓存。**系统最多只缓存 6 个壁纸。**

   ![CarPlay 壁纸选择界面](docs/carplay-wallpaper-picker.png)

2. 打开 CarCanvas 的 **CarPlay** 页，点 **重试**。
3. 点目标文件的预览选择照片。每个文件单独修改，先在本地暂存。
4. 点 **应用**，写入待处理修改。
5. 等待界面重载后，重新连接 CarPlay 查看壁纸。

## 已知限制

- **无法区分车机。** CarPlay 的配对记录位于 `/var/mobile/Library/Preferences/com.apple.carplay.plist`，不在任何应用容器内。`worse_query` 只为容器路径签发沙箱扩展，`cfprefsd` 也拒绝该系统域，因此应用无法判断哪个缓存属于哪台车，所有缓存会一起列出。
- **最多 6 个缓存壁纸。** CarPlay 只保留当前在壁纸选择器中选中的壁纸，因此缓存目录最多有 6 个文件，而不是历史上用过的全部壁纸。

## 备份与维护

- 新发现的缓存会自动备份。单文件或统一 **恢复** 后，再点 **应用** 生效。
- 预览旁的 **清空** 只撤销待应用修改，不删除系统缓存。
- 设置中的 **清除缓存** 会永久删除壁纸缓存、全部备份及修改状态，保留旧导出和历史记录。这是维护操作，不是上手步骤。

## 构建

使用 Xcode 26 与 XcodeGen，或通过 GitHub Actions 构建。仓库只保存源码，IPA 由 CI 生成。

```sh
brew install xcodegen
xcodegen generate
bash scripts/build-unsigned-ipa.sh
```

### 直接安装到真机

连接 iPhone/iPad、信任 Mac、开启开发者模式，并在 Xcode Accounts 登录。需要支持 App Group 的开发团队，以及已关联到 Bundle ID 的 App Group；仓库原有占位 Group 不能直接用于你的团队。

```sh
brew install xcodegen
bash scripts/install.sh --list
bash scripts/install.sh --launch
```

安装脚本已预设个人开发者签名配置（Team ID、App Group 和 Bundle ID），通常直接执行 `bash scripts/install.sh` 即可完成 Debug 构建、签名和真机安装；添加 `--launch` 可在安装后启动应用。多个设备时用 `--device UDID` 指定，`--release` 构建 Release。也可以通过命令行参数或 `CARCANVAS_TEAM_ID`、`CARCANVAS_APP_GROUP`、`CARCANVAS_BUNDLE_ID` 环境变量覆盖默认值。账号必须有权限为该 App Group 配置签名。不修改原始签名文件，不影响未签名 IPA 构建。

## macOS 壁纸编辑器

昂科威 Plus 可校准模板、背景取色、日夜预览及透明 PNG 导出：

```sh
bash scripts/run-mac-editor.sh
```

### macOS 编辑器正式打包（签名 / 公证 / DMG）

需要安装 Developer ID Application 证书，并在钥匙串中配置好 `notarytool` 公证凭证。公证配置名称默认为 `AC_NOTARY`：

```sh
bash scripts/build-release.sh
```

默认同时构建 macOS 编辑器和 iPhone/iPad 应用：

- macOS：分别生成 Apple Silicon（arm64）和 Intel（x86_64）版本的 DMG 与 ZIP，使用 Developer ID Application 签名、Hardened Runtime、时间戳，并对 App 和 DMG 执行公证及票据装订。公证配置默认使用钥匙串中的 `AC_NOTARY`。
- iOS：使用个人开发者 Team ID `92F276A28J`、App Group `group.cpatain.carcanvas` 和 Bundle ID `com.cpatain.carcanvas`，通过 Xcode 自动签名导出 Development IPA：`dist/CarCanvas-iOS-development.ipa`。需要在 Xcode 登录对应付费开发者账号，并确保 App Group 已在开发者后台注册、关联到 App ID；目标 iPhone 必须先注册到该开发团队，才能安装此 Development IPA。

iOS 不使用 Developer ID，也不走 macOS Notary 公证流程；iOS IPA 由 Apple Development 证书和开发描述文件签名。只构建某个平台可使用 `--mac-only` 或 `--ios-only`。可通过 `TARGET_ARCHS="arm64"` 或 `TARGET_ARCHS="x86_64"` 控制 macOS 架构。本机测试可使用 `--unsigned` 跳过正式签名和公证（iOS 会生成未签名 IPA）。公证配置可用 `--notary-profile` 覆盖，默认 `AC_NOTARY`。

详见 [使用说明及真机验证边界](docs/buick-wallpaper-editor.md)。

## 许可与致谢

[GPL-3.0-or-later](LICENSE) · [组件许可](THIRD_PARTY_LICENSES/README.md)

感谢 [worse_query](https://github.com/forcequitOS/worse_query) 与 [原始 CarCanvas](https://github.com/Dcsyhi1998/CarCanvas)。

[Telegram 频道](https://t.me/linkpass666) · [爱发电](https://afdian.com/a/linkpass)

仅用于自己的设备，操作前请备份。非 Apple 官方产品。
