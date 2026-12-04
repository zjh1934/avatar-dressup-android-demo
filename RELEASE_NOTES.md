## v0.1.0 · 可玩原型 APK

**直接下载**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装到安卓 7.0+ 手机即可运行，无需联网、无需登录、无需 Google Play。

### 这一版有什么

- 15 个捏脸滑条 + 身高/体型调节，拖动即时生效
- 8 套一键套装，外加「上衣 / 下装 / 鞋履 / 发型」4 个独立槽位，可任意混搭
- 约 60m × 60m 庭院：地面、小路、20 棵树、围墙、雾与天空
- 左摇杆走动、右侧拖动转视角、拍照（长按保存图片）
- 左上角常驻 FPS，方便在中端机上量帧率

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup` |
| versionName / versionCode | `0.1.0` / `1` |
| minSdk / targetSdk | 24 / 35 |
| 签名 | Android debug keystore（可直接安装） |
| 依赖 | 无第三方原生依赖；three.js r128 已随包打入 assets |
| 构建 | GitHub Actions · Gradle 8.9 · AGP 8.6.1 · JDK 17 · `assembleDebug` |

### 验收建议

中端安卓机连续走动 15 分钟，看左上角 FPS 是否稳定 ≥ 24、机身是否发烫；把滑条拖到两端看是否裂模，混搭 10 次看是否穿模。

### 已知限制

- 角色与场景是**程序化占位几何**，不是写实扫描资产；写实观感需后续采购 MetaHuman / Character Creator 5 / Quixel Megascans 并做移动端减面。
- 本期不含开放世界流式加载、NPC、联机、内购、账号、云存档、布料物理、昼夜天气、iOS 包。
- CI 保证编译与资源完整性，**真机表现请以实测为准**。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
