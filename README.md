# 小黑屋（A Dark Room · Godot 中文加速版）

> 「醒来。头痛欲裂。视线模糊。来生火吧。」

本项目是基于经典极简文字生存冒险游戏 [**A Dark Room**](https://github.com/doublespeakgames/adarkroom)（原版遵循 **Mozilla Public License 2.0** 协议），使用 **Godot 4.7.2** 原生重制的简体中文 Android/桌面开源版本。

本仓库严格遵循 **MPL-2.0** 开源协议，完整公开全部源码与资源修改，保留原作者署名，并剔除了网页版引流与外部商店链接。

---

## 主要特性

- **100% 还原原版剧情与机制**
  - 完整还原上游全部 **47 组事件 / 273 个剧情与战斗场景**（生火间、林中/村落、漫漫尘途、61×61 荒野探索、13 类经典地标、残破战舰 6 大舱区与最终 Boss、嗡鸣制造机与蓝图、古老星舰与太空逃逸结局、舰队信标隐藏结局）。
  - 完整还原敌方全部特殊技能（护盾回血、充能 4 倍伤、狂暴连击、冥想反伤、剧毒持续掉血、死亡自爆、Boss 不朽漫游者循环）、玩家强化（`stim`）与动能护盾、小偷触发与失物追回、原版计分公式与二周目「毁灭村庄」遗产继承。
  - 完整内嵌原版 **86 条环境配乐与交互音效**（转换为紧凑 `.ogg` 格式）。
- **全量简体中文补全**
  - 补全原版汉化缺失的 250+ 条文案（含残破战舰、制造机、事件按钮、战斗状态等），全流程 0 英文残留。
- **移动端体验优化**
  - 原生竖屏触控界面、安全区刘海屏适配、日夜主题切换、大地图方向键 + 点触移动 + 跟随/全景切换。
  - 自定义 [TouchScrollContainer](scripts/touch_scroll_container.gd)：手指按在按钮、卡片或顶部剧情日志上即可流畅上下/左右滑动，带惯性滚动与 `12px` 防误触死区。
  - **多档时间加速器**：支持 `1x / 2x / 4x / 8x / 16x` 自由切换，默认开启「战斗自动原速」保护。
  - **纯离线零权限**：不申请网络、定位、存储等任何敏感权限，支持 Base64 存档码一键导入导出。

---

## 开源协议与版权声明（MPL-2.0）

- 本项目源代码与数据文件遵循 **[Mozilla Public License 2.0 (MPL-2.0)](LICENSE.md)** 协议开源。
- 原作 **A Dark Room** 由 **Michael Townsend** 及 **Doublespeak Games** 社区贡献者开发，原版仓库地址：<https://github.com/doublespeakgames/adarkroom>。
- 本项目所有第三方资源（开源字体、原版音频、Godot 引擎等）许可详情请参阅 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## 本地运行、测试与打包

### 环境要求
- [Godot Engine 4.7.2](https://godotengine.org/)（Standard 版）
- Android 打包需安装对应版本的 Android Export Templates 与 Android SDK Command-line Tools

### 运行自动化回归测试（90 项）
```bash
godot --headless --path . --script res://tests/test_runner.gd
```
测试覆盖全部 47 组事件 / 273 个场景的汉化、音频与跳转校验、全部敌方战斗技能、软锁保护、16x 压力测试、触摸滚动防误触与存档导入导出。

### 导出 Android Release APK
为保护签名安全，本仓库不包含正式签名密钥。导出前请先使用 `keytool` 生成自己的 Release Keystore，并通过环境变量传入签名信息（不会写入仓库）：

```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="/path/to/your-release.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="your-key-alias"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="your-store-password"

godot --headless --path . --export-release "Android" build/adarkroom-godot-release.apk
```
