using System;
using System.IO;
using Microsoft.Win32;
using System.Windows.Forms;

namespace SjsjHost
{
    static class Program
    {
        [STAThread]
        static void Main()
        {
            SetBrowserEmulation();
            FlashHelper.EnsureRegistered();

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            using (var login = new LoginForm())
            {
                if (login.ShowDialog() != DialogResult.OK)
                    return;

                File.AppendAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, $"login_{login.Username}.log"),
                    $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] login ok\r\n");

                Application.Run(new MainForm(login.Username, login.Username, login.Cookies));
            }
        }

        static void SetBrowserEmulation()
        {
            try
            {
                string keyPath = @"Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION";
                using (var key = Registry.CurrentUser.CreateSubKey(keyPath))
                {
                    if (key != null)
                    {
                        key.SetValue(Path.GetFileName(Application.ExecutablePath), 11001, RegistryValueKind.DWord);
                        key.SetValue("dotnet.exe", 11001, RegistryValueKind.DWord);
                    }
                }
            }
            catch { }
        }
    }
}
