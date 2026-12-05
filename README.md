# 写实捏人换装 · I 社式数据卡版（Android）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![真人](https://img.shields.io/badge/写实真人-34%20morphs-478CBF)
![数据卡](https://img.shields.io/badge/PNG%20内嵌角色数据-8%20张-orange)
![捏脸](https://img.shields.io/badge/17%20组滑条%20%2B%207%20外观项-blue)
![换装](https://img.shields.io/badge/10%20部位独立换装-green)

**上一版卡片点了没用，是做错了，不是你没点对。** 卡只是一张 JPG + 一个索引，点了只改几个小挂件颜色，人物主体根本没变；而且点击依赖 Button 信号，安卓触摸不可靠。这一版按 I 社（AI 少女 / PlayHome / 恋活）的 Chara Maker 重做：**卡 = PNG 图片 + 里面藏着的完整角色数据，点卡 = 在引擎里实时重建整个 3D 人**。

## 直接下载安装

**APK 直链（永久不变）**

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[Release 页](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [CI 构建记录](https://github.com/zjh1934/avatar-dressup-android-demo/actions)

安卓 5.0+ / arm64（建议 7.0+ 中端机验收），无联网、无登录、无 Google Play，自动横屏。

> **只卸载这一次**：最早期 WebView 竖屏原型是 CI 临时签名，与本版固定签名不同，装过它要先卸一次；从引擎版起每次出包直接覆盖安装。

## 这一轮修了什么

| 你看到的问题 | 这一版 |
|---|---|
| 人物卡 / 服装卡点了没反应 | 点击改成**坐标直接命中**（`_card_index_at`），不再依赖 Button 信号；点下去有高亮边框、顶部 toast、状态栏文字三重反馈，CI 断言 `[CARD] activated=0` 必须出现 |
| 点了也没变化 | 卡片不再只改小挂件：`_apply_look()` 一次重建**肤色 / 发色 / 瞳色 / 妆容 / 上衣 / 下装 / 鞋 / 材质光泽 / 10 个部位**，整个人明显换样 |
| 卡只是一张图 | 每张 PNG 用标准 `tEXt:avatarcard` 内嵌完整角色数据（17 组 morph 权重、肤色发色瞳色、妆容、10 部位、上下装/鞋颜色、光泽）。**读卡 = 读数据重建**，不是换封面 |
| 人物卡 / 服装卡没区别 | **人物卡**连脸型体型一起重建；**服装卡**只换 10 部位搭配、脸型保留，对应 I 社 `UserData/chara` 与 `UserData/coordinate` |
| 人黑得像木偶、头是个球 | 加跟随相机的正面补光；发壳缩小只盖头顶，露出脸；眼球可换瞳色，加腮红；衣服主体上色 |

### 捏人换装做扎实的部分

- **17 组双向滑条 → 34 个真实 glTF morph targets**（脸宽、脸颊、年龄感、颧骨、下颌、下巴长、鼻高、鼻宽、眼大小、嘴宽、肩宽、腰围、腿长、臀围、胸围、肌肉、腹部），按 **脸型 / 五官 / 身体** 三组分类，滑条直接调 `set_blend_shape_value` 做顶点位移
- **7 项外观细项**：肤色、发色、瞳色、腮红、口红、眼影、材质光泽
- **10 个部位独立换装**：发型 / 帽子 / 上衣 / 下装 / 鞋 / 手套 / 眼镜 / 饰品 / 披风 / 手持，每个「无 / 轻装 / 重装」，全部挂在共享骨架上随动画摆动
- **Chara Maker 式操作**：随机捏人、重置为中性、保存当前角色为卡（`user://cards/my_avatar.json`，数据只留本机）
- 打开「捏脸」自动切正面脸部特写相机，能看着脸被推拉变形

右下「角色」键现在循环四个编辑页签：捏脸 → 妆容 → 部位 → 卡片。

## I 社那套到底是什么（这次对齐了）

查证结论：I 社人物卡看起来是普通 PNG，实际在 PNG 里追加了二进制数据块（脸部滑条、骨骼偏移、肤色、瞳色、发型、服装 ID、挂点、颜色、材质光泽、插件扩展），读卡时 Unity 引擎**实时重建整个 3D 角色**；服装卡单独存搭配；卡面只是角色编辑界面里拍的游戏内截图。[citation:1][citation:9][citation:3]

捏脸细到颚骨前后/宽窄/角度、内外眼角、左右异色瞳、瞳孔高光、眼白颜色、晒痕、刘海角度；服装分部位并可独立调色、花纹、光泽、破损；引擎是 Unity（Mono + AssetBundle + `UserData` 存卡）+ 自研高精度模型 + 布料/动态骨骼。[citation:7][citation:10][citation:8][citation:6]

**本仓库已同构的部分**：PNG 内嵌数据卡、读卡实时重建、人物卡/服装卡分离、按部位换装、共享骨架重绑定、本机存卡、`unity/` 里的 Unity 6 + URP 正式工程。

**还差得远的部分**：捏脸项数量（34 morph + 7 外观 vs 上百项）、模型精度（MakeHuman 参数化人体 vs 自研高精度模型）、服装资产量（10 个程序化部位 vs 数十 GB 社区 zipmod）、卡面与 3D 模型一一对应、布料物理。缺的是美术资产与 TA 工时，不是卡片格式——管线已经铺好，可以直接往上堆资产。完整对照表见 [assets/cards/README.md](assets/cards/README.md)。

## 「那种游戏引擎」整上了：`unity/`

| 轨道 | 位置 | 作用 |
|---|---|---|
| 验证壳 | 根目录 Godot 4.3 | CI 无人值守出包，保证 Release 直链永远有能装的 APK |
| **正式工程** | [`unity/`](unity/README.md) | **Unity 6 / 团结引擎 2.0 + URP** |

`unity/` 已给出 `AvatarCardCodec`（读 PNG 内嵌数据）、`CardWardrobeUIController`（点卡重建）、`AvatarCustomizer`（BlendShape 捏脸 + 共享骨架换装 + `ApplyCard`）、`ThirdPersonAvatarController`、`BuildAndroid`、[SETUP.md](unity/SETUP.md) 三步接入说明。

> **为什么直链上不是 Unity 包**：GitHub Actions 公共 runner 没有 Unity / 团结引擎 license 激活文件，跑不了无人值守 Android 构建。Unity 包在本机 `-executeMethod AvatarDressUp.Editor.BuildAndroid.Perform` 出；两边包名一致、同一把签名钥匙时可互相覆盖安装。

## 场景

黄昏城市街区：柏油主路、车道线、斑马线、人行道、12 栋玻璃幕墙/砖墙建筑、发光商铺、16 根路灯、5 辆车、天际线背景板、暖雾。**仍是贴图 + 体块，不是 Quixel 扫描级**，达不到 GTA 画质；`assets/world/README.md` 写了替换位。

## 「能跑起来」的证据

CI 每次都做：

1. `tools/build_cards.py --verify`：纯 stdlib 遍历 PNG chunk，确认 8 张卡的 `tEXt` 数据都能还原（17 morph / 10 部位）
2. Godot headless 导入校验：真人网格 13,380 顶点 / 34 morph / 23 骨骼
3. **运行时冒烟**：主场景实际跑 90 帧，断言 `[SMOKE] _ready ok ... morphs=34`、`set_blend_shape_value called OK`、`[CARDS] loaded=8`、`[CARD] id=char_male`、`[CARD] activated=0`（点卡真的触发重建）
4. 导出 APK → `aapt` 校验包名 `com.yuanbao.avatardressup`、`apksigner` 比对证书 SHA-256 与仓库 keystore、卡面与街区资源确实进包
5. 重建同名 `v0.1.0` Release，直链不变

## 目录

```
.
├── project.godot / export_presets.cfg / android/debug.keystore
├── assets/
│   ├── models/          # HumanRealistic.glb（34 morph）+ 示例模型 + CC0 源数据
│   ├── cards/           # ★ 8 张 PNG 数据卡 + cards.json 明文镜像 + README
│   ├── world/           # 城市街区贴图
│   └── fonts/ui_zh.ttf
├── tools/
│   ├── build_cards.py   # ★ 生成 / 校验 PNG 内嵌角色数据
│   ├── card_source/     # 卡面底图（不进 APK）
│   └── build_human_glb.py
├── scripts/main.gd      # 街区、真人、卡片数据、捏脸、10 部位、UI、正面补光
├── unity/               # ★ Unity 6 / 团结引擎 2.0 + URP 正式工程
└── .github/workflows/build-apk.yml
```

## 验收口径

- 覆盖安装不提示签名冲突、不用卸载
- 进游戏自动横屏
- **底部点任意一张卡，人物立刻换样**（衣服颜色、发型、装备、脸型），有 toast 和状态栏反馈
- 点人物卡脸型变、点服装卡脸型不变
- 捏脸滑条拖动时脸真的变形，走动四肢摆动
- 中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住

## 诚实的边界

1. **不是 I 社画质**：卡面是 AI 概念立绘，3D 是 MakeHuman 参数化真人（解剖比例正确，无扫描毛孔皱纹），街区是体块贴图。格式与重建管线对齐了，资产量差几个数量级。
2. **卡面与 3D 模型尚未一一对应**，第二张人物卡共用同一套真人网格换参数，不是卡面上那位角色。
3. `unity/` 的 C# 未在 Unity 内编译验证；沙盒无 Unity，个别版本 API 名称差异按编译器提示微调。
4. **没在真机上跑过**：CI 证明引擎启动、跑帧、卡片数据读出并触发重建、资源进包、签名可覆盖；帧率与温度请用中端机实测。CI 的 headless 无渲染器模式下会刷 `ERROR: Parameter "m" is null` 这类引擎级噪声（上一版也有），不是 GDScript 错误，真机 GPU 渲染不出现。
5. 本期不含无缝大世界流式加载、昼夜天气、NPC、联机、物理布料、内购、账号云存档、iOS 包。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1+++ | 城市街区 + PNG 卡片栏 + Unity 工程骨架 | ✅ |
| M1++++ | **PNG 内嵌数据卡、读卡重建、17 组捏脸 + 7 外观项、10 部位换装、点卡反馈** | ✅ 本仓库 |
| M2 | MetaHuman / CC5 按卡一一对应、上百项捏脸（眼角/瞳高光/晒痕/刘海）、Quixel 扫描街区、20+ 套服装、妆容贴图、布料物理、ASTC/LOD/分包 | ⬜ |
| M3 | 软著 / APP 备案 / 隐私合规 / TapTap / Google Play API 36 + AAB | ⬜ |
| M4 | 版号与商业化 | ⬜ |

## 许可

工程代码 MIT，见 [LICENSE](LICENSE)。主角色 **MakeHuman Community CC0 1.0**；卡面为 AI 生成仅作演示、不单独转售；其余来源见 [assets/models/README.md](assets/models/README.md) 与各目录 README。
