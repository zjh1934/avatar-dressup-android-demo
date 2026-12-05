using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;

namespace AvatarDressUp
{
    /// <summary>
    /// 写实角色定制器：BlendShape 顶点级捏脸 + 共享骨架模块化换装。
    /// 对应正式项目里的 MetaHuman / Character Creator 5 角色管线。
    /// </summary>
    [RequireComponent(typeof(Animator))]
    public class AvatarCustomizer : MonoBehaviour
    {
        [Header("主骨架（所有服装网格必须绑到同一套骨骼）")]
        public Transform masterSkeletonRoot;
        public SkinnedMeshRenderer bodyMesh;     // 带 morph targets 的身体网格
        public string[] morphNames;              // 与美术导出的 BlendShape 名称一致

        [Header("当前装备槽位")]
        public Transform[] slots;                // 头饰 / 上衣 / 下装 / 鞋 / 手持 等挂点
        public SkinnedMeshRenderer[] activeParts = new SkinnedMeshRenderer[0];

        [Serializable]
        public class SaveData
        {
            public string characterId = "human";
            public int outfitIndex = 0;
            public float[] morphWeights = new float[0];
            public int[] slotStates = new int[0];
        }

        public string CurrentCharacterId { get; private set; } = "human";
        public int CurrentOutfitIndex { get; private set; } = 0;
        public float[] MorphWeights { get; private set; } = new float[0];
        public int[] SlotStates { get; private set; } = new int[0];

        private Animator _animator;
        private Dictionary<string, int> _morphIndex = new Dictionary<string, int>();

        void Awake()
        {
            _animator = GetComponent<Animator>();
            RebuildMorphIndex();
            Load();
        }

        void RebuildMorphIndex()
        {
            _morphIndex.Clear();
            if (bodyMesh == null || bodyMesh.sharedMesh == null) return;
            for (int i = 0; i < bodyMesh.sharedMesh.blendShapeCount; i++)
                _morphIndex[bodyMesh.sharedMesh.GetBlendShapeName(i)] = i;
            if (MorphWeights == null || MorphWeights.Length != _morphIndex.Count)
                MorphWeights = new float[_morphIndex.Count];
        }

        /// <summary>滑动条驱动真实顶点位移（0..100，与 Maya/Blender 的 morph 权重一致）。</summary>
        public void SetMorph(string morphName, float weight01)
        {
            if (!_morphIndex.TryGetValue(morphName, out int idx)) return;
            float w = Mathf.Clamp01(weight01) * 100f;
            bodyMesh.SetBlendShapeWeight(idx, w);
            MorphWeights[idx] = w;
        }

        public void ApplyMorphPreset(IReadOnlyList<float> weights)
        {
            if (bodyMesh == null || weights == null) return;
            for (int i = 0; i < weights.Count && i < bodyMesh.sharedMesh.blendShapeCount; i++)
                bodyMesh.SetBlendShapeWeight(i, Mathf.Clamp01(weights[i]) * 100f);
        }

        /// <summary>
        /// 模块化换装：把服装网格的 bones 重新映射到主骨架，只保留一个 Animator。
        /// 这是 Unity 商业换装项目的标准做法，避免多个骨架各自播放动画导致穿模。
        /// </summary>
        public void EquipOutfit(GameObject[] partPrefabs, int outfitIndex, Color tint)
        {
            ClearOutfit();
            CurrentOutfitIndex = outfitIndex;
            var masterBones = new List<Transform>();
            CollectBones(masterSkeletonRoot, masterBones);

            var list = new List<SkinnedMeshRenderer>();
            if (partPrefabs != null)
            {
                foreach (var prefab in partPrefabs)
                {
                    if (prefab == null) continue;
                    var go = Instantiate(prefab, transform);
                    var smr = go.GetComponentInChildren<SkinnedMeshRenderer>();
                    if (smr == null) continue;
                    var remap = new Transform[smr.bones.Length];
                    for (int i = 0; i < smr.bones.Length; i++)
                    {
                        var src = smr.bones[i];
                        remap[i] = src == null ? null :
                            masterBones.Find(b => b.name == src.name);
                    }
                    smr.bones = remap;
                    smr.rootBone = masterSkeletonRoot;
                    if (smr.sharedMaterial != null)
                    {
                        var m = new Material(smr.sharedMaterial);
                        m.color = tint;
                        smr.material = m;
                    }
                    list.Add(smr);
                }
            }
            activeParts = list.ToArray();
            Save();
        }

