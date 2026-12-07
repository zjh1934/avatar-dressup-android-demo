#!/usr/bin/env python3
"""
由 MakeHuman CC0 参数化人体资产生成带「真实 morph targets + 骨架蒙皮」的 glTF/GLB。

借鉴来源（不复制其程序代码，只使用 CC0 图形资产与公开数据格式）：
  - MakeHuman Community 的 base.obj（19,158 顶点人体网格，CC0，2020-09 显式释出）
  - MakeHuman 的 .target 稀疏顶点位移格式（每行: vertexIndex dx dy dz）
  - MakeHuman 的 joint-* helper 立方体中心作为骨骼关节位置
  - glTF 2.0 规范的 morph targets / skins / inverseBindMatrices
  - Godot 4 的 MeshInstance3D.set_blend_shape_value 捏脸用法（官方论坛公开示例）

输出: assets/models/HumanRealistic.glb + assets/models/human_meta.json
含 23 身体骨骼 + 14 脸部细分骨骼（捏脸用），34 个 morph targets。
用法: python3 tools/build_human_glb.py
"""

import io
import json
import math
import os
import struct
import glob
from collections import defaultdict

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DATA = os.path.join(HERE, "makehuman_data")
OUT = os.path.join(ROOT, "assets", "models", "HumanRealistic.glb")
META = os.path.join(ROOT, "assets", "models", "human_meta.json")

# ------------------------------------------------------------------ OBJ
def parse_obj(path):
    V, cur, faces = [], None, []
    for line in open(path, encoding="utf-8", errors="replace"):
        if line.startswith("v "):
            V.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("g "):
            cur = line[2:].strip()
        elif line.startswith("f ") and cur == "body":
            faces.append([int(tok.split("/")[0]) - 1 for tok in line.split()[1:]])
    V = np.asarray(V, dtype=np.float64)
    # 只保留 body 面引用的顶点（MakeHuman 的 body 是前 13,380 个顶点）
    body_idx = sorted({i for f in faces for i in f})
    assert max(body_idx) < 13380, "body 顶点索引超出预期"
    tris = []
    for f in faces:
        if len(f) == 4:
            tris += [(f[0], f[1], f[2]), (f[0], f[2], f[3])]
        elif len(f) == 3:
            tris.append(tuple(f))
    return V, np.asarray(tris, dtype=np.uint32), body_idx


def normalize(V):
    """MakeHuman 内部单位 -> 米，站姿脚底 y=0，头顶 y≈1.75，面朝 +Z。"""
    ymin, ymax = V[:, 1].min(), V[:, 1].max()
    s = 1.75 / (ymax - ymin)
    M = V.copy()
    M[:, 0] *= s
    M[:, 1] = (M[:, 1] - ymin) * s
    M[:, 2] *= s
    return M, s, ymin


def compute_normals(P, tris):
    N = np.zeros_like(P)
    a, b, c = P[tris[:, 0]], P[tris[:, 1]], P[tris[:, 2]]
    n = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(N, tris[:, k], n)
    L = np.linalg.norm(N, axis=1)
    L[L < 1e-9] = 1.0
    return (N / L[:, None]).astype(np.float32)


def cylinder_uv(P):
    """圆柱展开 UV，与 tools/build_atlas.py 的贴身服装图严格对齐。

    u = 0.5 + atan2(z, x)/2π   正面(+Z)=0.75  背面(-Z)=0.25  右侧=0.5  左侧=0/1
    v = 1 - y/1.75             头顶=0  脚底=1（glTF/PNG 均以左上为原点）
    这样一张画着「头发/上衣/裤子/鞋」的竖版图贴上去就是穿好衣服的人，
    不再需要把 BoxMesh 扣在人体外面。
    """
    u = 0.5 + np.arctan2(P[:, 2], P[:, 0]) / (2 * math.pi)
    v = 1.0 - np.clip(P[:, 1] / 1.75, 0.0, 1.0)
    return np.stack([u, v], axis=1).astype(np.float32)


