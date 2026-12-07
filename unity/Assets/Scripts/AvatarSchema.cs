// 读 assets/config/avatar_schema.json —— Godot 验证壳与 Unity 正式工程共用同一份规范。
// 规范由 tools/build_avatar_schema.py 生成，字段分别来自：
//   UMA（DNA / Wardrobe Recipe / BlendshapeTransfer）、
//   Frever（滑条分组 DNASlidersGroupingSettings + 14 类衣柜）、
//   angelica-wardrobe（46 项捏脸命名 / slider_scale / 8 组体型骨骼）、
//   knead_proj（5 部位妆容 HSB）、GWP / waifu-world（画质分档与温控）。
using System;
using System.Collections.Generic;
using UnityEngine;

namespace AvatarDressUp
{
    [Serializable] public class FaceSlider
    {
        public string k, n, g, mode, neg, pos, bone, axis;
        public float factor;
        public int v = 128;
    }
    [Serializable] public class BodySlider
    {
        public string k, n, bone; public int[] flags; public float factor; public int v = 128;
    }
    [Serializable] public class MakeupPart
    {
        public string k, n, tex; public int[] rect;
        public float h, s, b, rot; public float[] scale, off;
    }
    [Serializable] public class WardrobeSlot
    {
        public string k, n, group; public int[] uv;
    }
    [Serializable] public class QualityTier
    {
        public string k, n; public bool shadows; public int msaa, tex, lights, fps; public float fog;
    }
    [Serializable] public class SetMeta
    {
        public string id, name, gender, group; public int rarity; public bool dye, @default;
    }
    [Serializable] public class ThermalRule
    {
        public int drop_after_min, fps_below, step, recover_after_min; public string min_tier;
    }
    [Serializable] public class AvatarSchema
    {
        public int version;
        public string slider_scale, body_slider_scale;
        public List<FaceSlider> face_sliders = new();
        public List<BodySlider> body_sliders = new();
        public List<MakeupPart> makeup_parts = new();
        public List<WardrobeSlot> wardrobe_slots = new();
        public List<QualityTier> quality_tiers = new();
        public List<SetMeta> set_catalog = new();
        public ThermalRule thermal;
        public int face_joint_count, blend_shape_count, wardrobe_slot_count;
        public int face_slider_count, body_slider_count, makeup_part_count;
    }

    public static class AvatarSchemaLoader
    {
        public static AvatarSchema Load()
        {
            var path = System.IO.Path.Combine(Application.streamingAssetsPath, "Config", "avatar_schema.json");
            if (!System.IO.File.Exists(path)) { Debug.LogWarning("[SCHEMA] 缺失 " + path); return null; }
            var s = JsonUtility.FromJson<AvatarSchema>(System.IO.File.ReadAllText(path));
            Debug.Log($"[SCHEMA] v{s.version} face={s.face_slider_count} body={s.body_slider_count} " +
                      $"makeup={s.makeup_part_count} slots={s.wardrobe_slot_count} tiers={s.quality_tiers.Count}");
            return s;
        }

        // angelica-wardrobe/tools/face_morph.py
        public static float FaceScale(int v, float factor) => 1f + (v - 128f) / 128f * Mathf.Min(factor, 0.99f);
        // angelica-wardrobe/tools/body_shape.py
        public static float BodyScale(int v) => 1f + (v - 128f) / 128f * 0.99f;
    }
}
