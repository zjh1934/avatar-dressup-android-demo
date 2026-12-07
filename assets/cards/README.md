# 人物卡 / 服装卡：PNG 内嵌完整角色数据

这一版**不是「一张 JPG + 换个索引」**。对标 I 社（AI 少女 / PlayHome / 恋活 / HS2）的 Chara Maker 卡系统，做成了：

> **卡 = 一张能正常当图片看的 PNG + 里面藏着的完整角色数据。点卡 = 在引擎里实时重建整个 3D 人。**

## 卡里到底藏了什么

`*.png` 是 100% 合法的 PNG，用标准 `tEXt` 块存了 `avatarcard`（base64 JSON）：

| 字段 | 内容 |
|---|---|
| `kind` | `character` 人物卡 / `coordinate` 服装卡 |
| `morphs` / `morph_values` | 17 组脸型与体型滑条 → 34 个真实 glTF morph targets 的权重 |
| `skin` / `hair` / `iris` | 肤色、发色、瞳色 RGB |
| `makeup` | 腮红、口红、眼影强度 |
| `top` / `bottom` / `shoes` | 上衣、下装、鞋的颜色 |
| `gloss` | 材质光泽 / 金属度 |
| `slots` | 10 个部位各是「无 / 轻装 / 重装」 |

**读人物卡**：脸型、肤色、体型、发色、全套服装一次性重建。
**读服装卡**：只换 10 个部位搭配与配色，脸型保持不变（这就是 I 社 `UserData/coordinate` 的语义）。

I 社原版把二进制块追加在 PNG `IEND` 之后；这里放进标准 `tEXt` chunk，好处是文件仍是合法 PNG，Godot / Unity 当纹理导入零风险，看图软件能正常显示，也不会因为被聊天软件转格式就悄悄丢数据。生成与校验工具：[`tools/build_cards.py`](../../tools/build_cards.py)。

```bash
python3 tools/build_cards.py --verify   # 纯 stdlib 校验 8 张卡的数据都能还原
python3 tools/build_cards.py            # 从 tools/card_source/*.jpg 底图重新生成
```

`cards.json` 是同一份数据的明文镜像，供 CI 校验、编辑器调试，以及导出 APK 后 PNG 被引擎重映射时逐卡回退用。

## 卡面与 3D 模型的关系（双轨）

I 社的卡面是**在角色编辑界面里拍的游戏内截图**，卡面只是给人看的封面，不参与数据重建。这里同构：

- **卡面**：2D 写实立绘，用于列表、收藏、商店，加载快、美术成本可控；
- **3D 人**：场景里真正会动的人（23 骨骼 + 34 morph 顶点捏脸），点卡后按数据重建。

## 当前 8 张卡

| 文件 | 类型 | 作用 |
|---|---|---|
| `char_male.png` | 人物卡 | 都市·男：整套脸型 / 肤色 / 深蓝通勤装 |
| `char_female.png` | 人物卡 | 备选角色：另一套脸型 / 浅色针织 / 全套妆容 |
| `outfit_trench.png` | 服装卡 | 炭灰风衣 |
| `outfit_hoodie.png` | 服装卡 | 周末卫衣 |
| `outfit_field.png` | 服装卡 | 户外夹克 |
| `outfit_leather.png` | 服装卡 | 夜行黑 |
| `outfit_knit.png` | 服装卡 | 奶油针织 |
| `outfit_coat.png` | 服装卡 | 暖冬大衣 |

## 10 个部位槽位

`发型 / 帽子 / 上衣 / 下装 / 鞋 / 手套 / 眼镜 / 饰品 / 披风 / 手持`，每个 0 无 / 1 轻装 / 2 重装，全部挂在**同一套共享骨架**上，随动画摆动。这对应 I 社把服装拆成上衣、下装、内衣、鞋袜、手套、眼镜、帽子、饰品的做法。

## 捏脸分组

按 I 社 Chara Maker 的分类组织成 **脸型 / 五官 / 身体** 三组共 17 组双向滑条（34 morph），外加 **肤色、发色、瞳色、腮红、口红、眼影、材质光泽** 7 项外观细项，以及 `随机捏人 / 重置 / 保存当前角色为卡`。

## 与 I 社的差距（不吹牛）

| 维度 | I 社 AI 少女 / PlayHome | 本原型 |
|---|---|---|
| 卡片数据 | PNG 内嵌完整角色（脸/身/发/妆/服/挂点/插件扩展） | ✅ 已同构，17 morph + 肤色发色瞳色妆容 + 10 部位 + 光泽 |
| 读卡重建 | 引擎实时重建整个人 | ✅ 已实现（人物卡全重建 / 服装卡保留脸型） |
| 捏脸细度 | 上百项：颚骨前后宽窄角度、内外眼角、瞳孔高光、左右异色瞳、晒痕、刘海角度 | ⚠️ 34 morph + 7 外观项，细度只有其零头 |
| 模型精度 | 自研高精度人物 + 大量 shape key + 布料 / 动态骨骼 | ⚠️ MakeHuman CC0 参数化人体，解剖比例正确但无扫描毛孔皱纹 |
| 服装资产量 | 本体 + 数十 GB 社区 zipmod | ⚠️ 10 个程序化部位网格，6 套搭配 |
| 引擎 | Unity（Mono + AssetBundle + UserData 存卡） | Godot 验证壳 / `unity/` 里是 Unity 6 + URP 正式工程骨架 |
| 卡面 | 游戏内实时渲染截图 | ⚠️ AI 生成概念立绘，与 3D 模型尚未一一对应 |

要达到甚至超过 I 社，缺的不是卡片格式，是**美术资产量与 TA 工时**：按每张卡制作对应的 MetaHuman / CC5 角色、按每个部位制作共享骨架的服装网格、补布料物理与妆容贴图系统。这套数据格式与重建管线已经铺好，可以直接往上堆资产。

## 来源与授权

卡面为 AI 生成的概念立绘，仅用于原型演示，不单独转售、不作为最终商用美术；正式发行请替换为自有或已授权立绘。底图在 `tools/card_source/`。Unity 工程用的是同一套卡：`unity/Assets/StreamingAssets/Cards/`。


## v0.8.0 补：卡数据现在驱动「贴身写实服装」

卡里的 `top` / `bottom` / `shoes` / `skin` / `hair` / `gloss` / `makeup` / `slots` 现在不只是改色，
还直接生成 `assets/art/atlas_<id>.png` —— 贴在真人网格圆柱 UV 上的写实服装图。
点卡 = 换 atlas + 重建 morph 权重，衣服贴合人体曲线，不再用 `BoxMesh` 假装。
详见 [assets/art/README.md](../art/README.md)。