# ------------------------------------------------------------------ morph targets
# (GLB morph 名, 组成 target 文件, 期望最大位移(米), 分类, 中文标签, 方向)
MORPH_DEFS = [
    ("face_width_narrow", ["head__head-scale-horiz-decr.target"], .010, "face", "脸宽", -1),
    ("face_width_wide",   ["head__head-scale-horiz-incr.target"], .010, "face", "脸宽", +1),
    ("face_fat_thin",     ["head__head-fat-decr.target"],         .009, "face", "脸颊", -1),
    ("face_fat_full",     ["head__head-fat-incr.target"],         .009, "face", "脸颊", +1),
    ("face_age_young",    ["head__head-age-decr.target"],         .008, "face", "年龄感", -1),
    ("face_age_old",      ["head__head-age-incr.target"],         .008, "face", "年龄感", +1),
    ("cheek_low",         ["cheek__l-cheek-bones-decr.target", "cheek__r-cheek-bones-decr.target"], .008, "face", "颧骨", -1),
    ("cheek_high",        ["cheek__l-cheek-bones-incr.target", "cheek__r-cheek-bones-incr.target"], .008, "face", "颧骨", +1),
    ("chin_narrow",       ["chin__chin-bones-decr.target"],       .008, "face", "下颌", -1),
    ("chin_wide",         ["chin__chin-bones-incr.target"],       .008, "face", "下颌", +1),
    ("chin_short",        ["chin__chin-height-decr.target"],      .008, "face", "下巴长", -1),
    ("chin_long",         ["chin__chin-height-incr.target"],      .008, "face", "下巴长", +1),
    ("nose_short",        ["nose__nose-scale-vert-decr.target"],  .009, "face", "鼻高", -1),
    ("nose_long",         ["nose__nose-scale-vert-incr.target"],  .009, "face", "鼻高", +1),
    ("nose_thin",         ["nose__nose-width1-decr.target"],      .008, "face", "鼻宽", -1),
    ("nose_wide",         ["nose__nose-width1-incr.target"],      .008, "face", "鼻宽", +1),
    ("eye_small",         ["eyes__l-eye-scale-decr.target", "eyes__r-eye-scale-decr.target"], .006, "face", "眼大小", -1),
    ("eye_large",         ["eyes__l-eye-scale-incr.target", "eyes__r-eye-scale-incr.target"], .006, "face", "眼大小", +1),
    ("mouth_narrow",      ["mouth__mouth-scale-horiz-decr.target"], .007, "face", "嘴宽", -1),
    ("mouth_wide",        ["mouth__mouth-scale-horiz-incr.target"], .007, "face", "嘴宽", +1),
    ("shoulder_narrow",   ["measure__measure-shoulder-dist-decr.target"], .022, "body", "肩宽", -1),
    ("shoulder_wide",     ["measure__measure-shoulder-dist-incr.target"], .022, "body", "肩宽", +1),
    ("waist_thin",        ["measure__measure-waist-circ-decr.target"],    .026, "body", "腰围", -1),
    ("waist_thick",       ["measure__measure-waist-circ-incr.target"],    .026, "body", "腰围", +1),
    ("leg_short",         ["measure__measure-upperleg-height-decr.target", "measure__measure-lowerleg-height-decr.target"], .040, "body", "腿长", -1),
    ("leg_long",          ["measure__measure-upperleg-height-incr.target", "measure__measure-lowerleg-height-incr.target"], .040, "body", "腿长", +1),
    ("hip_narrow",        ["measure__measure-hips-circ-decr.target"], .022, "body", "臀围", -1),
    ("hip_wide",          ["measure__measure-hips-circ-incr.target"], .022, "body", "臀围", +1),
    ("bust_small",        ["measure__measure-bust-circ-decr.target"], .020, "body", "胸围", -1),
    ("bust_large",        ["measure__measure-bust-circ-incr.target"], .020, "body", "胸围", +1),
    ("muscle_low",        ["torso__torso-muscle-pectoral-decr.target"], .018, "body", "肌肉", -1),
    ("muscle_high",       ["torso__torso-muscle-pectoral-incr.target"], .018, "body", "肌肉", +1),
    ("belly_flat",        ["stomach__stomach-tone-decr.target"], .018, "body", "腹部", -1),
    ("belly_round",       ["stomach__stomach-tone-incr.target"], .018, "body", "腹部", +1),
]


def read_target(name, n, s):
    """MakeHuman .target -> 前 n 个 body 顶点的位移（米）。"""
    p = os.path.join(DATA, "targets", name)
    d = np.zeros((n, 3), dtype=np.float64)
    for line in open(p, encoding="utf-8", errors="replace"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) < 4:
            continue
        i = int(parts[0])
        if 0 <= i < n:
            d[i] += [float(x) * s for x in parts[1:4]]
    return d


