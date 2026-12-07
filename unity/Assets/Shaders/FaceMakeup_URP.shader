// 来源：huailiang/knead_proj  Assets/Rendering/Shader/FaceMakeupShader.shader (MIT)
// 改写：Built-in CGPROGRAM → URP HLSL，保留其五部位 / HSB / Rot2d / LayerLinearLight 全部逻辑。
// 原作把「眉妆 / 眼影 / 瞳色 / 唇齿 / 面纹」五张贴图按各自的
// Offset(偏移) + RotScale(旋转/缩放) + HSB(色相/饱和度/浓淡) 叠到基础脸，
// 输出 RenderTexture 再赋回材质；这里是同一个计算，跑在 URP 上。
//
// 配套 C#：FaceDecal.cs 负责把每个部位的参数写进材质；
// TextureToRT 的等价物用 URP 的 CustomRenderTexture / Blit 实现。
Shader "Avatar/FaceMakeup_URP"
{
    Properties
    {
        _BaseMap ("Base Face", 2D) = "white" {}
        _Part1_Tex ("眉妆", 2D) = "black" {}
        _Part2_Tex ("眼影", 2D) = "black" {}
        _Part3_Tex ("瞳色", 2D) = "black" {}
        _Part4_Tex ("唇齿", 2D) = "black" {}
        _Part5_Tex ("面纹", 2D) = "black" {}
        [HideInInspector] _Part1_Offset ("", Vector) = (0,0,0,0)
        [HideInInspector] _Part2_Offset ("", Vector) = (0,0,0,0)
        [HideInInspector] _Part3_Offset ("", Vector) = (0,0,0,0)
        [HideInInspector] _Part4_Offset ("", Vector) = (0,0,0,0)
        [HideInInspector] _Part5_Offset ("", Vector) = (0,0,0,0)
        [HideInInspector] _Part1_RotScale ("", Vector) = (0,1,1,0)
        [HideInInspector] _Part2_RotScale ("", Vector) = (0,1,1,0)
        [HideInInspector] _Part3_RotScale ("", Vector) = (0,1,1,0)
        [HideInInspector] _Part4_RotScale ("", Vector) = (0,1,1,0)
        [HideInInspector] _Part5_RotScale ("", Vector) = (0,1,1,0)
        [HideInInspector] _Part1_HSB ("", Vector) = (0.5,0.5,0.35,0)
        [HideInInspector] _Part2_HSB ("", Vector) = (0.5,0.5,0.25,0)
        [HideInInspector] _Part3_HSB ("", Vector) = (0.5,0.5,0.20,0)
        [HideInInspector] _Part4_HSB ("", Vector) = (0.5,0.5,0.30,0)
        [HideInInspector] _Part5_HSB ("", Vector) = (0.5,0.5,0.10,0)
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" }
        Pass
        {
            Name "FaceMakeupCompose"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            TEXTURE2D(_BaseMap);    SAMPLER(sampler_BaseMap);
            float4 _BaseMap_TexelSize;

            #define DEFINE_PART(id) TEXTURE2D(_Part##id##_Tex); SAMPLER(sampler_Part##id##_Tex); \
                float4 _Part##id##_Tex_TexelSize; float2 _Part##id##_Offset; \
                float3 _Part##id##_RotScale; float3 _Part##id##_HSB;
            DEFINE_PART(1) DEFINE_PART(2) DEFINE_PART(3) DEFINE_PART(4) DEFINE_PART(5)

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; };
            struct Varyings   { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; };

            Varyings Vert(Attributes v)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.uv = v.uv;
                return o;
            }

            // knead_proj 原样的 RGB↔HSV / Rot2d / 混合函数
            float3 RgbToHsv(float3 c)
            {
                float4 K = float4(0.0, -1.0/3.0, 2.0/3.0, -1.0);
                float4 p = lerp(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
                float4 q = lerp(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
                float d = q.x - min(q.w, q.y);
                return float3(abs(q.z + (q.w - q.y) / (6.0*d + 1e-4)), d/(q.x+1e-4), q.x);
            }
            float3 HsvToRgb(float3 c)
            {
                float4 K = float4(1.0, 2.0/3.0, 1.0/3.0, 3.0);
                float3 p = abs(frac(c.xxx + K.xyz)*6.0 - K.www);
                return c.z * lerp(K.xxx, saturate(p - K.xxx), c.y);
            }
            float rcs(float v) { return v == 0 ? 1.0 : 1.0/v; }
            void Rot2d(float3 rotscale, inout float2 pos)
            {
                float2 sc; sincos(rotscale.x * PI / 180.0, sc.x, sc.y);
                float2x2 m = float2x2(float2(sc.y,-sc.x) * rcs(rotscale.y),
                                      sc * rcs(rotscale.z));
                pos = mul(m, pos);
            }

            float3 LayerLinearLight(float3 A, float3 B) { return saturate((B + 2.0*A) - 1.0); }

            #define PART(id) \
            { \
                float2 pos = startPos - _Part##id##_Offset; \
                Rot2d(_Part##id##_RotScale, pos); \
                pos = pos * _Part##id##_Tex_TexelSize.xy + 0.5; \
                if (all(pos >= 0.0) && all(pos <= 1.0)) { \
                    float4 c = SAMPLE_TEXTURE2D(_Part##id##_Tex, sampler_Part##id##_Tex, pos); \
                    float a = pow(c.a, 4.0); \
                    float3 hsv = RgbToHsv(c.rgb); \
                    float3 hsb = _Part##id##_HSB; \
                    hsv.x = frac(hsv.x * (0.5 + hsb.x)); \
                    hsv.y *= (hsb.y*1.5 + 0.05) * a; \
                    hsv.z = saturate(hsv.z - hsb.z*(1.0-hsb.y)*0.2*a); \
                    float3 lit = LayerLinearLight(HsvToRgb(hsv), col.rgb); \
                    col.rgb = lerp(col.rgb, lit, saturate(a * hsb.z * 2.0)); \
                } \
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float2 startPos = i.uv * _BaseMap_TexelSize.zw;
                float4 col = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv);
                PART(1) PART(2) PART(3) PART(4) PART(5)
                return col;
            }
            ENDHLSL
        }
    }
}
