#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 I 社式人物卡 / 服装卡：合法 PNG + tEXt:avatarcard 内嵌完整角色数据。

用法：
    python3 tools/build_cards.py            # 从 cards.json + jpg 底图重新生成全部卡
    python3 tools/build_cards.py --verify   # 只校验 PNG 里的 tEXt 数据

对标 Illusion（AI 少女 / PlayHome / 恋活）：
  * 卡看起来是一张普通 PNG，能被任何看图软件 / 引擎当纹理导入；
  * PNG 里藏了重建整个 3D 角色所需的数据（脸型 morph 权重、肤色发色瞳色、
    妆容、14 个 Frever 分类部位服装 ID、上/下装/鞋颜色、材质光泽、46 项骨骼捏脸）；
  * 读「人物卡」= 整个人重建；读「服装卡」= 只换搭配，脸型保留；
  * 卡面只是游戏内拍的角色截图，不参与数据。

I 社原版把二进制块追加在 IEND 之后；这里放进标准 tEXt chunk，
好处是文件仍是 100% 合法 PNG，Godot / Unity 导入零风险，且可被社区工具读取。
"""
import argparse, base64, json, os, sys

# Pillow 只在「重新生成卡面」时需要；--verify 纯 stdlib，CI runner 无需装依赖
def _pil():
    from PIL import Image, PngImagePlugin
    return Image, PngImagePlugin

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CARDS = os.path.join(ROOT, 'assets', 'cards')
KEY = 'avatarcard'


def build_one(card: dict, jpg: str) -> str:
    Image, PngImagePlugin = _pil()
    im = Image.open(jpg).convert('RGB').resize((384, 512), Image.LANCZOS)
    px = im.load(); w, h = im.size; top = int(h * 0.90)
    for y in range(top, h):                      # 底部压暗：盖水印 + 给卡名留位
        a = 235 * (y - top) / max(1, (h - top)) / 255.0
        for x in range(w):
            r, g, b = px[x, y]
            px[x, y] = (int(r * (1 - a) + 7 * a), int(g * (1 - a) + 13 * a), int(b * (1 - a) + 19 * a))
    q = im.quantize(colors=128, method=Image.MEDIANCUT)
    payload = json.dumps(card, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    info = PngImagePlugin.PngInfo()
    info.add_text(KEY, base64.b64encode(payload).decode('ascii'))
    info.add_text('Generator', 'Yuanbao AvatarDressUp Card Format v3 / 14 slots')
    out = os.path.join(CARDS, card['image'])
    q.save(out, 'PNG', pnginfo=info, optimize=True)
    return out


def read_payload(path: str) -> dict:
    d = open(path, 'rb').read(); off = 8
    while off + 8 <= len(d):
        ln = int.from_bytes(d[off:off + 4], 'big')       # PNG chunk 长度是大端
        typ = d[off + 4:off + 8].decode('ascii', 'replace')
        if typ == 'tEXt':
            raw = d[off + 8:off + 8 + ln]
            z = raw.find(b'\0')
            if z > 0 and raw[:z].decode('ascii', 'replace') == KEY:
                return json.loads(base64.b64decode(raw[z + 1:]).decode('utf-8'))
        off += 12 + ln
        if typ == 'IEND':
            break
    raise ValueError('PNG 里没有 avatarcard 数据: ' + path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--verify', action='store_true')
    a = ap.parse_args()
    cfg = json.load(open(os.path.join(CARDS, 'cards.json'), encoding='utf-8'))
    ok = 0
    for c in cfg['cards']:
        c = dict(c); c['slot_names'] = cfg['slot_names']
        png = os.path.join(CARDS, c['image'])
        if not a.verify:
            cand = [os.path.join(ROOT, 'tools', 'card_source', c['image'].replace('.png', '.jpg')),
                    os.path.join(CARDS, c['image'].replace('.png', '.jpg'))]
            jpg = next((x for x in cand if os.path.exists(x)), None)
            if jpg is None:
                print('跳过（缺底图）', c['image']); continue
            build_one(c, jpg)
        got = read_payload(png)
        assert got['id'] == c['id'] and len(got['morphs']) == 17 and len(got['slots']) == 14
        print('  OK %-24s %-11s morphs=%d slots=%d top=%s' %
              (c['image'], c['kind'], len(got['morphs']), len(got['slots']), got['top']))
        ok += 1
    print('完成 %d 张卡，数据均可从 PNG 内嵌块还原' % ok)
    return 0 if ok == len(cfg['cards']) else 1


if __name__ == '__main__':
    sys.exit(main())