        public void ClearOutfit()
        {
            if (activeParts == null) return;
            foreach (var p in activeParts)
                if (p != null) Destroy(p.gameObject);
            activeParts = new SkinnedMeshRenderer[0];
        }

        public void SwitchCharacter(GameObject prefab, string id)
        {
            if (prefab == null) return;
            // 由外部场景管理器销毁旧角色并实例化新角色；这里只记录状态，
            // 真项目里应做 Addressables 异步加载与旧资源卸载。
            CurrentCharacterId = id;
            Save();
        }

        /// <summary>
        /// I 社式读卡：人物卡重建整个人（脸型 morph / 肤色 / 发色 / 瞳色 / 妆容 /
        /// 10 个部位服装 / 上·下装·鞋颜色 / 材质光泽）；服装卡只换搭配，保留脸型。
        /// 这是「点卡有用」的核心，不是只换一张图。
        /// </summary>
        public void ApplyCard(AvatarCardCodec.CardPayload c, bool rebuildFace)
        {
            if (c == null) return;
            if (rebuildFace && c.morph_values != null && bodyMesh != null)
            {
                for (int i = 0; i < c.morph_values.Length && i < bodyMesh.sharedMesh.blendShapeCount; i++)
                    bodyMesh.SetBlendShapeWeight(i, Mathf.Clamp01(c.morph_values[i]) * 100f);
            }

            CurrentTopColor = AvatarCardCodec.ToColor(c.top);
            CurrentBottomColor = AvatarCardCodec.ToColor(c.bottom);
            CurrentShoeColor = AvatarCardCodec.ToColor(c.shoes);
            CurrentSkinColor = AvatarCardCodec.ToColor(c.skin);
            CurrentHairColor = AvatarCardCodec.ToColor(c.hair);
            CurrentIrisColor = AvatarCardCodec.ToColor(c.iris);
            CurrentGloss = c.gloss;
            CurrentBlush = c.blush;
            CurrentLip = c.lip;

            // v0.6.0：衣服 = 贴在人体网格表面的写实 atlas，不再用几何体拼装，
            // 也不再整体染色（否则会把写实布料洗成一片纯色）。
            // atlas 与 Godot 验证壳共用同一套圆柱 UV 约定。
            if (bodyMesh != null)
            {
                var m = new Material(bodyMesh.sharedMaterial);
                m.color = Color.white;
                if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", 1f - Mathf.Clamp01(0.94f - CurrentGloss * 0.55f));
                if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", CurrentGloss * 0.18f);
                bodyMesh.material = m;
            }
            ReTintParts();
            CurrentOutfitIndex = Mathf.Max(0, Array.IndexOf(new[] { "coord_trench", "coord_hoodie",
                "coord_field", "coord_leather", "coord_knit", "coord_coat" }, c.id));
            if (c.slots != null) SlotStates = (int[])c.slots.Clone();
            CurrentCharacterId = rebuildFace ? c.id : CurrentCharacterId;
            Save();
        }

