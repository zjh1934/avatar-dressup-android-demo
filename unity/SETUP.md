# 从零搭到出包（不用懂代码也能照着点）

## 0. 准备

- 大陆：装 **团结引擎 Hub → 团结引擎 2.0**（Unity 6 在大陆下架）
- 海外：装 **Unity Hub → Unity 6 LTS**
- 安卓机一台（中端机当验收机）、USB 线

## 1. 新建工程

Unity Hub → New Project → 选 **3D (URP)** 模板 → 名字 `AvatarDressUp` → Create。

把本 `unity/` 目录里的东西拷进新工程：
- `Packages/manifest.json` 覆盖（或手动在 Package Manager 里装 URP、Addressables、TextMeshPro、UGUI）
- `Assets/Scripts/`、`Assets/Editor/`、`Assets/Fonts/`、`Assets/StreamingAssets/` 整个拷进 `Assets/`
- 等 Unity 编译完（Console 无红字）

## 2. 搭场景

新建 `Assets/Scenes/Main.unity`，打开后：

1. **地面/街区**：拖入 Fab 上的 Quixel 写实街区资产（没有就先用 Cube 摆一排建筑占位）。
2. **光**：Directional Light 调成黄昏暖色，Window → Rendering → Lighting 里烘焙或开 URP 的 Additional Lights。
3. **角色**：拖入写实角色 prefab（MetaHuman 导出 / Character Creator 5 导出），确认它带 `SkinnedMeshRenderer` + BlendShape + `Animator`。
4. **主骨架**：角色身上挂 `AvatarCustomizer`，把骨架根节点拖到 `masterSkeletonRoot`、身体网格拖到 `bodyMesh`、填好 `morphNames`（与模型导出的 BlendShape 名一致）。
5. **漫游**：角色挂 `CharacterController` + `ThirdPersonAvatarController`，把 Main Camera 拖到 `followCamera`。
6. **卡片栏**：Canvas 上挂 `CardWardrobeUIController`，把 `Assets/Fonts/ui_zh.ttf` 拖到 `font`，把 `AvatarCustomizer` 拖到 `customizer`，可选把两个 Text 拖到 `statusText` / `toastText` 看读卡反馈。`cardRoot` 留空时脚本会自动在屏幕底部生成一条横向卡片栏。
   - 卡面在 `Assets/StreamingAssets/Cards/*.png`，每张 PNG 的 `tEXt:avatarcard` 里内嵌完整角色数据（17 组 morph 权重、肤色发色瞳色、妆容、10 个部位、上下装/鞋颜色、光泽）；
   - 点**人物卡** = 连脸型一起重建；点**服装卡** = 只换搭配、脸型保留；
   - 若 PNG 元数据读取失败，`AvatarCardCodec` 会自动回退读同目录 `cards.json`。
   - `Assets/StreamingAssets/Atlases/atlas_<id>.png` 是贴身写实服装贴图，`ApplyCardWithAtlas()` 读卡后异步赋给人体材质；角色须按圆柱 UV 展开（见 `assets/art/README.md`）。
7. **竖屏**：Canvas Scaler 设 `Scale With Screen Size`，参考分辨率 **720×1280**；卡片栏 2 行 4 列。

点 Play：左半屏拖动走动、右半屏拖动转视角、底部点卡**整个人换样**、捏脸滑条驱动 morph（不是整体缩放）。Console 里应看到 `[CARDS] loaded=8` 与 `[CARD] activated=0 ...`。

## 3. Player Settings（决定「不用卸载」）

Edit → Project Settings → Player → Android：

| 项 | 值 |
|---|---|
| Package Name | `com.yuanbao.avatardressup`（**不许改**） |
| Version | `1.0.0`，Bundle Version Code `8` |
| Minimum API | Android 7.0 (24) |
| Target API | 35（Google Play 2026 起新包要求 API 36，出海外前核对当年规则） |
| Default Orientation | **Landscape Left** |
| Target Architectures | **ARM64**（勾掉 ARMv7） |
| Texture Compression | **ASTC** |
| Scripting Backend | IL2CPP |

**签名**：把根目录 `android/debug.keystore` 拷到本机一个固定路径，在 Publishing Settings 里勾 Custom Keystore，密码 `android`、别名 `androiddebugkey`。换机器也要用同一份，否则系统要求卸载重装。正式上架请另建私有发布密钥，不要入库。

## 4. 出包

File → Build Settings → 把 `Scenes/Main.unity` 加进 Scenes In Build → 选 Android → Build，选输出 `avatar-dressup-demo.apk`。

或命令行（CI/批量用）：

```bash
Unity -batchmode -quit -projectPath . \
  -executeMethod AvatarDressUp.Editor.BuildAndroid.Perform \
  -outputPath avatar-dressup-demo.apk \
  -keystore /path/to/android/debug.keystore
```

脚本会**强制写死**包名、竖屏（`UIOrientation.Portrait`）、ARM64、版本号，防止漂移。

## 5. 为什么 Release 直链上不是这个包

GitHub Actions 的公共 runner 没有 Unity/团结引擎 license 激活文件，无人值守跑不了 Unity 的 Android 构建。所以仓库 CI 继续用 Godot 出「验证壳」APK 挂在 Release 直链上；Unity 包在你本机出。两边包名一致、签名用同一把钥匙时，也可以互相覆盖安装。

## 6. 验收清单

- [ ] 装新包不提示「签名冲突」、不用卸载
- [ ] 进游戏自动竖屏，卡片栏两行四列、按钮单手可达
- [ ] 底部能看到 8 张 PNG 人物卡/服装卡，点一张 3D 角色立刻变
- [ ] 捏脸滑条拖动时脸真的变形（morph 顶点位移，不是整体缩放）
- [ ] 走动时四肢摆动，静止有待机动作
- [ ] 中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住
- [ ] 退出重进捏脸与换装状态能还原
