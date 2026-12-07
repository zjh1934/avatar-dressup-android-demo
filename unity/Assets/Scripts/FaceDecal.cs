// 来源：xieliujian/UnityDemo_Avatar2  Assets/Scripts/FaceDecal.cs + Assets/Shader/Face.shader
// 其 README 里的 TransformUV(float rotation, Vector2 translate, float scale) 与
// shader 的 CalcDecal(uv) 计算：把妆容/贴花贴图按 旋转 + 平移 + 缩放 映射到脸部 UV。
// 这里补上五部位参数下发（对应 FaceMakeup_URP.shader 的 _PartN_* 属性），
// 以及 HSB 三个通道，等价于 knead_proj 的 TextureToRT.cs 职责。
using UnityEngine;

namespace AvatarDressUp
{
    [ExecuteAlways]
    public sealed class FaceDecal : MonoBehaviour
    {
        [System.Serializable]
        public struct Part
        {
            public string key;          // brow / eyeshadow / iris / lip / facial
            public Texture2D texture;
            [Range(0, 360)] public float rotation;
            public Vector2 translate;
            [Range(0.1f, 4)] public float scale;
            [Range(0, 1)] public float hue;
            [Range(0, 1)] public float saturation;
            [Range(0, 1)] public float density;
        }

        public Material faceMaterial;
        public Part[] parts = new Part[5];

        // 原项目 TransformUV：锚点平移 → 旋转 → 缩放 → 平移，列主序 Matrix4x4
        public static Matrix4x4 TransformUV(float rotation, Vector2 translate, float scale)
        {
            if (scale == 0) scale = 1f;
            float invScale = 1f / scale;
            float rad = rotation * Mathf.Deg2Rad;
            float cs = Mathf.Cos(rad), sn = Mathf.Sin(rad);
            var rotate = new Matrix4x4(
                new Vector4(cs, sn, 0, 0),
                new Vector4(-sn, cs, 0, 0),
                new Vector4(0, 0, 1, 0),
                new Vector4(0, 0, 0, 1));
            float offX = -translate.x * invScale - 0.5f * invScale;
            float offY = -translate.y * invScale - 0.5f * invScale;
            var preTranslate = new Matrix4x4(
                new Vector4(1, 0, 0.5f, 0),
                new Vector4(0, 1, 0.5f, 0),
                new Vector4(0, 0, 1, 0),
                new Vector4(0, 0, 0, 1));
            var translateM = new Matrix4x4(
                new Vector4(1, 0, offX, 0),
                new Vector4(0, 1, offY, 0),
                new Vector4(0, 0, 1, 0),
                new Vector4(0, 0, 0, 1));
            var scaleM = new Matrix4x4(
                new Vector4(invScale, 0, 0, 0),
                new Vector4(0, invScale, 0, 0),
                new Vector4(0, 0, 1, 0),
                new Vector4(0, 0, 0, 1));
            return scaleM * translateM * rotate * preTranslate;
        }

        public void Apply()
        {
            if (faceMaterial == null || parts == null) return;
            for (int i = 0; i < parts.Length && i < 5; i++)
            {
                int id = i + 1;
                var p = parts[i];
                var m = TransformUV(p.rotation, p.translate, p.scale);
                faceMaterial.SetTexture("_Part" + id + "_Tex", p.texture);
                faceMaterial.SetVector("_Part" + id + "_Offset",
                    new Vector4(p.translate.x, p.translate.y, 0, 0));
                faceMaterial.SetVector("_Part" + id + "_RotScale",
                    new Vector4(p.rotation, p.scale, p.scale, 0));
                faceMaterial.SetVector("_Part" + id + "_HSB",
                    new Vector4(p.hue, p.saturation, p.density, 0));
                // 矩阵拆成三行传入（Face.shader 的 _FaceDecalUVMatrixM0..M2 语义）
                faceMaterial.SetVector("_Part" + id + "_UVM0", m.GetRow(0));
                faceMaterial.SetVector("_Part" + id + "_UVM1", m.GetRow(1));
                faceMaterial.SetVector("_Part" + id + "_UVM2", m.GetRow(2));
            }
        }

        void OnEnable() { Apply(); }
        void OnValidate() { Apply(); }
    }
}
