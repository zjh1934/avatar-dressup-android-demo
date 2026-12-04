using System;
using System.IO;
using System.Text;
using UnityEngine;

namespace AvatarDressUp
{
    /// <summary>
    /// I 社式人物卡解码：从合法 PNG 的 tEXt:avatarcard 块里读出完整角色数据。
    ///
    /// 为什么用 tEXt 而不是 I 社原版的「IEND 之后追加二进制」：
    /// 这样文件仍是 100% 合法 PNG，Unity / Godot 导入成纹理零风险，
    /// 看图软件能正常显示，数据也不会被聊天软件压缩悄悄丢掉。
    /// </summary>
    public static class AvatarCardCodec
    {
        public const string Key = "avatarcard";

        [Serializable]
        public class CardPayload
        {
            public string id;
            public string kind;          // "character" | "coordinate"
            public string name;
            public string image;
            public int version;
            public float[] morph_values; // 17 项，顺序见 cards.json 的 morph_keys
            public float[] skin;         // RGB 0..255
            public float[] hair;
            public float[] iris;
            public float[] top;
            public float[] bottom;
            public float[] shoes;
            public float gloss;
            public float blush;
            public float lip;
            public float shadow;
            public int[] slots;          // 10 个部位：0 无 / 1 轻装 / 2 重装
        }

        [Serializable]
        public class CardLibraryJson
        {
            public string[] morph_keys;
            public string[] slot_names;
            public CardListItem[] cards;
        }

        [Serializable]
        public class CardListItem
        {
            public string id;
            public string kind;
            public string name;
            public string image;
            public float[] morph_values;
            public float[] skin;
            public float[] hair;
            public float[] iris;
            public float[] top;
            public float[] bottom;
            public float[] shoes;
            public float gloss;
            public float blush;
            public float lip;
            public float shadow;
            public int[] slots;
        }

        /// <summary>扫描 PNG chunk，找到 tEXt:avatarcard，base64 → UTF8 JSON → 结构体。</summary>
        public static CardPayload ReadFromPng(string path)
        {
            byte[] d = File.ReadAllBytes(path);
            if (d.Length < 24 || d[0] != 0x89 || d[1] != 'P') return null;
            int off = 8;   // 跳过 PNG 签名
            while (off + 8 <= d.Length)
            {
                // PNG chunk 长度是 big-endian
                long len = ((long)d[off] << 24) | ((long)d[off + 1] << 16) |
                          ((long)d[off + 2] << 8) | d[off + 3];
                string typ = Encoding.ASCII.GetString(d, off + 4, 4);
                if (typ == "tEXt" && off + 8 + len <= d.Length)
                {
                    int start = off + 8;
                    int z = -1;
                    for (int i = 0; i < len; i++)
                        if (d[start + i] == 0) { z = i; break; }
                    if (z > 0)
                    {
                        string key = Encoding.ASCII.GetString(d, start, z);
                        if (key == Key)
                        {
                            string b64 = Encoding.ASCII.GetString(d, start + z + 1, (int)len - z - 1);
                            string json = Encoding.UTF8.GetString(Convert.FromBase64String(b64));
                            return JsonUtility.FromJson<CardPayload>(json);
                        }
                    }
                }
                off += 12 + (int)len;
                if (typ == "IEND") break;
            }
            return null;
        }

        /// <summary>回退：读明文 cards.json（CI 校验 / 编辑器里改卡时用）。</summary>
        public static CardLibraryJson ReadLibraryJson(string path)
        {
            if (!File.Exists(path)) return null;
            return JsonUtility.FromJson<CardLibraryJson>(File.ReadAllText(path));
        }

        public static Color ToColor(float[] rgb)
        {
            if (rgb == null || rgb.Length < 3) return Color.gray;
            return new Color(rgb[0] / 255f, rgb[1] / 255f, rgb[2] / 255f, 1f);
        }

        public static CardPayload FromItem(CardListItem it)
        {
            return new CardPayload
            {
                id = it.id, kind = it.kind, name = it.name, image = it.image, version = 1,
                morph_values = it.morph_values, skin = it.skin, hair = it.hair, iris = it.iris,
                top = it.top, bottom = it.bottom, shoes = it.shoes, gloss = it.gloss,
                blush = it.blush, lip = it.lip, shadow = it.shadow, slots = it.slots
            };
        }
    }
}
