using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace AvatarDressUp.Editor
{
    /// <summary>
    /// 命令行一键出包（本机有 Unity / 团结引擎 license 时）：
    ///   Unity -batchmode -quit -projectPath . -executeMethod AvatarDressUp.Editor.BuildAndroid.Perform -outputPath avatar.apk
    ///
    /// 关键：包名与签名在这里写死，保证覆盖安装不卸载；横屏、ARM64 同样锁死。
    /// GitHub Actions 无法无 license 自动出 Unity 包，所以这一步在你本机跑。
    /// </summary>
    public static class BuildAndroid
    {
        const string PackageName = "com.yuanbao.avatardressup";
        const string VersionName = "0.6.0";
        const int VersionCode = 6;

        public static void Perform()
        {
            string output = GetArg("-outputPath") ??
                Path.Combine(Directory.GetParent(Application.dataPath).FullName, "avatar-dressup-demo.apk");

            PlayerSettings.companyName = "Yuanbao Demo";
            PlayerSettings.productName = "Avatar DressUp";
            PlayerSettings.bundleVersion = VersionName;
            PlayerSettings.Android.bundleVersionCode = VersionCode;
            PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, PackageName);
            PlayerSettings.defaultScreenOrientation = UIOrientation.LandscapeLeft;
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel24;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevel35;

            // 固定签名：请把 android/debug.keystore 拷到本机并填下列字段（正式发布勿入库）
            string ks = GetArg("-keystore");
            if (!string.IsNullOrEmpty(ks) && File.Exists(ks))
            {
                PlayerSettings.Android.useCustomKeystore = true;
                PlayerSettings.Android.keystoreName = ks;
                PlayerSettings.Android.keystorePass = "android";
                PlayerSettings.Android.keyaliasName = "androiddebugkey";
                PlayerSettings.Android.keyaliasPass = "android";
            }
            else
            {
                Debug.LogWarning("未指定 -keystore，使用编辑器默认 debug 签名；不同机器签名不同，需卸载重装。");
            }

            // ASTC / IL2CPP 在 Player Settings 里勾选，脚本不强设，避免 Unity 版本 API 差异。
            string[] scenes = new string[EditorBuildSettings.scenes.Length];
            for (int i = 0; i < scenes.Length; i++) scenes[i] = EditorBuildSettings.scenes[i].path;
            if (scenes.Length == 0)
            {
                Debug.LogError("Build Settings 里没有场景，先打开 Scenes/Main.unity 并添加。");
                throw new Exception("No scenes in build settings");
            }

            var options = new BuildPlayerOptions
            {
                scenes = scenes,
                locationPathName = output,
                target = BuildTarget.Android,
                options = BuildOptions.None
            };
            BuildReport report = BuildPipeline.BuildPlayer(options);
            var summary = report.summary;
            Debug.Log($"[BUILD] {summary.result} | {summary.totalSize} bytes | {output}");
            if (summary.result != BuildResult.Succeeded)
                throw new Exception("Android 构建失败: " + summary.result);
        }

        static string GetArg(string name)
        {
            var args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
                if (args[i] == name) return args[i + 1];
            return null;
        }
    }
}
