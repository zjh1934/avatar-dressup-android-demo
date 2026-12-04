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
    /// PNG 人物卡 / 服装卡衣橱：底部横向卡片栏，点卡即换装 / 换人。
    /// 卡面放在 StreamingAssets/Cards，Android 上通过 UnityWebRequest 从 APK 内读取。
    /// </summary>
    public class CardWardrobeUIController : MonoBehaviour
    {
        [Header("依赖")]
        public AvatarCustomizer customizer;
        public Font font;                      // 拖入 Assets/Fonts/ui_zh.ttf（中文字体）
        public AvatarCardLibrary library;      // 可选：用 ScriptableObject 配置卡片

        [Header("UI 容器（Canvas 下新建一个带 HorizontalLayoutGroup 的 RectTransform）")]
        public RectTransform cardRoot;
        public ScrollRect scrollRect;

        [Header("卡牌外观")]
        public Vector2 cardSize = new Vector2(100, 138);
        public Color selectedBorder = new Color(0.56f, 0.89f, 0.75f, 1f);
        public Color normalBorder = new Color(0.27f, 0.36f, 0.42f, 0.65f);

        [Serializable]
        public class CardDef
        {
            public string id;
            public string displayName;
            public string imageFile;
            public bool isCharacter;
            public int outfitIndex = -1;
            public string characterId;
            public Color tint = Color.white;
        }

        [Header("未使用 CardLibrary 时的默认卡表（与 Godot 版一致）")]
        public List<CardDef> cards = new List<CardDef>
        {
            new CardDef { id="char_male",  displayName="都市·男", imageFile="char_male.jpg",     isCharacter=true,  characterId="human" },
            new CardDef { id="char_alt",   displayName="备选角色", imageFile="char_female.jpg",   isCharacter=true,  characterId="alt" },
            new CardDef { id="o_trench",   displayName="炭灰风衣", imageFile="outfit_trench.jpg",  outfitIndex=0, tint=new Color(0.78f,0.80f,0.82f) },
            new CardDef { id="o_hoodie",   displayName="周末卫衣", imageFile="outfit_hoodie.jpg",  outfitIndex=1, tint=new Color(0.72f,0.36f,0.28f) },
            new CardDef { id="o_field",    displayName="户外夹克", imageFile="outfit_field.jpg",   outfitIndex=2, tint=new Color(0.30f,0.42f,0.29f) },
            new CardDef { id="o_leather",  displayName="夜行黑",   imageFile="outfit_leather.jpg", outfitIndex=3, tint=new Color(0.12f,0.13f,0.16f) },
            new CardDef { id="o_knit",     displayName="奶油针织", imageFile="outfit_knit.jpg",    outfitIndex=4, tint=new Color(0.90f,0.84f,0.74f) },
            new CardDef { id="o_coat",     displayName="暖冬大衣", imageFile="outfit_coat.jpg",    outfitIndex=5, tint=new Color(0.55f,0.36f,0.29f) }
        };

        readonly List<Button> _buttons = new List<Button>();
        int _selected = -1;

        IEnumerator Start()
        {
            if (cardRoot == null) cardRoot = CreateDefaultRoot();
            BuildCards();
            yield return null;
            RefreshHighlight();
        }

        RectTransform CreateDefaultRoot()
        {
            // 横屏底部居中：左侧留给摇杆，右侧留给动作按钮
            var canvas = FindObjectOfType<Canvas>();
            if (canvas == null) return null;
            var go = new GameObject("CardWardrobe", typeof(RectTransform), typeof(Image));
            go.transform.SetParent(canvas.transform, false);
            var rt = (RectTransform)go.transform;
            rt.anchorMin = new Vector2(0.14f, 0.02f);
            rt.anchorMax = new Vector2(0.72f, 0.25f);
            rt.offsetMin = Vector2.zero;
            rt.offsetMax = Vector2.zero;
            var img = go.GetComponent<Image>();
            img.color = new Color(0.04f, 0.07f, 0.10f, 0.86f);

            var scrollGo = new GameObject("Scroll", typeof(RectTransform), typeof(ScrollRect));
            scrollGo.transform.SetParent(go.transform, false);
            var srt = (RectTransform)scrollGo.transform;
            srt.anchorMin = Vector2.zero;
            srt.anchorMax = Vector2.one;
            srt.offsetMin = new Vector2(6, 6);
            srt.offsetMax = new Vector2(-6, -6);
            scrollRect = scrollGo.GetComponent<ScrollRect>();
            scrollRect.horizontal = true;
            scrollRect.vertical = false;

            var contentGo = new GameObject("Content", typeof(RectTransform),
                typeof(HorizontalLayoutGroup), typeof(ContentSizeFitter));
            contentGo.transform.SetParent(scrollGo.transform, false);
            var crt = (RectTransform)contentGo.transform;
            crt.anchorMin = new Vector2(0, 0);
            crt.anchorMax = new Vector2(0, 1);
            crt.pivot = new Vector2(0, 0.5f);
            var layout = contentGo.GetComponent<HorizontalLayoutGroup>();
            layout.spacing = 8;
            layout.childControlWidth = false;
            layout.childControlHeight = false;
            layout.childForceExpandWidth = false;
            var fitter = contentGo.GetComponent<ContentSizeFitter>();
            fitter.horizontalFit = ContentSizeFitter.FitMode.PreferredSize;
            scrollRect.content = crt;
            scrollRect.viewport = srt;
            return crt;
        }

        void BuildCards()
        {
            if (cardRoot == null) return;
            foreach (var def in cards)
            {
                var go = new GameObject("Card_" + def.id, typeof(RectTransform), typeof(Image), typeof(Button));
                go.transform.SetParent(cardRoot, false);
                var rt = (RectTransform)go.transform;
                rt.sizeDelta = cardSize;
                var bg = go.GetComponent<Image>();
                bg.color = new Color(0.08f, 0.13f, 0.17f, 0.9f);
                var btn = go.GetComponent<Button>();
                btn.targetGraphic = bg;

                var texGo = new GameObject("CardImage", typeof(RectTransform), typeof(RawImage));
                texGo.transform.SetParent(go.transform, false);
                var trt = (RectTransform)texGo.transform;
                trt.anchorMin = new Vector2(0.02f, 0.18f);
                trt.anchorMax = new Vector2(0.98f, 0.98f);
                trt.offsetMin = Vector2.zero;
                trt.offsetMax = Vector2.zero;
                var raw = texGo.GetComponent<RawImage>();
                raw.raycastTarget = false;

                var labelGo = new GameObject("CardName", typeof(RectTransform), typeof(Text));
                labelGo.transform.SetParent(go.transform, false);
                var lrt = (RectTransform)labelGo.transform;
                lrt.anchorMin = new Vector2(0, 0);
                lrt.anchorMax = new Vector2(1, 0.17f);
                lrt.offsetMin = Vector2.zero;
                lrt.offsetMax = Vector2.zero;
                var label = labelGo.GetComponent<Text>();
                label.text = def.displayName;
                label.font = font != null ? font : Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
                label.fontSize = 12;
                label.alignment = TextAnchor.MiddleCenter;
                label.color = new Color(0.91f, 0.94f, 0.96f);
                label.raycastTarget = false;

                int index = _buttons.Count;
                btn.onClick.AddListener(() => OnCardClicked(index));
                _buttons.Add(btn);
                StartCoroutine(LoadCardImage(def.imageFile, raw));
            }
        }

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
                var tex = DownloadHandlerTexture.GetContent(req);
                tex.wrapMode = TextureWrapMode.Clamp;
                target.texture = tex;
            }
        }

        void OnCardClicked(int index)
        {
            if (index < 0 || index >= cards.Count) return;
            var def = cards[index];
            _selected = index;
            if (customizer != null)
            {
                if (def.isCharacter)
                    customizer.SwitchCharacter(null, def.characterId);
                else
                    customizer.EquipOutfit(null, def.outfitIndex, def.tint);
            }
            RefreshHighlight();
        }

        void RefreshHighlight()
        {
            for (int i = 0; i < _buttons.Count; i++)
            {
                if (_buttons[i] == null) continue;
                var outline = _buttons[i].GetComponent<Outline>();
                if (outline == null) outline = _buttons[i].gameObject.AddComponent<Outline>();
                outline.effectColor = i == _selected ? selectedBorder : normalBorder;
                outline.effectDistance = new Vector2(2, -2);
                _buttons[i].transform.localScale = i == _selected ? Vector3.one * 1.04f : Vector3.one;
            }
        }
    }
}
