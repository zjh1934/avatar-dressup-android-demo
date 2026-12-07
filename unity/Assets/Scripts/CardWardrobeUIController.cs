using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Networking;
using UnityEngine.UI;

namespace AvatarDressUp
{
    /// <summary>
    /// PNG 人物卡 / 服装卡衣橱（对标 Chara Maker）：
    ///   * 卡面从 StreamingAssets/Cards 异步读成 Texture2D；
    ///   * 角色数据从同一张 PNG 的 tEXt:avatarcard 里解出来；
    ///   * 点「人物卡」→ 连脸型/肤色/体型一起重建；
    ///     点「服装卡」→ 只换 10 个部位搭配，脸型保留。
    /// 卡不是「换张图」，是读数据重建整个 3D 人。
    /// </summary>
    public class CardWardrobeUIController : MonoBehaviour
    {
        [Header("依赖")]
        public AvatarCustomizer customizer;
        public Font font;
        public Text statusText;                 // 可选：顶部当前角色 / 搭配
        public Text toastText;                  // 可选：点卡后的可见反馈

        [Header("卡片栏（留空自动在竖屏底部生成 2 行 4 列）")]
        public RectTransform cardRoot;
        public Vector2 cardSize = new Vector2(92, 140);
        public Color selectedBorder = new Color(0.56f, 0.89f, 0.75f, 1f);
        public Color normalBorder = new Color(0.27f, 0.36f, 0.42f, 0.65f);

        static readonly string[] CardFiles =
        {
            "char_male.png", "char_female.png",
            "outfit_trench.png", "outfit_hoodie.png", "outfit_field.png",
            "outfit_leather.png", "outfit_knit.png", "outfit_coat.png"
        };

        readonly List<AvatarCardCodec.CardPayload> _cards = new List<AvatarCardCodec.CardPayload>();
        readonly List<Image> _frames = new List<Image>();
        int _selected = -1;
        string _characterName = "自定义";
        string _outfitName = "自定义";

        IEnumerator Start()
        {
            if (cardRoot == null) cardRoot = CreateDefaultRoot();
            LoadCards();
            BuildCards();
            yield return null;
            FitGrid();
            Refresh();
            if (_cards.Count > 0) ActivateCard(0);
        }

        void LoadCards()
        {
            string dir = Path.Combine(Application.streamingAssetsPath, "Cards");
            foreach (var f in CardFiles)
            {
                string p = Path.Combine(dir, f);
                var c = AvatarCardCodec.ReadFromPng(p);
                if (c != null) { _cards.Add(c); continue; }
                Debug.LogWarning("PNG 内嵌数据读取失败，回退明文卡表: " + f);
            }
            if (_cards.Count == 0)
            {
                var lib = AvatarCardCodec.ReadLibraryJson(Path.Combine(dir, "cards.json"));
                if (lib != null && lib.cards != null)
                    foreach (var it in lib.cards) _cards.Add(AvatarCardCodec.FromItem(it));
            }
            Debug.Log("[CARDS] loaded=" + _cards.Count + " (PNG tEXt 角色数据)");
        }

        RectTransform CreateDefaultRoot()
        {
            var canvas = FindObjectOfType<Canvas>();
            if (canvas == null) return null;
            var go = new GameObject("CardWardrobe", typeof(RectTransform), typeof(Image));
            go.transform.SetParent(canvas.transform, false);
            var rt = (RectTransform)go.transform;
            // 竖屏：底部 16%~34%（从下算），全宽，对应 Godot 版 850~1070
            rt.anchorMin = new Vector2(0.02f, 0.16f);
            rt.anchorMax = new Vector2(0.98f, 0.34f);
            rt.offsetMin = Vector2.zero; rt.offsetMax = Vector2.zero;
            go.GetComponent<Image>().color = new Color(0.04f, 0.07f, 0.10f, 0.88f);

            var content = new GameObject("Content", typeof(RectTransform), typeof(GridLayoutGroup));
            content.transform.SetParent(go.transform, false);
            var crt = (RectTransform)content.transform;
            crt.anchorMin = Vector2.zero; crt.anchorMax = Vector2.one;
            crt.offsetMin = new Vector2(8, 22); crt.offsetMax = new Vector2(-8, -6);
            var layout = content.GetComponent<GridLayoutGroup>();
            layout.spacing = new Vector2(8, 8);
            layout.constraint = GridLayoutGroup.Constraint.FixedColumnCount;
            layout.constraintCount = 4;
            layout.cellSize = new Vector2(150, 88);   // Start 里按实际 rect 重算
            layout.childAlignment = TextAnchor.MiddleCenter;
            return crt;
        }

        void FitGrid()
        {
            if (cardRoot == null) return;
            var g = cardRoot.GetComponent<GridLayoutGroup>();
            if (g == null) return;
            float w = cardRoot.rect.width, h = cardRoot.rect.height;
            if (w < 10f || h < 10f) return;
            g.cellSize = new Vector2((w - 24f) / 4f, (h - 30f) / 2f);
        }