def build_morphs(n, s):
    names, deltas, ui = [], [], []
    for spec in MORPH_DEFS:
        nm, files, peak, cat, label, direction = spec
        acc = np.zeros((n, 3), dtype=np.float64)
        for f in files:
            acc += read_target(f, n, s)
        cur = float(np.linalg.norm(acc, axis=1).max())
        if cur < 1e-9:
            raise RuntimeError("空的 morph: " + nm)
        gain = min(peak / cur, 80.0)
        names.append(nm)
        deltas.append((acc * gain).astype(np.float32))
        ui.append({"morph": nm, "label": label, "category": cat, "direction": direction})

    # 注：MakeHuman 的 macrodetails/universal-* 是空模板（只有 basemesh hm08
    # 声明，没有数据行），真实形变由上面的 detail target 承担，故不纳入。
    return names, deltas, ui


# ------------------------------------------------------------------ 骨架
JOINTS = [
    ("pelvis",      "joint-pelvis",       None),
    ("spine4",      "joint-spine-4",      "pelvis"),
    ("spine3",      "joint-spine-3",      "spine4"),
    ("spine2",      "joint-spine-2",      "spine3"),
    ("spine1",      "joint-spine-1",      "spine2"),
    ("neck",        "joint-neck",         "spine1"),
    ("head",        "joint-head",         "neck"),
    ("l_clavicle",  "joint-l-clavicle",   "spine1"),
    ("l_shoulder",  "joint-l-shoulder",   "l_clavicle"),
    ("l_elbow",     "joint-l-elbow",      "l_shoulder"),
    ("l_hand",      "joint-l-hand",       "l_elbow"),
    ("r_clavicle",  "joint-r-clavicle",   "spine1"),
    ("r_shoulder",  "joint-r-shoulder",   "r_clavicle"),
    ("r_elbow",     "joint-r-elbow",      "r_shoulder"),
    ("r_hand",      "joint-r-hand",       "r_elbow"),
    ("l_upperleg",  "joint-l-upper-leg",  "pelvis"),
    ("l_knee",      "joint-l-knee",       "l_upperleg"),
    ("l_ankle",     "joint-l-ankle",      "l_knee"),
    ("l_foot",      "joint-l-foot-1",     "l_ankle"),
    ("r_upperleg",  "joint-r-upper-leg",  "pelvis"),
    ("r_knee",      "joint-r-knee",       "r_upperleg"),
    ("r_ankle",     "joint-r-ankle",      "r_knee"),
    ("r_foot",      "joint-r-foot-1",     "r_ankle"),
]

# 脸部细分骨骼：没有 MakeHuman helper 立方体，按归一化后头部实测空间坐标硬编码。
# 借鉴 knead_proj/BonesControl.cs（骨骼调脸型）与 angelica-wardrobe/face_morph.py
# 的 BoneInit.cfg 左/中/右镜像体系；这里取 14 根覆盖上庭/中庭/下庭。
# 坐标单位米，面朝 +Z，头顶 y≈1.75。
FACE_JOINTS = [
    ("forehead",    "head", (0.000, 1.700, 0.110)),
    ("brow_l",      "head", (0.035, 1.655, 0.140)),
    ("brow_r",      "head", (-0.035, 1.655, 0.140)),
    ("eye_l",       "head", (0.035, 1.625, 0.145)),
    ("eye_r",       "head", (-0.035, 1.625, 0.145)),
    ("nose_bridge", "head", (0.000, 1.615, 0.170)),
    ("nose_tip",    "head", (0.000, 1.575, 0.174)),
    ("cheek_l",     "head", (0.055, 1.585, 0.125)),
    ("cheek_r",     "head", (-0.055, 1.585, 0.125)),
    ("jaw",         "head", (0.000, 1.525, 0.100)),
    ("mouth",       "head", (0.000, 1.548, 0.160)),
    ("chin",        "head", (0.000, 1.505, 0.120)),
    ("ear_l",       "head", (0.088, 1.600, 0.000)),
    ("ear_r",       "head", (-0.088, 1.600, 0.000)),
]

FACE_BONE_NAMES = [x[0] for x in FACE_JOINTS]


