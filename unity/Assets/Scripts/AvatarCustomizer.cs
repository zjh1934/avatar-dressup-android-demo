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
