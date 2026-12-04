using System;
using System.Collections.Generic;
using UnityEngine;

namespace AvatarDressUp
{
    /// <summary>
    /// 一张 PNG 人物卡 / 服装卡的数据（与 PNG tEXt:avatarcard 里的字段一一对应）。
    /// 卡面是 2D 立绘；3D 侧对应一个角色 prefab 或 10 个部位服装网格。
    /// Project 面板右键 Create → Avatar DressUp → Card 新建。
    /// </summary>
    [CreateAssetMenu(menuName = "Avatar DressUp/Card", fileName = "Card_")]
    public class AvatarCardData : ScriptableObject
    {
        public enum CardKind { Character, Coordinate }

        [Header("卡面")]
        public string cardId;
        public string displayName;
        public string imageFile;           // StreamingAssets/Cards 下的 PNG 文件名
        public Sprite cardSprite;          // 也可直接在编辑器里拖 Sprite

        [Header("类型")]
        public CardKind kind = CardKind.Coordinate;
        public string characterId;         // 人物卡对应的角色 id

        [Header("捏脸：17 组滑条 → 34 个 BlendShape 目标（顺序见 cards.json 的 morph_keys）")]
        public float[] morphValues = new float[17];
        public string[] morphNames;        // 与模型导出的 BlendShape 名一致

        [Header("外观 / 妆容")]
        public Color skinColor = new Color(0.91f, 0.73f, 0.61f);
        public Color hairColor = new Color(0.16f, 0.12f, 0.10f);
        public Color irisColor = new Color(0.23f, 0.16f, 0.12f);
        [Range(0, 1)] public float blush = 0.12f;
        [Range(0, 1)] public float lip = 0.10f;
        [Range(0, 1)] public float eyeShadow = 0.10f;
        [Range(0, 1)] public float gloss = 0.35f;

        [Header("10 个部位：0 无 / 1 轻装 / 2 重装")]
        public static readonly string[] SlotNames =
        {
            "发型", "帽子", "上衣", "下装", "鞋", "手套", "眼镜", "饰品", "披风", "手持"
        };
        public int[] slots = new int[10];
        public Color topColor = new Color(0.18f, 0.29f, 0.39f);
        public Color bottomColor = new Color(0.15f, 0.17f, 0.20f);
        public Color shoeColor = new Color(0.11f, 0.12f, 0.13f);

        [Header("3D 侧（可空，原型阶段允许只改材质颜色）")]
        public GameObject characterPrefab;   // 人物卡：整角色 prefab
        public GameObject[] outfitParts;     // 服装卡：共享骨架的 SkinnedMeshRenderer prefab

        /// <summary>转成读卡用的 payload，交给 AvatarCustomizer.ApplyCard。</summary>
        public AvatarCardCodec.CardPayload ToPayload()
        {
            return new AvatarCardCodec.CardPayload
            {
                id = cardId, kind = kind == CardKind.Character ? "character" : "coordinate",
                name = displayName, image = imageFile, version = 1,
                morph_values = morphValues,
                skin = new[] { skinColor.r * 255f, skinColor.g * 255f, skinColor.b * 255f },
                hair = new[] { hairColor.r * 255f, hairColor.g * 255f, hairColor.b * 255f },
                iris = new[] { irisColor.r * 255f, irisColor.g * 255f, irisColor.b * 255f },
                top = new[] { topColor.r * 255f, topColor.g * 255f, topColor.b * 255f },
                bottom = new[] { bottomColor.r * 255f, bottomColor.g * 255f, bottomColor.b * 255f },
                shoes = new[] { shoeColor.r * 255f, shoeColor.g * 255f, shoeColor.b * 255f },
                gloss = gloss, blush = blush, lip = lip, shadow = eyeShadow,
                slots = slots
            };
        }
    }

    /// <summary>整套卡片目录，运行时由 CardWardrobeUIController 读取。</summary>
    [CreateAssetMenu(menuName = "Avatar DressUp/Card Library", fileName = "CardLibrary")]
    public class AvatarCardLibrary : ScriptableObject
    {
        public List<AvatarCardData> characterCards = new List<AvatarCardData>();
        public List<AvatarCardData> coordinateCards = new List<AvatarCardData>();
    }
}