        /// <summary>
        /// 读卡后异步加载对应的贴身写实服装 atlas，赋给人体材质主贴图。
        /// 与 Godot 侧的 _compose_look_texture 同构：人物卡连脸一起换，
        /// 服装卡只换衣服（脸部沿用当前人物卡，由 atlas 生成时已处理）。
        /// </summary>
        public System.Collections.IEnumerator ApplyCardWithAtlas(AvatarCardCodec.CardPayload c, bool rebuildFace)
        {
            ApplyCard(c, rebuildFace);
            string path = System.IO.Path.Combine(Application.streamingAssetsPath,
                "Atlases", "atlas_" + c.id + ".png");
            using (var req = UnityEngine.Networking.UnityWebRequestTexture.GetTexture(path))
            {
                yield return req.SendWebRequest();
                if (req.result != UnityEngine.Networking.UnityWebRequest.Result.Success)
                {
                    Debug.LogWarning("[ATLAS] 读取失败: " + path + " → " + req.error);
                    yield break;
                }
                var tex = UnityEngine.Networking.DownloadHandlerTexture.GetContent(req);
                if (bodyMesh == null || bodyMesh.material == null) yield break;
                var m = bodyMesh.material;
                if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", tex);
                else if (m.HasProperty("_MainTex")) m.SetTexture("_MainTex", tex);
                else m.mainTexture = tex;
                Debug.Log("[ATLAS] applied id=" + c.id);
            }
        }

        public Color CurrentTopColor = new Color(0.18f, 0.29f, 0.39f);
        public Color CurrentBottomColor = Color.gray;
        public Color CurrentShoeColor = Color.black;
        public Color CurrentSkinColor = new Color(0.91f, 0.73f, 0.61f);
        public Color CurrentHairColor = new Color(0.16f, 0.12f, 0.10f);
        public Color CurrentIrisColor = new Color(0.23f, 0.16f, 0.12f);
        public float CurrentGloss = 0.35f, CurrentBlush = 0.12f, CurrentLip = 0.10f;

        void ReTintParts()
        {
            if (activeParts == null) return;
            foreach (var p in activeParts)
            {
                if (p == null || p.material == null) continue;
                var m = p.material;
                string n = p.gameObject.name.ToLowerInvariant();
                if (n.Contains("bottom") || n.Contains("cape")) m.color = CurrentBottomColor;
                else if (n.Contains("shoe") || n.Contains("prop") || n.Contains("glass")) m.color = CurrentShoeColor;
                else if (n.Contains("hair")) m.color = CurrentHairColor;
                else m.color = CurrentTopColor;
                float r = Mathf.Clamp01(0.95f - CurrentGloss * 0.65f);
                if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", 1f - r);
                if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", CurrentGloss * 0.3f);
            }
        }

        static void CollectBones(Transform root, List<Transform> outList)
        {
            if (root == null) return;
            outList.Add(root);
            foreach (Transform c in root) CollectBones(c, outList);
        }

        // ---- 本机存档：捏脸数据只留本机，不上传人脸/网格 ----
        string SavePath => Path.Combine(Application.persistentDataPath, "avatar_save.json");

        public void Save()
        {
            var d = new SaveData
            {
                characterId = CurrentCharacterId,
                outfitIndex = CurrentOutfitIndex,
                morphWeights = MorphWeights ?? new float[0],
                slotStates = SlotStates ?? new int[0]
            };
            try { File.WriteAllText(SavePath, JsonUtility.ToJson(d)); }
            catch (Exception e) { Debug.LogWarning("存档失败: " + e.Message); }
        }

        public void Load()
        {
            if (!File.Exists(SavePath)) return;
            try
            {
                var d = JsonUtility.FromJson<SaveData>(File.ReadAllText(SavePath));
                CurrentCharacterId = d.characterId;
                CurrentOutfitIndex = d.outfitIndex;
                MorphWeights = d.morphWeights ?? new float[0];
                SlotStates = d.slotStates ?? new int[0];
                RebuildMorphIndex();
                for (int i = 0; i < MorphWeights.Length && bodyMesh != null &&
                                 i < bodyMesh.sharedMesh.blendShapeCount; i++)
                    bodyMesh.SetBlendShapeWeight(i, MorphWeights[i]);
            }
            catch (Exception e) { Debug.LogWarning("读档失败: " + e.Message); }
        }
    }
}
