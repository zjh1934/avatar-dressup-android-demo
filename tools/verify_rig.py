#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 GLB 里的 8 段动画做正运动学(FK)，画成 8×4 火柴人关键帧自查图。

不是只看 JSON 里"有 8 个 animations"就交差 —— 真的把每帧的骨骼旋转
累乘回全局坐标，投影到正面 XY 平面，肉眼确认走/跑/跳/舞蹈姿态不同、
没有把人拧歪、脚没有飞出地面。

用法: python3 tools/verify_rig.py
输出: tools/art_v2/动作关键帧自查.png
"""
import json, struct, os, math
import numpy as np
try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib import font_manager
    HAS_MPL = True
except ImportError:
    HAS_MPL = False

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GLB = os.path.join(ROOT, "assets", "models", "HumanRealistic.glb")
OUT = os.path.join(ROOT, "tools", "art_v2", "动作关键帧自查.png")

# 中文字体
if HAS_MPL:
    for fp in ["/usr/share/fonts/truetype/wqy/wqy-microhei.ttc",
               "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"]:
        if os.path.exists(fp):
            font_manager.fontManager.addfont(fp)
            plt.rcParams["font.family"] = font_manager.FontProperties(fname=fp).get_name()
            break
    plt.rcParams["axes.unicode_minus"] = False

BODY = ["pelvis", "spine4", "spine3", "spine2", "spine1", "neck", "head",
        "l_clavicle", "l_shoulder", "l_elbow", "l_hand",
        "r_clavicle", "r_shoulder", "r_elbow", "r_hand",
        "l_upperleg", "l_knee", "l_ankle", "l_foot",
        "r_upperleg", "r_knee", "r_ankle", "r_foot"]


def load_glb(path):
    d = open(path, "rb").read()
    off, ch = 12, []
    while off < len(d):
        ln, ct = struct.unpack("<II", d[off:off+8])
        ch.append(d[off+8:off+8+ln]); off += 8 + ln
    j = json.loads(ch[0].rstrip(b" \x00").decode("utf-8"))
    return j, ch[1]


def read_acc(j, B, idx):
    a = j["accessors"][idx]
    bv = j["bufferViews"][a["bufferView"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    arr = np.frombuffer(B, dtype=np.float32, count=a["count"] * n, offset=off)
    return arr.reshape(a["count"], n)


def qrot(q, v):
    """四元数 (x,y,z,w) 旋转向量 v。"""
    x, y, z, w = q
    u = np.array([x, y, z], np.float64)
    vv = np.asarray(v, np.float64)
    return vv + 2.0 * w * np.cross(u, vv) + 2.0 * np.cross(u, np.cross(u, vv))


def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return np.array([aw*bx + ax*bw + ay*bz - az*by,
                     aw*by - ax*bz + ay*bw + az*bx,
                     aw*bz + ax*by - ay*bx + az*bw,
                     aw*bw - ax*bx - ay*by - az*bz], np.float64)


def main():
    j, B = load_glb(GLB)
    nodes = j["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    name2idx = {n.get("name", ""): i for i, n in enumerate(nodes)}
    rest_t = {n.get("name", ""): np.array(n.get("translation", [0, 0, 0]), np.float64)
              for n in nodes}
    clips = j["animations"]
    print("动画数", len(clips), "骨骼", len(j["skins"][0]["joints"]),
          "morph", len(j["meshes"][0]["primitives"][0]["targets"]))

    # 收集每段动画的通道数据
    anim_data = {}
    for a in clips:
        nm = a["name"]
        chans = {}
        for c in a["channels"]:
            nd = nodes[c["target"]["node"]].get("name", "")
            path = c["target"]["path"]
            s = a["samplers"][c["sampler"]]
            t = read_acc(j, B, s["input"])
            v = read_acc(j, B, s["output"])
            chans[(nd, path)] = (t, v)
        anim_data[nm] = chans

    def frame_pose(nm, k):
        """第 k 帧的全局骨骼坐标（FK）。"""
        chans = anim_data[nm]
        out = {}
        def walk(i, gq, gp):
            n = nodes[i]
            bone = n.get("name", "")
            t = rest_t.get(bone, np.zeros(3)).copy()
            q = np.array([0., 0., 0., 1.], np.float64)
            if (bone, "translation") in chans:
                t = chans[(bone, "translation")][1][k].astype(np.float64)
            if (bone, "rotation") in chans:
                q = chans[(bone, "rotation")][1][k].astype(np.float64)
                nn = np.linalg.norm(q)
                if nn > 1e-8: q /= nn
            gq2 = qmul(gq, q)
            gp2 = gp + qrot(gq, t)
            if bone: out[bone] = gp2
            for c in n.get("children", []):
                walk(c, gq2, gp2)
        roots = j["scenes"][0]["nodes"]
        for r in roots:
            walk(r, np.array([0., 0., 0., 1.]), np.zeros(3))
        return out

    # 数值统计（与是否装 matplotlib 无关，CI 里靠这段做断言）
    nrows, ncols = len(clips), 4
    stats = []
    for a in clips:
        nm = a["name"]
        chans = anim_data[nm]
        nfr = len(next(iter(chans.values()))[0])
        ks = [int(round(x)) for x in np.linspace(0, nfr - 1, ncols)]
        poses = [frame_pose(nm, k) for k in ks]
        foot_y = [min(p.get("l_foot", [0, 0, 0])[1], p.get("r_foot", [0, 0, 0])[1])
                  for p in poses]
        head_y = [p.get("head", [0, 0, 0])[1] for p in poses]
        spread = float(np.std([p.get("l_hand", [0, 0, 0])[0] -
                               p.get("r_hand", [0, 0, 0])[0] for p in poses]))
        stats.append((nm, nfr, min(foot_y), max(head_y) - min(head_y), spread))

    if HAS_MPL:
        # 画 8 行 × 4 列
        fig, axes = plt.subplots(nrows, ncols, figsize=(11, 2.05 * nrows))
        fig.patch.set_facecolor("#0e1218")
        for ri, a in enumerate(clips):
            nm = a["name"]
            chans = anim_data[nm]
            nfr = len(next(iter(chans.values()))[0])
            ks = [int(round(x)) for x in np.linspace(0, nfr - 1, ncols)]
            poses = [frame_pose(nm, k) for k in ks]
            # 统计：脚的最低点（检查有没有飞地面）、动作幅度
            foot_y = [min(p.get("l_foot", [0, 0, 0])[1], p.get("r_foot", [0, 0, 0])[1])
                      for p in poses]
            head_y = [p.get("head", [0, 0, 0])[1] for p in poses]
            spread = float(np.std([p.get("l_hand", [0, 0, 0])[0] -
                                   p.get("r_hand", [0, 0, 0])[0] for p in poses]))
            for ci, (k, p) in enumerate(zip(ks, poses)):
                ax = axes[ri][ci] if nrows > 1 else axes[ci]
                ax.set_facecolor("#131a22")
                # 骨骼连线
                for bone in BODY:
                    i = name2idx.get(bone)
                    if i is None or i not in parent: continue
                    par = nodes[parent[i]].get("name", "")
                    if par not in p or bone not in p: continue
                    # 等轴测投影：把 Z（前后）折进水平轴，绕 X 轴的前后摆腿才看得见
                    x1, y1 = p[par][0] * 0.78 + p[par][2] * 0.62, p[par][1]
                    x2, y2 = p[bone][0] * 0.78 + p[bone][2] * 0.62, p[bone][1]
                    col = "#8fe3c0" if bone.startswith(("l_", "r_")) else "#7fb0d8"
                    ax.plot([x1, x2], [y1, y2], color=col, lw=2.0, solid_capstyle="round")
                # 关节点
                pts = np.array([[p[b][0] * 0.78 + p[b][2] * 0.62, p[b][1]]
                                for b in BODY if b in p])
                if len(pts): ax.scatter(pts[:, 0], pts[:, 1], s=8, c="#ffd68c", zorder=3)
                ax.axhline(0, color="#3a4654", lw=0.8, ls="--")
                ax.set_xlim(-1.02, 1.02); ax.set_ylim(-0.15, 2.55)
                ax.set_aspect("equal", adjustable="box"); ax.axis("off")
                if ci == 0:
                    ax.text(0.02, 0.97, nm, color="#e6eef5", fontsize=9,
                            va="top", ha="left", transform=ax.transAxes)
                ax.set_title(f"f{k}", color="#7c94a8", fontsize=8, pad=1)
        plt.tight_layout(pad=0.6)
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        plt.savefig(OUT, dpi=125, facecolor=fig.get_facecolor())
        if HAS_MPL: print("  写出", OUT)
    print("\n=== 动作统计（脚最低 / 头起伏 / 双手横向变化） ===")
    for nm, nfr, fy, hy, sp in stats:
        print(f"  {nm:20s} frames={nfr:3d} foot_min={fy:+.3f} head_swing={hy:.3f} hand_spread_std={sp:.3f}")
    # 断言：跳跃的头起伏必须明显大于待机；舞蹈的手部变化必须明显大于待机
    d = {s[0]: s for s in stats}
    assert d["Jump"][3] > d["Idle"][3] + 0.05, "Jump 没有跳起来"
    assert d["Dance_Simple"][4] > d["Idle"][4] + 0.05, "舞蹈手臂没动"
    assert d["Run"][3] > d["Idle"][3], "Run 重心起伏不足"
    print("  动作差异断言通过")


if __name__ == "__main__":
    main()
