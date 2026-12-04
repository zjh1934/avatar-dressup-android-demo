# 3D 模型来源与许可

这一版的主角是**真正的 3D 真人模型**：MakeHuman Community 的参数化人体网格，13,380 个顶点 / 26,756 个三角面，带 **34 个真实 morph targets** 和 **23 根骨骼蒙皮**。不是用代码拼出来的几何体，也不是低模卡通角色。

## 主角色：`HumanRealistic.glb`

| 项 | 值 |
|---|---|
| 来源 | MakeHuman Community `base.obj`（hm08 基础人体，CC0）+ 40 个 `.target` 形变文件 |
| 许可 | **CC0 1.0 Universal**（资产在 2020-09 显式释出；原始版权 Data Collection AB / Joel Palmius / Jonas Hauquier / Manuel Bastioni），可商用、可改、无需署名 |
| 生成 | `tools/build_human_glb.py`，源数据全在 `tools/makehuman_data/` |
| 网格 | 13,380 顶点 / 26,756 三角面 / 归一到 1.75 m / 面朝 +Z |
| 捏脸 | 34 个 glTF morph targets（脸宽、脸颊、年龄、颧骨、下颌、下巴长、鼻高、鼻宽、眼大小、嘴宽、肩宽、腰围、腿长、臀围、胸围、肌肉、腹部，各含负向/正向） |
| 身体 | 23 根骨骼 + 线性混合蒙皮，骨骼位置取自 MakeHuman 自带的 `joint-*` helper 立方体中心 |
| 材质 | 程序化皮肤 albedo（肤色梯度 + 多层噪声毛孔），PBR roughness 0.72 |

滑条中点 = 中性，向左/向右分别驱动负向/正向 morph，运行时由 Godot
`MeshInstance3D.set_blend_shape_value(index, weight)` 做**真实顶点位移插值**。
头发壳与眼球是挂在 `head` 骨骼上的可拆配件（MakeHuman 系统资产里 hair / eyes proxy 的极简替身），主体网格没有被替换。

### 借鉴了谁

- **MakeHuman**：参数化人体网格与 `.target` 稀疏位移格式（`vertexIndex dx dy dz`），以及 joint cube 作为关节中心。只使用其 CC0 图形资产与公开数据格式，不包含其程序代码。
- **Godot 官方论坛的 blend shape 滑条示例**：`set_blend_shape_value(索引, 值)` 的用法。
- **glTF 2.0 规范**：morph targets / skins / inverseBindMatrices 打包方式。
- **开源捏人器思路**（MPFB / MakeHuman + Godot 的社区实践）：一个参数配两个形态目标（slim/heavy），运行时线性插值，从女性到男性连续可调——本项目把这套思路用在全部 17 个滑条上。
- 查过但**没有采用** three.js 的 `facecap.glb`（写实扫描人脸 + 52 个 ARKit blendshapes）：该文件使用 `EXT_meshopt_compression` + `KHR_texture_basisu`（KTX2），Godot 4.3 的 glTF 导入器无法直接解，且贴图为 KTX2；本版改用 CC0 的 MakeHuman 顶点级 morph，许可更干净、CI 可离线复现。ARKit 52 通道作为 M2 换 MetaHuman / CC5 角色时的映射参考保留。

## 其他模型（可切换的演示资产）

| 文件 | 内容 | 骨骼 / 动画 | 来源 | 许可 |
|---|---|---|---|---|
| `Soldier.glb` | 军装人形 | 49 骨骼；`Idle/Walk/Run/TPose` | three.js examples（原 Mixamo Vanguard） | 原型演示用；正式商用请替换，勿单独转售 |
| `CesiumMan.glb` | 西装人形 | 19 骨骼；1 段动画 | Khronos glTF-Sample-Models | CC BY 4.0，需署名 |
| `Fox.glb` | 场景里循环跑动的狐狸 | 24 骨骼；`Survey/Walk/Run` | Khronos glTF-Sample-Models | CC BY 4.0，需署名 |

## 复现

```bash
python3 tools/build_human_glb.py   # 重新生成 HumanRealistic.glb + human_meta.json
```

脚本只读仓库内的 CC0 源数据，不联网、不执行下载的代码。改 `MORPH_DEFS` 可增删滑条；`skin_texture()` 可换皮肤贴图。

## 换成扫描级写实角色（M2）

正式项目建议换成 Character Creator 5 或 MetaHuman（UE 5.6 起允许用于任意引擎）导出的角色，要求：

- 带 BlendShape / morph target，且名字可映射（ARKit 52 通道或 CC5 的面部通道），才能做五官级捏脸；
- 角色控制在 4–6 万面、单套服装 3–8 千面，做 3 档 LOD；
- 全量 ASTC 贴图（皮肤 6×6、场景 8×8），关闭 Read/Write；
- 所有服装部件绑到同一套骨骼，运行时只换 Mesh 不换 Skeleton；
- 换装 UI 与服装库按国内送审标准设计（不透视、不露内衣结构）。
