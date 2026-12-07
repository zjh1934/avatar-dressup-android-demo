#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""给 HumanRealistic.glb 追加 8 段骨骼动画，让"人真的能动"。

背景
----
AnatomyForge 里那具 `human-base.glb` 是 Mesh2Motion 的 CC0 人体网格，
66 骨骼、UE4 Mannequin 命名、带蒙皮带 UV —— 但它 **0 动画、0 morph**，
7399 顶点低模 mannequin，直接拿来当主角只会更差。
真正值钱的是它那套骨架标准：Mesh2Motion 仓库里有 250 个 CC0 人形动画
（idle / walk / run / jump / dance ...）全部是同一套 66 骨骼命名。

本脚本不重做骨架（重做会毁掉现有 34 morph / 14 脸骨 / 圆柱 UV / 已调好的蒙皮），
而是按现有 37 骨骼的 rest pose，**程序化生成** 8 段局部旋转动画写进同一个 GLB：
  Idle / Walk / Run / Sprint / Jump / Dance_Simple / Dance_BodyRoll / Dance_Charleston
Godot 导入 GLB 会自动建成 AnimationPlayer 的 clip；main.gd 里已有
_pick_anim("Idle"/"Walk"/"Run") 的播放逻辑，所以 Idle/Walk/Run 一写进去就能跑。

为什么程序化而不直接搬 Mesh2Motion 的 CC0 clip
----------------------------------------------
那些 GLB 用了 EXT_meshopt_compression 且 **只带压缩流、不带 fallback 字节**，
运行时必须自带 meshopt 解码器；而且目标网格是 T-pose，我们的是手臂下垂，
rest 朝向不同，硬套局部四元数会歪。程序化动画按我们自己的 rest 设计，
零依赖、零许可风险、每帧可自查。
`tools/rig_map.json` 保留了 66 骨骼 ↔ 当前骨架的映射表，
将来要接真 CC0 动捕 clip 时按那张表做四元数重定向即可。

