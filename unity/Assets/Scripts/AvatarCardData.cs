using System;
using System.Collections.Generic;
using UnityEngine;

namespace AvatarDressUp
{
    /// <summary>
    /// 一张 PNG 人物卡 / 服装卡的数据。
    /// 卡面是 2D 立绘，3D 侧对应一个角色 prefab 或一套服装网格。
    /// 在 Project 面板右键 Create → Avatar DressUp → Card 新建。
    /// </summary>
    [CreateAssetMenu(menuName = "Avatar DressUp/Card", fileName = "Card_")]
    public class AvatarCardData : ScriptableObject
    {
        public enum CardKind { Character, Outfit, Accessory }

        [Header("卡面")]
        public string cardId;
        public string displayName;
        public string imageFile;           // StreamingAssets/Cards 下的文件名
        public Sprite cardSprite;          // 也可直接在编辑器里拖 Sprite

        [Header("分类")]
        public CardKind kind = CardKind.Outfit;
        public int outfitIndex = -1;       // 服装卡对应的套装序号
        public string characterId;         // 人物卡对应的角色 id

        [Header("3D 侧（可空，原型阶段允许只换材质）")]
        public GameObject characterPrefab; // 人物卡：整角色 prefab
        public GameObject[] outfitParts;   // 服装卡：共享骨架的 SkinnedMeshRenderer prefab
        public Color primaryTint = Color.white;

        [Header("捏脸 morph 预设（可选）")]
        public List<float> blendShapeWeights = new List<float>();
    }

    /// <summary>整套卡片目录，运行时由 CardWardrobeUIController 读取。</summary>
    [CreateAssetMenu(menuName = "Avatar DressUp/Card Library", fileName = "CardLibrary")]
    public class AvatarCardLibrary : ScriptableObject
    {
        public List<AvatarCardData> characterCards = new List<AvatarCardData>();
        public List<AvatarCardData> outfitCards = new List<AvatarCardData>();
    }
}