def joint_centers(V):
    cur, gverts = None, defaultdict(set)
    for line in open(os.path.join(DATA, "base.obj"), encoding="utf-8", errors="replace"):
        if line.startswith("g "):
            cur = line[2:].strip()
        elif line.startswith("f ") and cur and cur.startswith("joint-"):
            for tok in line.split()[1:]:
                gverts[cur].add(int(tok.split("/")[0]) - 1)
    return {k: V[list(v)].mean(0) for k, v in gverts.items()}


def build_skeleton(V, s, ymin):
    C = joint_centers(V)
    W = {}
    for nm, src, _ in JOINTS:
        p = C[src].copy()
        W[nm] = np.array([p[0] * s, (p[1] - ymin) * s, p[2] * s], dtype=np.float64)
    parent = {nm: par for nm, _, par in JOINTS}
    for nm, par, xyz in FACE_JOINTS:
        W[nm] = np.array(xyz, dtype=np.float64)
        parent[nm] = par
    return W, parent


def segment_dist(P, a, b):
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
    proj = a + t[:, None] * ab
    return np.linalg.norm(P - proj, axis=1), t


def build_weights(P, W, parent):
    """按关节线段距离 + 部位掩码，给每个顶点分配最多 4 根骨骼。"""
    names = list(W.keys())
    n = len(P)
    D = np.full((n, len(names)), 1e6, dtype=np.float64)
    for j, nm in enumerate(names):
        a = W[nm]
        children = [c for c, p in parent.items() if p == nm]
        if children:
            b = W[children[0]]
        else:
            par = parent.get(nm)
            b = a + (a - W[par]) * 0.45 if par else a + np.array([0.0, 0.08, 0.0])
        dist, _ = segment_dist(P, a, b)
        D[:, j] = dist

    # 部位掩码：避免左臂顶点被右腿骨骼吸走
    leg = np.array([i for i, nm in enumerate(names) if any(k in nm for k in ("upperleg", "knee", "ankle", "foot"))])
    arm = np.array([i for i, nm in enumerate(names) if any(k in nm for k in ("clavicle", "shoulder", "elbow", "hand"))])
    head = np.array([i for i, nm in enumerate(names) if nm in ("head", "neck")])
    torso = np.array([i for i, nm in enumerate(names) if nm.startswith("spine") or nm == "pelvis"])

    y = P[:, 1]
    x = P[:, 0]
    mask_leg = (y < 0.98) & (np.abs(x) > 0.055)
    mask_arm = (y > 0.95) & (y < 1.52) & (np.abs(x) > 0.13)
    mask_head = y > 1.47

    for j in leg:
        D[~mask_leg, j] += 0.55
    for j in arm:
        D[~mask_arm, j] += 0.55
    for j in head:
        D[~mask_head, j] += 0.45
    for j in torso:
        D[mask_leg, j] += 0.18
        D[mask_arm, j] += 0.18

    order = np.argsort(D, axis=1)[:, :4]
    J = np.zeros((n, 4), dtype=np.uint16)
    Wt = np.zeros((n, 4), dtype=np.float32)
    for i in range(n):
        ids = order[i]
        d = D[i, ids]
        w = 1.0 / (d * d + 0.0008)
        # 距离过远的骨骼直接剔除
        w[d > 0.42] = 0.0
        if w.sum() < 1e-8:
            w[:] = 0.0
            w[0] = 1.0
        w /= w.sum()
        J[i] = ids
        Wt[i] = w
    return J, Wt, names


def apply_face_weights(P, J, Wt, W, names):
    """把脸正面区域的顶点权重改派给 14 根脸部骨骼。

    只动 y>1.50 且 z>0.02 的正面面部顶点；后脑/脖子/身体权重原样保留，
    所以 23 根身体骨骼的走跑动画完全不受影响，morph targets 也照样生效。
    借鉴 knead_proj：蒙皮动画用的骨骼与程序捏脸用的骨骼必须分开，
    后者不能再被 Animation 改动。
    """
    face_names = FACE_BONE_NAMES + ["head"]
    face_ids = [names.index(n) for n in face_names if n in names]
    centers = np.array([W[n] for n in face_names if n in names], dtype=np.float64)
    mask = (P[:, 1] > 1.50) & (P[:, 2] > 0.02)
    idx = np.where(mask)[0]
    for i in idx:
        d = np.linalg.norm(centers - P[i].astype(np.float64), axis=1)
        order = np.argsort(d)[:4]
        w = 1.0 / (d[order] ** 2 + 0.00035)
        w /= w.sum()
        J[i] = [face_ids[k] for k in order] + [0] * (4 - len(order))
        Wt[i] = list(w) + [0.0] * (4 - len(order))
    print("  脸部骨骼重分配顶点:", len(idx))
    return J, Wt


