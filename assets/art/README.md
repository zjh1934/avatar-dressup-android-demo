# 美术资源来源与许可（v0.8.0）

这一版把「代码画的色块 + 小照片脸」整套换掉了。三条来源全部实际落地，不是列清单。

## A. 生图工具（10 张，同一套视觉语言）

统一 prompt 体系：3:4 / 16:9，写实摄影级，都市黄昏，暖橙侧逆光 + 冷蓝环境光，低饱和高级灰调。
先出一张女性定妆母版，再用它作图生图基准生成另外 8 张（换人 / 换装），因此 9 张角色图的构图、背景、光影、色调一致。

| 用途 | 文件 |
|---|---|
| 9 张角色定妆照 | `tools/../art_new/*.png`（生成源，见 `tools/build_art_v2.py` 的 `SETS` 映射） |
| 黄昏城市背景板 | `art_new/city.png` → `assets/world/city_backdrop.jpg` |
| 8 张卡面 | `tools/art_v2/card_*.jpg` → `tools/card_source/*.jpg` → `assets/cards/*.png`（PNG 内嵌角色数据） |

生成图右下角的水印由 `remove_watermark()`（OpenCV inpaint）去掉。

## B. 网上 CC0 贴图（27 张，可商用免署名）

来源：`zuujis-cc0/polyhaven-textures-*` 镜像仓库，原始资源来自 **Poly Haven**，以 **CC0（公有领域）** 发布；镜像仓库自带 `LICENSE` 与 `MANIFEST.tsv`。
实际下载走 `raw.githubusercontent.com` 与 `cdn.jsdelivr.net`（沙盒里直连 `dl.polyhaven.org` / `ambientcg.com` 返回 403）。

| 类别 | 用到的材质 |
|---|---|
| 布料 / 皮革 | `denim_fabric`、`denim_fabric_04`、`cotton_jersey`、`caban`、`crepe_satin`、`floral_jacquard`、`curly_teddy_natural`、`gingham_check`、`brown_leather(nor)` 等 |
| 地面 | `asphalt_01`、`clean_asphalt`、`road_damaged`、`worn_asphalt`、`brick_pavement`、`concrete_floor_02` |
| 建筑 | `brick_wall_04`、`brick_wall_10`、`concrete_wall_008` |

下载缓存：`art_new/cc0/*.jpg`（1K JPG，albedo + normal + roughness）。全部经过统一 LUT 调色后才进包。

## C. 代码画

`tools/build_art_v2.py`：
- `lut()`：暗部偏冷蓝、亮部偏暖橙、降饱和、细胶片颗粒 —— **所有**照片 / CC0 / 结构线都过这一层，消除拼贴感
- `soft_light()`：把 CC0 织纹叠回实拍衣服，补回拉伸损失的高频细节
- `draw_garment()`：领口 V、门襟、纽扣、口袋、裤缝的轻量结构线（无横贯色带）
- `remove_watermark()` / `person_mask()`：OpenCV inpaint 去角标、grabCut + 最大连通域抠人
- 羽化融合、段间过渡、暗角

## 产物与自查

- `assets/art/atlas_*.bin`：8 张 1024² 贴身服装 atlas（原样 PNG 字节，换扩展名以避开 Godot 导入）
- `assets/world/*.jpg`：城市背景板 + CC0 地面/立面
- `tools/art_v2/preview_atlas.png`、`preview_world.png`、`美术打磨对照.png`：**自己看过**的自查拼版

## 重新生成

```bash
python3 tools/build_art_v2.py      # 需要 art_new/ 下的生成图与 CC0 缓存
python3 tools/build_cards.py       # 用新卡面底图重建 8 张 PNG 数据卡
```

## 仍然的边界

- 这些是 **UV 贴图与卡面**，不是写实高模。3D 人体仍是 13,380 顶点的 MakeHuman 参数化网格；写实高模 / 布料物理 / 扫描级建筑仍需自有或授权资产（MetaHuman、CC5、Fab Megascans）。
- 抠图在少数图的手臂边缘仍有浅色残影；`美术打磨对照.png` 里能看到，没有藏。
- 生成图来自 AI 生图工具；CC0 贴图可商用免署名；两者都可用于本项目。

## v0.9.0：圆柱 UV 对齐（重要）

`build_human_glb.py::cylinder_uv` 定义 `u = 0.5 + atan2(z,x)/2π`：正面(+Z)=0.75 → atlas `x=768`，背面=0.25 → `x=256`。**整张竖版人像不能居中铺进 atlas**，否则人像卷到背面，正面看不到衣服（v0.8.0 的 bug）。

现在 `build_atlas()` 按四条 UV 横带生成，每条都是绕身一圈的 1024 宽横条，正面特写窗口固定 x=600–936。头部带的正面脸落 x=711–825 / y=12–158，与妆容五部位矩形对齐。`tools/verify_outfit.py` 会校验 8 套正面窗口两两像素差，防止再次出现「换上看不出来」。