用法: python3 tools/build_human_anims.py
"""
import json, struct, os, math
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BASE = os.path.join(HERE, "human_base", "HumanRealistic.glb")   # 无动画的干净基底（不进 APK）
GLB = os.path.join(ROOT, "assets", "models", "HumanRealistic.glb")
META = os.path.join(ROOT, "assets", "models", "human_meta.json")

FPS = 30.0

# ---------------------------------------------------------------- 四元数工具
def qaxis(x, y, z, a):
    """绕任意轴旋转 a 弧度，返回 (x,y,z,w)。"""
    n = math.sqrt(x*x + y*y + z*z)
    if n < 1e-9: return (0.0, 0.0, 0.0, 1.0)
    s = math.sin(a / 2.0) / n
    return (x*s, y*s, z*s, math.cos(a / 2.0))

def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return (aw*bx + ax*bw + ay*bz - az*by,
            aw*by - ax*bz + ay*bw + az*bx,
            aw*bz + ax*by - ay*bx + az*bw,
            aw*bw - ax*bx - ay*by - az*bz)

def qx(a): return qaxis(1, 0, 0, a)
def qy(a): return qaxis(0, 1, 0, a)
def qz(a): return qaxis(0, 0, 1, a)
IDENT = (0.0, 0.0, 0.0, 1.0)

def qnorm(q):
    n = math.sqrt(sum(v*v for v in q))
    return tuple(v/n for v in q) if n > 1e-9 else IDENT

# ---------------------------------------------------------------- 动画曲线
def base_pose():
    """静止姿态：所有骨骼单位四元数。"""
    return {}

def compose(p, spine_q=IDENT, head_q=IDENT):
    """把躯干/头的旋转叠加进姿态字典。"""
    p = dict(p)
    for nm in ("spine4", "spine3", "spine2", "spine1"):
        p[nm] = qmul(spine_q, p.get(nm, IDENT))
    p["neck"] = qmul(qmul(qx(-0.04), head_q), p.get("neck", IDENT))
    p["head"] = qmul(head_q, p.get("head", IDENT))
    return p

def locomotion(t, period, stride, arm, knee, bounce, lean, twist, elbow=0.30,
               arm_lift=0.10, phase=0.0):
    """走 / 跑 / 冲刺共用：相位驱动四肢 + 躯干起伏 + 重心侧移。"""
    w = 2.0 * math.pi * t / period + phase
    s = math.sin(w)
    c = math.cos(w)
    p = {}
    # 腿：左右反相
    p["l_upperleg"] = qx(stride * s)
    p["r_upperleg"] = qx(-stride * s)
    # 膝盖：只在后摆相弯曲（抬腿）
    p["l_knee"] = qx(-knee * max(0.0, -s))
    p["r_knee"] = qx(-knee * max(0.0, s))
    # 脚踝：落地时略勾
    p["l_ankle"] = qx(0.14 * s)
    p["r_ankle"] = qx(-0.14 * s)
    p["l_foot"] = qx(-0.10 * max(0.0, s))
    p["r_foot"] = qx(-0.10 * max(0.0, -s))
    # 手臂：与腿反相；右臂为 +X 侧，绕 Z 正角度向外抬
    p["l_shoulder"] = qmul(qx(-arm * s), qz(arm_lift))
    p["r_shoulder"] = qmul(qx(arm * s), qz(-arm_lift))
    p["l_elbow"] = qx(-elbow - 0.22 * max(0.0, -s))
    p["r_elbow"] = qx(-elbow - 0.22 * max(0.0, s))
    p["l_clavicle"] = qz(0.035 * s)
    p["r_clavicle"] = qz(-0.035 * s)
    p["l_hand"] = qx(0.06 * s)
    p["r_hand"] = qx(-0.06 * s)
    # 躯干
    p["pelvis"] = qmul(qmul(qy(twist * s), qz(0.045 * s)), qx(lean))
    p = compose(p, spine_q=qmul(qx(-lean * 0.25), qy(-twist * 0.55 * s)),
                head_q=qx(-lean * 0.35))
    # 根位移：只动 pelvis 的局部 translation（相对 rest 的增量）
    dy = bounce * (0.5 - 0.5 * math.cos(2.0 * w))
    dx = 0.018 * math.sin(w)
    return p, (dx, dy, 0.0)


def anim_idle(n=90):
    """3 秒待机：呼吸 + 重心微晃 + 头微动。"""
    out = []
    for i in range(n):
        t = i / FPS
        w = 2.0 * math.pi * t / 3.0
        s = math.sin(w)
        p = {}
        p["pelvis"] = qmul(qz(0.018 * s), qy(0.02 * math.sin(w * 0.5)))
        p = compose(p, spine_q=qmul(qx(0.022 * s), qy(0.015 * math.sin(w * 0.5))),
                    head_q=qmul(qy(0.05 * math.sin(w * 0.37)), qx(0.012 * s)))
        p["l_shoulder"] = qmul(qz(0.06), qx(0.02 * s))
        p["r_shoulder"] = qmul(qz(-0.06), qx(-0.02 * s))
        p["l_elbow"] = qx(-0.10)
        p["r_elbow"] = qx(-0.10)
        out.append((p, (0.0, 0.008 * (1.0 - math.cos(w)), 0.0)))
    return out

def anim_walk():     return [locomotion(i/FPS, 1.00, 0.42, 0.34, 0.55, 0.022, 0.02, 0.05, 0.26) for i in range(30)]
def anim_run():      return [locomotion(i/FPS, 0.62, 0.72, 0.66, 1.05, 0.052, 0.13, 0.10, 0.85) for i in range(19)]
def anim_sprint():   return [locomotion(i/FPS, 0.48, 0.86, 0.82, 1.25, 0.068, 0.19, 0.12, 1.00) for i in range(15)]

def anim_jump():
    """0.9 秒非循环：下蹲 → 蹬地 → 腾空 → 落地缓冲。"""
    n = 27
    out = []
    for i in range(n):
        u = i / (n - 1)
        p = {}
        if u < 0.18:            # 下蹲
            k = u / 0.18
            crouch = 0.55 * k
            lift = -0.10 * k
            arm = -0.40 * k
        elif u < 0.34:          # 蹬地
            k = (u - 0.18) / 0.16
            crouch = 0.55 * (1 - k)
            lift = -0.10 + 0.52 * k
            arm = -0.40 + 2.9 * k
        elif u < 0.74:          # 腾空抛物线
            k = (u - 0.34) / 0.40
            crouch = 0.0
            lift = 0.42 + 0.12 * math.sin(k * math.pi)
            arm = 2.5 - 0.35 * math.sin(k * math.pi)
        else:                   # 落地缓冲
            k = (u - 0.74) / 0.26
            crouch = 0.62 * math.sin(k * math.pi * 0.5)
            lift = 0.0
            arm = 2.5 * (1 - k) + 0.15 * k
        p["l_upperleg"] = qx(crouch)
        p["r_upperleg"] = qx(crouch)
        p["l_knee"] = qx(-1.25 * crouch / 0.55)
        p["r_knee"] = qx(-1.25 * crouch / 0.55)
        p["l_ankle"] = qx(0.22 * crouch)
        p["r_ankle"] = qx(0.22 * crouch)
        # 双臂侧上举成 V：右臂(+X)绕 Z 正角度，左臂镜像
        p["l_shoulder"] = qmul(qz(-arm), qx(0.15))
        p["r_shoulder"] = qmul(qz(arm), qx(0.15))
        p["l_elbow"] = qx(-0.14)
        p["r_elbow"] = qx(-0.14)
        p["pelvis"] = qx(-0.10 * crouch + 0.06)
        p = compose(p, spine_q=qx(-0.06 + 0.10 * crouch),
                    head_q=qx(-0.05 - 0.08 * crouch))
        out.append((p, (0.0, lift, 0.0)))
    return out

def anim_dance_simple():
    """4 拍简单舞：左右换重心、髋部摆、手臂交替上举。"""
    n = 60
    out = []
    for i in range(n):
        t = i / FPS
        w = 2.0 * math.pi * t / 1.0
        s = math.sin(w); c = math.cos(w)
        p = {}
        p["pelvis"] = qmul(qmul(qz(0.15 * s), qy(0.16 * s)), qx(0.02))
        p = compose(p, spine_q=qmul(qz(-0.09 * s), qy(-0.10 * s)),
                    head_q=qy(0.12 * s))
        # 手臂交替上举
        lift_l = max(0.0, s) * 1.5
        lift_r = max(0.0, -s) * 1.5
        p["l_shoulder"] = qmul(qz(-0.25 - lift_l), qx(0.20 * c))
        p["r_shoulder"] = qmul(qz(0.25 + lift_r), qx(-0.20 * c))
        p["l_elbow"] = qx(-0.35 - 0.35 * lift_l)
        p["r_elbow"] = qx(-0.35 - 0.35 * lift_r)
        p["l_upperleg"] = qx(0.16 * s)
        p["r_upperleg"] = qx(-0.16 * s)
        p["l_knee"] = qx(-0.22 - 0.18 * max(0.0, -s))
        p["r_knee"] = qx(-0.22 - 0.18 * max(0.0, s))
        out.append((p, (0.075 * s, 0.022 * (1 - math.cos(2*w)), 0.0)))
    return out

def anim_dance_bodyroll():
    """躯干波浪：spine4→spine1 相位递延，手臂随波。"""
    n = 60
    out = []
    for i in range(n):
        t = i / FPS
        w = 2.0 * math.pi * t / 2.0
        s = math.sin(w)
        p = {}
        p["pelvis"] = qmul(qz(0.10 * s), qy(0.10 * s))
        for k, nm in enumerate(("spine4", "spine3", "spine2", "spine1")):
            ph = w - k * 0.65
            p[nm] = qmul(qmul(qx(0.20 * math.sin(ph)), qz(0.13 * math.cos(ph))),
                         qy(0.09 * math.sin(ph * 0.5)))
        p["neck"] = qx(-0.06 * math.sin(w - 2.6))
        p["head"] = qy(0.14 * s)
        p["l_shoulder"] = qmul(qz(-0.55 - 0.40 * s), qx(0.30 * math.cos(w)))
        p["r_shoulder"] = qmul(qz(0.55 - 0.40 * s), qx(-0.30 * math.cos(w)))
        p["l_elbow"] = qx(-0.75 - 0.25 * s)
        p["r_elbow"] = qx(-0.75 + 0.25 * s)
        p["l_upperleg"] = qx(0.10 * s)
        p["r_upperleg"] = qx(-0.10 * s)
        p["l_knee"] = qx(-0.28)
        p["r_knee"] = qx(-0.28)
        out.append((p, (0.05 * s, 0.030 * (1 - math.cos(2*w)), 0.0)))
    return out

def anim_dance_charleston():
    """查尔斯顿：交替前踢 + 手臂交叉摆动。"""
    n = 48
    out = []
    for i in range(n):
        t = i / FPS
        w = 2.0 * math.pi * t / 0.8
        s = math.sin(w)
        p = {}
        p["pelvis"] = qmul(qz(-0.10 * s), qy(0.12 * s))
        kick_l, kick_r = max(0.0, s), max(0.0, -s)
        p["l_upperleg"] = qx(0.75 * kick_l - 0.10)
        p["r_upperleg"] = qx(0.75 * kick_r - 0.10)
        p["l_knee"] = qx(-0.95 * kick_l - 0.18)
        p["r_knee"] = qx(-0.95 * kick_r - 0.18)
        p["l_ankle"] = qx(0.20 * kick_l)
        p["r_ankle"] = qx(0.20 * kick_r)
        # 手臂交叉：右臂往左摆，左臂往右摆
        p["l_shoulder"] = qmul(qx(-0.55 * s), qz(0.45))
        p["r_shoulder"] = qmul(qx(0.55 * s), qz(-0.45))
        p["l_elbow"] = qx(-0.60)
        p["r_elbow"] = qx(-0.60)
        p = compose(p, spine_q=qmul(qx(-0.06), qy(-0.08 * s)),
                    head_q=qy(-0.10 * s))
        out.append((p, (0.045 * s, 0.035 * (1 - math.cos(2*w)), 0.0)))
    return out


CLIPS = [
    ("Idle",              anim_idle(),           True),
    ("Walk",              anim_walk(),           True),
    ("Run",               anim_run(),            True),
    ("Sprint",            anim_sprint(),         True),
    ("Jump",              anim_jump(),           False),
    ("Dance_Simple",      anim_dance_simple(),   True),
    ("Dance_BodyRoll",    anim_dance_bodyroll(), True),
    ("Dance_Charleston",  anim_dance_charleston(), True),
]

# ---------------------------------------------------------------- GLB 追加
def align4(b, fill=b"\x00"):
    while len(b) % 4: b += fill
    return b

def main():
    # 每次从干净基底重建，保证幂等（否则重复运行会不断往 BIN 追加动画字节）
    src = BASE if os.path.isfile(BASE) else GLB
    raw = open(src, "rb").read()
    assert raw[:4] == b"glTF"
    off, chunks = 12, []
    while off < len(raw):
        ln, ct = struct.unpack("<II", raw[off:off+8])
        chunks.append((ct, bytearray(raw[off+8:off+8+ln])))
        off += 8 + ln
    j = json.loads(bytes(chunks[0][1]).decode("utf-8"))
    BIN = chunks[1][1]
    # 去掉已有 animations，避免重复运行时越堆越多；原有扩展声明保持不动
    j["animations"] = []

    nodes = j["nodes"]
    name2idx = {n.get("name", ""): i for i, n in enumerate(nodes)}
    # 每根骨骼的 rest 局部 translation（动画 translation 必须写绝对值）
    rest_t = {n.get("name", ""): list(n.get("translation", [0.0, 0.0, 0.0]))
              for n in nodes}
    # 只对这些骨骼写通道；脸骨保持静止，捏脸完全不受动画干扰
    BODY = ["pelvis", "spine4", "spine3", "spine2", "spine1", "neck", "head",
            "l_clavicle", "l_shoulder", "l_elbow", "l_hand",
            "r_clavicle", "r_shoulder", "r_elbow", "r_hand",
            "l_upperleg", "l_knee", "l_ankle", "l_foot",
            "r_upperleg", "r_knee", "r_ankle", "r_foot"]
    for nm in BODY:
        assert nm in name2idx, "GLB 缺少骨骼 " + nm

    def add_bytes(data, target):
        """把 numpy 数组追加到 BIN，返回新 bufferView 索引。"""
        arr = np.asarray(data, dtype=np.float32)
        blob = arr.tobytes()
        off = len(BIN)
        BIN.extend(blob)
        BIN.extend(b"\x00" * ((4 - len(blob) % 4) % 4))
        bv = len(j["bufferViews"])
        j["bufferViews"].append({"buffer": 0, "byteOffset": off,
                                 "byteLength": len(blob), "target": target})
        return bv

    def add_accessor(arr, typ, target, with_minmax=False):
        bv = add_bytes(arr, target)
        a = {"bufferView": bv, "componentType": 5126,
             "count": len(arr), "type": typ}
        if with_minmax:
            a["min"] = [float(np.min(arr))]; a["max"] = [float(np.max(arr))]
        idx = len(j["accessors"]); j["accessors"].append(a)
        return idx

    for clip_name, frames, loop in CLIPS:
        n = len(frames)
        times = np.asarray([i / FPS for i in range(n)], dtype=np.float32)
        t_acc = add_accessor(times, "SCALAR", 34962, with_minmax=True)
        channels, samplers = [], []
        for nm in BODY:
            quats = np.asarray([qnorm(f[0].get(nm, IDENT)) for f in frames], dtype=np.float32)
            q_acc = add_accessor(quats, "VEC4", 34962)
            si = len(samplers)
            samplers.append({"input": t_acc, "output": q_acc, "interpolation": "LINEAR"})
            channels.append({"sampler": si,
                             "target": {"node": name2idx[nm], "path": "rotation"}})
        # pelvis 根位移：绝对局部 translation = rest + delta（身高 1.75 不再缩放）
        dx = np.asarray([[rest_t["pelvis"][0] + f[1][0],
                          rest_t["pelvis"][1] + f[1][1],
                          rest_t["pelvis"][2] + f[1][2]] for f in frames], dtype=np.float32)
        tr_acc = add_accessor(dx, "VEC3", 34962)
        si = len(samplers)
        samplers.append({"input": t_acc, "output": tr_acc, "interpolation": "LINEAR"})
        channels.append({"sampler": si,
                         "target": {"node": name2idx["pelvis"], "path": "translation"}})
        a = {"name": clip_name, "samplers": samplers, "channels": channels}
        if loop: a["extras"] = {"loop": True}
        j["animations"].append(a)
        print(f"  {clip_name:20s} frames={n:3d} dur={times[-1]:.2f}s channels={len(channels)} loop={loop}")

    # 更新 buffer 长度并重写 GLB
    j["buffers"][0]["byteLength"] = len(BIN)
    js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    js = align4(bytearray(js), b" ")     # glTF 规范：JSON chunk 用空格补齐
    b = bytearray(align4(BIN))           # BIN chunk 用 0x00 补齐
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(b))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(b), 0x004E4942) + b
    open(GLB, "wb").write(out)
    print("  写出", GLB, len(out), "bytes，animations =", len(j["animations"]))

    # 元数据
    m = json.load(open(META, encoding="utf-8"))
    m["animations"] = [{"name": c[0], "frames": len(c[1]),
                        "duration_s": round((len(c[1])-1)/FPS, 3),
                        "loop": c[2], "source": "procedural / rig-standard Mesh2Motion 66-bone"}
                       for c in CLIPS]
    m["rig_standard"] = "UE4 Mannequin / Mesh2Motion 66-bone (see tools/rig_map.json)"
    m["glb_bytes"] = len(out)
    json.dump(m, open(META, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print("  写出", META)


if __name__ == "__main__":
    main()