# ------------------------------------------------------------------ 皮肤贴图
def skin_texture(seed=20261204):
    rng = np.random.default_rng(seed)
    w = h = 512
    yy, xx = np.mgrid[0:h, 0:w]
    # 低频色斑 + 中频毛孔 + 高频颗粒
    def noise(scale, amp):
        gh, gw = max(2, h // scale), max(2, w // scale)
        a = rng.random((gh, gw)).astype(np.float32)
        im = Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
        return (np.asarray(im, dtype=np.float32) / 255.0 - 0.5) * amp
    base = np.array([214, 166, 138], dtype=np.float32)
    img = np.zeros((h, w, 3), dtype=np.float32) + base
    img += noise(64, 26)[..., None]
    img += noise(16, 12)[..., None]
    img += rng.normal(0, 3.2, (h, w, 1)).astype(np.float32)
    # 轻微垂直渐变（躯干比四肢更暖）
    img += ((yy / h - 0.5) * 8)[..., None] * np.array([1.0, .55, .35])
    img = np.clip(img, 0, 255).astype(np.uint8)
    buf = io.BytesIO()
    Image.fromarray(img).save(buf, format="PNG", optimize=True)
    return buf.getvalue()


# ------------------------------------------------------------------ GLB 打包
class GLB:
    def __init__(self):
        self.buf = bytearray()
        self.views = []
        self.accessors = []
        self.doc = {
            "asset": {"version": "2.0", "generator": "Yuanbao MakeHuman-CC0 morph/skin builder"},
            "scene": 0, "scenes": [{"nodes": []}],
            "nodes": [], "meshes": [], "materials": [], "textures": [],
            "images": [], "samplers": [], "skins": [],
            "buffers": [{"byteLength": 0}], "bufferViews": [], "accessors": [],
        }

    def add(self, arr, target=None):
        raw = np.ascontiguousarray(arr).tobytes()
        while len(self.buf) % 4:
            self.buf.append(0)
        off = len(self.buf)
        self.buf += raw
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target is not None:
            v["target"] = target
        self.views.append(v)
        return len(self.views) - 1

    def accessor(self, arr, comp, atype, count, target=None, minmax=False):
        v = self.add(arr, target)
        a = {"bufferView": v, "byteOffset": 0, "componentType": comp,
             "count": count, "type": atype}
        if minmax:
            a["min"] = np.asarray(arr).reshape(count, -1).min(0).tolist()
            a["max"] = np.asarray(arr).reshape(count, -1).max(0).tolist()
        self.accessors.append(a)
        return len(self.accessors) - 1

    def save(self, path):
        self.doc["bufferViews"] = self.views
        self.doc["accessors"] = self.accessors
        self.doc["buffers"][0]["byteLength"] = len(self.buf)
        while len(self.buf) % 4:
            self.buf.append(0)
        j = json.dumps(self.doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        while len(j) % 4:
            j += b" "
        total = 12 + 8 + len(j) + 8 + len(self.buf)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total))
            f.write(struct.pack("<II", len(j), 0x4E4F534A)); f.write(j)
            f.write(struct.pack("<II", len(self.buf), 0x004E4942)); f.write(self.buf)
        return total


FLOAT, USHORT, UINT, UBYTE = 5126, 5123, 5125, 5121
ARRAY_BUFFER, ELEMENT_ARRAY_BUFFER = 34962, 34963


