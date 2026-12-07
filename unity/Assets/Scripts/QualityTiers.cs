// 来源：Pritom11556/GWP  Mobile/BatteryThermal/thermal_rules.json 的「按时间 + 帧率自动降档」思路，
// 以及 technicalnihilist-lgtm/waifu-world 的 LOW/MEDIUM/HIGH/ULTRA 四档 persisted 画质设置。
// 数据同样来自 assets/config/avatar_schema.json 的 quality_tiers / thermal。
using UnityEngine;

namespace AvatarDressUp
{
    public sealed class QualityTiers : MonoBehaviour
    {
        public AvatarSchema schema;
        public Light sun;
        int _index = 1;
        float _lowSeconds, _recoverSeconds;
        const string KEY = "avatar.quality.tier";

        void Start()
        {
            if (schema == null) schema = AvatarSchemaLoader.Load();
            Apply(PlayerPrefs.GetInt(KEY, 1));
        }

        void Update()
        {
            if (schema == null || schema.thermal == null) return;
            var t = schema.thermal;
            float fps = 1f / Mathf.Max(Time.unscaledDeltaTime, 0.0001f);
            if (fps < t.fps_below)
            {
                _lowSeconds += Time.unscaledDeltaTime;
                _recoverSeconds = 0f;
                if (_lowSeconds > t.drop_after_min * 60f)
                {
                    _lowSeconds = 0f;
                    Apply(Mathf.Max(0, _index - Mathf.Max(1, t.step)), true);
                }
            }
            else
            {
                _recoverSeconds += Time.unscaledDeltaTime;
                _lowSeconds = 0f;
                if (_recoverSeconds > t.recover_after_min * 60f)
                {
                    _recoverSeconds = 0f;
                    Apply(Mathf.Min(schema.quality_tiers.Count - 1, _index + 1), true);
                }
            }
        }

        public void Apply(int i, bool auto = false)
        {
            if (schema == null || schema.quality_tiers == null || schema.quality_tiers.Count == 0) return;
            _index = Mathf.Clamp(i, 0, schema.quality_tiers.Count - 1);
            var q = schema.quality_tiers[_index];
            Application.targetFrameRate = q.fps;
            QualitySettings.antiAliasing = q.msaa;
            if (sun != null) sun.shadows = q.shadows ? LightShadows.Soft : LightShadows.None;
            RenderSettings.fogDensity = q.fog;
            PlayerPrefs.SetInt(KEY, _index);
            if (!auto) PlayerPrefs.Save();
            Debug.Log($"[QUALITY] tier={q.k} fps={q.fps} shadows={q.shadows} msaa={q.msaa}");
        }
    }
}
