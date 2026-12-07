// 来源：xieliujian/UnityDemo_Avatar2  Assets/Scripts/Character.cs 的 ChangePart(Mesh, List<Material>)
// 与 Main.cs 的资源拆分方案（eyes/face/hair/pants/shoes/top prefab + 独立骨架 prefab
// + bonenames.asset 记录 partName/rootBoneName/boneNames/bounds/trans）。
// 关键：部件 prefab 上的 SkinnedMeshRenderer 只留 Transform，Mesh / RootBone / Materials 全部置空，
// 运行时动态赋值 bones + rootBone + localBounds —— 这样 14 个部位共享一套骨架，
// 走跑动画只驱动一份 Skeleton，衣服不会和身体脱节。
//
// 与 UMA 的关系：UMA 的 SlotDataAsset + Generator 做的是同一件事的工业级版本
// （还会把网格合并、贴图合批成 atlas 降 DrawCall）。这里是能直接读、能直接改的最小实现，
// 正式项目可以整体换成 UMA 3 的 DynamicCharacterAvatar.SetWearableItem。
using System.Collections.Generic;
using UnityEngine;

namespace AvatarDressUp
{
    [System.Serializable]
    public struct PartInfo
    {
        public string partName;
        public string rootBoneName;
        public string[] boneNames;
        public Bounds bounds;
        public Vector3 localPos;
        public Quaternion localRot;
        public Vector3 localScale;
    }

    public sealed class AvatarPartSwap : MonoBehaviour
    {
        public Transform skeletonRoot;          // 共享骨架根节点
        public SkinnedMeshRenderer[] slots;      // 14 个部位（Frever 分类）
        public PartInfo[] partInfos;             // bonenames.asset 等价数据

        readonly Dictionary<string, Transform> _bones = new();

        void Awake()
        {
            _bones.Clear();
            foreach (var t in skeletonRoot.GetComponentsInChildren<Transform>(true))
                if (!_bones.ContainsKey(t.name)) _bones.Add(t.name, t);
        }

        public Transform[] GetBones(string partName, out Transform rootBone)
        {
            rootBone = null;
            foreach (var p in partInfos)
            {
                if (p.partName != partName) continue;
                if (!string.IsNullOrEmpty(p.rootBoneName))
                    _bones.TryGetValue(p.rootBoneName, out rootBone);
                var list = new List<Transform>();
                foreach (var n in p.boneNames)
                    if (_bones.TryGetValue(n, out var b)) list.Add(b);
                return list.ToArray();
            }
            return System.Array.Empty<Transform>();
        }

        /// <summary>原项目 ChangePart 的直接移植；新增 material 列表与 bounds 保护。</summary>
        public void ChangePart(int slotIndex, Mesh mesh, IReadOnlyList<Material> matList)
        {
            if (slots == null || slotIndex < 0 || slotIndex >= slots.Length) return;
            var smr = slots[slotIndex];
            if (smr == null || mesh == null) return;

            smr.sharedMesh = mesh;
            if (matList != null && matList.Count > 0)
            {
                var arr = new Material[matList.Count];
                for (int i = 0; i < matList.Count; i++) arr[i] = matList[i];
                smr.sharedMaterials = arr;   // 眼睛等部件可能多材质
            }

            string partName = mesh.name;
            foreach (var p in partInfos)
            {
                if (p.partName != partName) continue;
                smr.transform.localPosition = p.localPos;
                smr.transform.localRotation = p.localRot;
                smr.transform.localScale = p.localScale;
                smr.localBounds = p.bounds;
                break;
            }
            var bones = GetBones(partName, out var rootBone);
            if (bones.Length > 0) smr.bones = bones;
            if (rootBone != null) smr.rootBone = rootBone;
        }

        /// <summary>清空一个槽位（对应「无」状态）。</summary>
        public void ClearPart(int slotIndex)
        {
            if (slots == null || slotIndex < 0 || slotIndex >= slots.Length) return;
            var smr = slots[slotIndex];
            if (smr == null) return;
            smr.sharedMesh = null;
            smr.sharedMaterials = System.Array.Empty<Material>();
        }
    }
}