        void BuildCards()
        {
            if (cardRoot == null) return;
            foreach (var c in _cards)
            {
                var go = new GameObject("Card_" + c.id, typeof(RectTransform), typeof(Image), typeof(Button));
                go.transform.SetParent(cardRoot, false);
                var frame = go.GetComponent<Image>();
                frame.color = new Color(0.08f, 0.13f, 0.17f, 0.9f);
                var btn = go.GetComponent<Button>();
                btn.targetGraphic = frame;
                int idx = _frames.Count;
                btn.onClick.AddListener(() => ActivateCard(idx));
                _frames.Add(frame);

                var texGo = new GameObject("CardImage", typeof(RectTransform), typeof(RawImage));
                texGo.transform.SetParent(go.transform, false);
                var trt = (RectTransform)texGo.transform;
                trt.anchorMin = new Vector2(0.03f, 0.22f);
                trt.anchorMax = new Vector2(0.97f, 0.98f);
                trt.offsetMin = Vector2.zero; trt.offsetMax = Vector2.zero;
                var raw = texGo.GetComponent<RawImage>();
                raw.raycastTarget = false;

                var nameGo = new GameObject("CardName", typeof(RectTransform), typeof(Text));
                nameGo.transform.SetParent(go.transform, false);
                var nrt = (RectTransform)nameGo.transform;
                nrt.anchorMin = new Vector2(0, 0.06f); nrt.anchorMax = new Vector2(1, 0.21f);
                nrt.offsetMin = Vector2.zero; nrt.offsetMax = Vector2.zero;
                var nameText = nameGo.GetComponent<Text>();
                nameText.text = c.name;
                nameText.font = ResolveFont(); nameText.fontSize = 11;
                nameText.alignment = TextAnchor.MiddleCenter;
                nameText.color = new Color(0.91f, 0.94f, 0.96f);
                nameText.raycastTarget = false;

                var kindGo = new GameObject("Kind", typeof(RectTransform), typeof(Text));
                kindGo.transform.SetParent(go.transform, false);
                var krt = (RectTransform)kindGo.transform;
                krt.anchorMin = Vector2.zero; krt.anchorMax = new Vector2(1, 0.07f);
                krt.offsetMin = Vector2.zero; krt.offsetMax = Vector2.zero;
                var kindText = kindGo.GetComponent<Text>();
                kindText.text = c.kind == "character" ? "人物卡" : "服装卡";
                kindText.font = ResolveFont(); kindText.fontSize = 9;
                kindText.alignment = TextAnchor.MiddleCenter;
                kindText.color = new Color(0.5f, 0.6f, 0.66f);
                kindText.raycastTarget = false;

                StartCoroutine(LoadCardImage(c.image, raw));
            }
        }

        Font ResolveFont() =>
            font != null ? font : Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");

        IEnumerator LoadCardImage(string file, RawImage target)
        {
            if (string.IsNullOrEmpty(file) || target == null) yield break;
            string path = Path.Combine(Application.streamingAssetsPath, "Cards", file);
            using (var req = UnityWebRequestTexture.GetTexture(path))
            {
                yield return req.SendWebRequest();
                if (req.result != UnityWebRequest.Result.Success)
                {
                    Debug.LogWarning("卡面读取失败: " + path + " → " + req.error);
                    yield break;
                }
                target.texture = DownloadHandlerTexture.GetContent(req);
            }
        }

        /// <summary>点卡 = 读数据重建整个角色（不是换张图）。</summary>
        public void ActivateCard(int index)
        {
            if (index < 0 || index >= _cards.Count) return;
            var c = _cards[index];
            _selected = index;
            bool isChar = c.kind == "character";
            if (isChar) _characterName = c.name;
            else _outfitName = c.name;

            if (customizer != null) StartCoroutine(customizer.ApplyCardWithAtlas(c, isChar));
            Refresh();
            string msg = isChar
                ? "已读取【人物卡】" + c.name + " → 脸型 / 肤色 / 体型 / 全套服装重建"
                : "已读取【服装卡】" + c.name + " → 10 个部位搭配已换，脸型保留";
            if (toastText != null) { toastText.text = msg; toastText.gameObject.SetActive(true); }
            Debug.Log("[CARD] activated=" + index + " kind=" + c.kind + " name=" + c.name);
        }

        void Refresh()
        {
            for (int i = 0; i < _frames.Count; i++)
            {
                if (_frames[i] == null) continue;
                var outline = _frames[i].GetComponent<Outline>();
                if (outline == null) outline = _frames[i].gameObject.AddComponent<Outline>();
                outline.effectColor = i == _selected ? selectedBorder : normalBorder;
                outline.effectDistance = new Vector2(2, -2);
            }
            if (statusText != null)
                statusText.text = "当前：" + _characterName + " · " + _outfitName + " · 34 morph 顶点捏脸 · 10 部位换装";
        }
    }
}
