using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using Microsoft.Win32;

namespace SjsjHost
{
    public static class FlashHelper
    {
        private const string Clsid = "{D27CDB6E-AE6D-11cf-96B8-444553540000}";
        private const string UserRegPath = @"Software\Classes\CLSID\" + Clsid + @"\InprocServer32";
        private const string OcxResourceName = "SjsjHost.Flash32_34_0_0_380.ocx";
        private const string IconResourceName = "SjsjHost.icon.ico";

        public static string OcxFolder { get; set; } = AppDomain.CurrentDomain.BaseDirectory;

        public static void EnsureRegistered()
        {
            string ocxPath = Path.Combine(OcxFolder, "Flash32_34_0_0_380.ocx");
            if (!File.Exists(ocxPath))
            {
                string[] search = {
                    Path.Combine(OcxFolder, "..", "Flash32_34_0_0_380.ocx"),
                    Path.Combine(OcxFolder, "..", "..", "Flash32_34_0_0_380.ocx"),
                    Path.Combine(OcxFolder, "..", "..", "..", "Flash32_34_0_0_380.ocx"),
                };
                foreach (var s in search)
                {
                    string full = Path.GetFullPath(s);
                    if (File.Exists(full)) { ocxPath = full; break; }
                }
            }

            if (!File.Exists(ocxPath))
                ocxPath = ExtractOcxFromResource();

            if (!File.Exists(ocxPath))
                return;

            string sysFlash = GetRegistryValue(Registry.LocalMachine, @"SOFTWARE\Wow6432Node\Classes\CLSID\" + Clsid + @"\InprocServer32");
            string userFlash = GetRegistryValue(Registry.CurrentUser, UserRegPath);

            if (!string.IsNullOrEmpty(sysFlash) && File.Exists(sysFlash))
                return;

            if (userFlash == ocxPath)
                return;

            try
            {
                var proc = Process.Start(new ProcessStartInfo
                {
                    FileName = "regsvr32",
                    Arguments = $"/s \"{ocxPath}\"",
                    WindowStyle = ProcessWindowStyle.Hidden,
                    CreateNoWindow = true
                });
                proc?.WaitForExit(5000);

                if (proc == null || proc.ExitCode != 0)
                    RegisterViaRegistry(ocxPath);
            }
            catch
            {
                RegisterViaRegistry(ocxPath);
            }
        }

        public static Icon LoadIconFromResource()
        {
            try
            {
                var asm = Assembly.GetExecutingAssembly();
                using (var stream = asm.GetManifestResourceStream(IconResourceName))
                {
                    if (stream != null)
                    {
                        var icon = new Icon(stream);
                        return icon;
                    }
                }
            }
            catch { }
            return null;
        }

        private static string ExtractOcxFromResource()
        {
            try
            {
                var asm = Assembly.GetExecutingAssembly();
                using (var stream = asm.GetManifestResourceStream(OcxResourceName))
                {
                    if (stream != null)
                    {
                        string tempPath = Path.Combine(Path.GetTempPath(), "SjsjHost");
                        Directory.CreateDirectory(tempPath);
                        string ocxPath = Path.Combine(tempPath, "Flash32_34_0_0_380.ocx");
                        if (!File.Exists(ocxPath))
                        {
                            using (var fs = new FileStream(ocxPath, FileMode.Create, FileAccess.Write))
                                stream.CopyTo(fs);
                        }
                        return ocxPath;
                    }
                }
            }
            catch { }
            return null;
        }

        public static void CleanupRegistration()
        {
            string sysFlash = GetRegistryValue(Registry.LocalMachine, @"SOFTWARE\Wow6432Node\Classes\CLSID\" + Clsid + @"\InprocServer32");
            if (string.IsNullOrEmpty(sysFlash) || !File.Exists(sysFlash))
            {
                try { Registry.CurrentUser.DeleteSubKeyTree(@"Software\Classes\CLSID\" + Clsid, false); } catch { }
            }
        }

        private static void RegisterViaRegistry(string ocxPath)
        {
            string basePath = @"Software\Classes\CLSID\" + Clsid;
            using (var key = Registry.CurrentUser.CreateSubKey($@"{basePath}\InprocServer32"))
            {
                if (key != null)
                {
                    key.SetValue(null, ocxPath);
                    key.SetValue("ThreadingModel", "Both");
                }
            }
            using (var key = Registry.CurrentUser.CreateSubKey($@"{basePath}\ProgID"))
            {
                if (key != null)
                    key.SetValue(null, "ShockwaveFlash.ShockwaveFlash");
            }
        }

        private static string GetRegistryValue(RegistryKey root, string subPath)
        {
            try
            {
                using (var key = root.OpenSubKey(subPath))
                {
                    return key?.GetValue(null) as string;
                }
            }
            catch { return null; }
        }
    }
}