def main():
    V, tris, body_idx = parse_obj(os.path.join(DATA, "base.obj"))
    M, s, ymin = normalize(V)
    P = M[:13380].astype(np.float32)          # body 顶点，索引与 target 对齐
    N = compute_normals(P, tris)
    UV = cylinder_uv(P)
    print(f"body 顶点 {len(P)}  三角面 {len(tris)}  缩放 {s:.6f}")

    morph_names, morph_deltas, morph_ui = build_morphs(len(P), s)
    print("morph targets:", len(morph_names))

    W, parent = build_skeleton(V, s, ymin)
    J, Wt, bone_names = build_weights(P, W, parent)
    J, Wt = apply_face_weights(P, J, Wt, W, bone_names)
    print("bones:", len(bone_names), "权重和:", float(Wt.sum(1).min()), "~", float(Wt.sum(1).max()))

    g = GLB()
    pos_acc = g.accessor(P, FLOAT, "VEC3", len(P), ARRAY_BUFFER, minmax=True)
    nor_acc = g.accessor(N, FLOAT, "VEC3", len(P), ARRAY_BUFFER)
    uv_acc = g.accessor(UV, FLOAT, "VEC2", len(P), ARRAY_BUFFER)
    idx = tris.astype(np.uint32).ravel()
    idx_acc = g.accessor(idx, UINT, "SCALAR", len(idx), ELEMENT_ARRAY_BUFFER)
    joint_acc = g.accessor(J, USHORT, "VEC4", len(P), ARRAY_BUFFER)
    weight_acc = g.accessor(Wt, FLOAT, "VEC4", len(P), ARRAY_BUFFER)

    targets = []
    for d in morph_deltas:
        a = g.accessor(d, FLOAT, "VEC3", len(P), ARRAY_BUFFER)
        targets.append({"POSITION": a})

    # 皮肤贴图
    png = skin_texture()
    png_view = g.add(np.frombuffer(png, dtype=np.uint8))
    g.doc["images"].append({"bufferView": png_view, "mimeType": "image/png", "name": "skin_albedo"})
    g.doc["samplers"].append({"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497})
    g.doc["textures"].append({"sampler": 0, "source": 0})
    g.doc["materials"].append({
        "name": "human_skin",
        "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0},
            "baseColorFactor": [1, 1, 1, 1],
            "metallicFactor": 0.0, "roughnessFactor": 0.72,
        },
        "doubleSided": False,
    })

    # inverseBindMatrices（只有平移，列主序）
    IBM = []
    for nm in bone_names:
        x, y, z = W[nm]
        IBM.append([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1])
    ibm_acc = g.accessor(np.asarray(IBM, dtype=np.float32).ravel(), FLOAT, "MAT4", len(IBM))

    # 节点：mesh + 骨架层级
    mesh_node = len(g.doc["nodes"])
    g.doc["nodes"].append({"name": "HumanRealistic", "mesh": 0, "skin": 0})
    joint_nodes = {}
    for nm in bone_names:
        par = parent.get(nm)
        rel = W[nm] - (W[par] if par else np.zeros(3))
        joint_nodes[nm] = len(g.doc["nodes"])
        g.doc["nodes"].append({
            "name": nm,
            "translation": [float(v) for v in rel],
            "children": [],
        })
    for nm in bone_names:
        par = parent.get(nm)
        if par:
            g.doc["nodes"][joint_nodes[par]]["children"].append(joint_nodes[nm])
    for nm in bone_names:
        if not g.doc["nodes"][joint_nodes[nm]]["children"]:
            del g.doc["nodes"][joint_nodes[nm]]["children"]

    g.doc["skins"].append({
        "joints": [joint_nodes[nm] for nm in bone_names],
        "inverseBindMatrices": ibm_acc,
        "skeleton": joint_nodes["pelvis"],
    })
    g.doc["meshes"].append({
        "name": "HumanRealistic",
        "extras": {"targetNames": morph_names},
        "primitives": [{
            "attributes": {"POSITION": pos_acc, "NORMAL": nor_acc,
                           "TEXCOORD_0": uv_acc, "JOINTS_0": joint_acc,
                           "WEIGHTS_0": weight_acc},
            "indices": idx_acc, "material": 0, "mode": 4,
            "targets": targets,
        }],
    })
    g.doc["scenes"][0]["nodes"] = [mesh_node, joint_nodes["pelvis"]]

    total = g.save(OUT)
    meta = {
        "source": "MakeHuman Community CC0 (base.obj + 42 shape targets)",
        "license": "CC0 1.0 Universal",
        "vertices": int(len(P)), "triangles": int(len(tris)),
        "height_m": 1.75,
        "blend_shapes": morph_names,
        "blend_shape_ui": morph_ui,
        "bones": bone_names,
        "face_bones": FACE_BONE_NAMES,
        "bone_parent": parent,
        "glb_bytes": total,
    }
    with open(META, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=2)
    print("写出", OUT, total, "bytes")
    print("写出", META)


if __name__ == "__main__":
    main()
