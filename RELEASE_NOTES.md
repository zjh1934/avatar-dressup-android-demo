## v0.1.0 · PNG 数据卡重建版 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装到安卓 5.0+ / arm64 手机即可运行，自动横屏，无需联网、无需登录、无需 Google Play。

### 这一版修的是「卡片点了没用」

上一版卡只是一张 JPG + 一个索引，点了只改几个小挂件颜色，人物主体没变；点击还依赖 Button 信号，安卓触摸不可靠。现在按 I 社（AI 少女 / PlayHome / 恋活）的 Chara Maker 重做：

- **卡 = 合法 PNG + `tEXt:avatarcard` 内嵌完整角色数据**：17 组 morph 权重、肤色 / 发色 / 瞳色、妆容（腮红 / 口红 / 眼影）、10 个部位服装状态、上 / 下装 / 鞋颜色、材质光泽。`tools/build_cards.py` 生成与校验，`cards.json` 明文镜像兜底。
- **点卡 = 读数据实时重建整个 3D 人**，不是换张封面：人物卡连脸型体型一起重建；服装卡只换 10 部位搭配、脸型保留。
- **点击改成坐标直接命中**，不再依赖 Button 信号；点下去有高亮边框 + 顶部 toast + 状态栏三重反馈。
- **换装真的看得见**：肤色 / 发色 / 瞳色 / 妆容 / 上衣 / 下装 / 鞋 / 光泽 / 10 个部位一次性重建。
- **捏人做扎实**：17 组双向滑条 → 34 个真实 morph 顶点位移，按脸型 / 五官 / 身体分组；外加肤色、发色、瞳色、腮红、口红、眼影、光泽 7 项；10 个部位独立「无 / 轻装 / 重装」；随机捏人、重置、保存当前角色为卡。
- **人物不再是黑木偶**：加跟随相机的正面补光，发壳缩小只盖头顶露出脸，眼球可换瞳色、加腮红。

### 正式引擎工程

[`unity/`](https://github.com/zjh1934/avatar-dressup-android-demo/tree/main/unity) 新增 `AvatarCardCodec`（读 PNG 内嵌数据）、`CardWardrobeUIController`（点卡重建）、`AvatarCustomizer.ApplyCard`（整套参数写回角色），按 [SETUP.md](https://github.com/zjh1934/avatar-dressup-android-demo/blob/main/unity/SETUP.md) 接入 Unity 6 / 团结引擎 2.0 + URP。

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup`（固定） |
| 签名 | 仓库内 `android/debug.keystore`，SHA-256 由 CI 强制校验 |
| versionName / versionCode | `0.5.0` / `1` |
| 屏幕 | landscape（横屏，1280×720） |
| 验证壳引擎 | Godot 4.3 · gl_compatibility |
| 正式引擎工程 | `unity/`（Unity 6 / 团结引擎 2.0 + URP） |
| 资源 | 真人 GLB（34 morph）+ 8 张 PNG 数据卡 + 5 张街区贴图 + 中文 UI 字体子集 |

### CI 保证

`build_cards.py --verify` 校验 8 张 PNG 的内嵌数据 → Godot headless 导入校验（34 morph / 23 骨骼）→ 主场景实际跑 90 帧，断言 `morphs=34`、`set_blend_shape_value called OK`、`[CARDS] loaded=8`、`[CARD] id=char_male`、`[CARD] activated=0` → 导出 APK → `aapt` 校验包名、`apksigner` 比对签名、卡面与街区资源进包 → 发布。任一环节失败即标红。

### 已知限制

- **不是 I 社画质**：捏脸项数量（34 morph + 7 外观 vs 上百项）、模型精度（MakeHuman 参数化人体 vs 自研高精度模型）、服装资产量（10 个程序化部位 vs 数十 GB 社区 zipmod）都差得远；缺的是美术资产与 TA 工时，管线已铺好。
- 卡面是 AI 概念立绘，与 3D 模型尚未一一对应；街区是体块 + 贴图，不是 Quixel 扫描级。
- Release 直链仍是 Godot 验证壳（Actions 无 Unity license），Unity 包按 SETUP.md 在本机出。
- CI 证明引擎启动、跑帧、卡片数据读出并触发重建、签名可覆盖；**真机帧率与温度请实测**。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
