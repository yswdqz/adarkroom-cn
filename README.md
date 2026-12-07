# 小黑屋（A Dark Room 中文修复版）

> 「醒来。头痛欲裂。视线模糊。来生火吧。」

基于经典极简文字生存冒险游戏 [**A Dark Room**](https://github.com/doublespeakgames/adarkroom)（**Mozilla Public License 2.0**）制作的简体中文修复与移动端适配开源版本。

---

## 简介

- **完整还原原版**：保留原作全部剧情、玩法与音频，去除网页版引流与外链。
- **中文补全与修复**：补全原版缺失的简体中文翻译并修正显示问题。
- **移动端适配**：竖屏触控界面、流畅滑动与日夜主题切换。
- **时间加速功能**：额外添加了多档倍速调节，方便快节奏游玩（支持战斗自动原速）。
- **纯离线零权限**：不申请网络或存储等敏感权限，支持存档码导入导出。

---

## 开源协议与版权声明（MPL-2.0）

- 本项目遵循 **[Mozilla Public License 2.0 (MPL-2.0)](LICENSE.md)** 协议开源。
- 原作 **A Dark Room** 由 **Michael Townsend** 及 **Doublespeak Games** 社区贡献者开发，上游仓库：<https://github.com/doublespeakgames/adarkroom>。
- 第三方资源与引擎许可详情请参阅 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## 本地构建

```bash
# 运行自动化测试
godot --headless --path . --script res://tests/test_runner.gd

# 导出 Android Release APK（签名信息通过环境变量传入）
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="/path/to/release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="your-key-alias"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="your-store-password"
godot --headless --path . --export-release "Android" build/adarkroom-cn-release.apk
```
