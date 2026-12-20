using System;
using System.Windows;
using System.Windows.Media;

namespace Air
{
    public static class Program
    {
        [STAThread]
        public static void Main(string[] args)
        {
            var app = new Application { ShutdownMode = ShutdownMode.OnMainWindowClose };
            app.DispatcherUnhandledException += (s, e) =>
            {
                try { System.IO.File.AppendAllText(System.IO.Path.Combine(Store.Dir, "crash.log"), DateTime.Now + "\n" + e.Exception + "\n\n"); } catch { }
                e.Handled = true;
            };
            Store.Load();
            if (Store.D.S.ClearOnExit) { try { System.IO.Directory.Delete(System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Air", "WebView"), true); } catch { } }
            AdBlock.Init();
            var th = Store.D.S.Theme;
            bool dark = th == "dark" || (th != "light" && SystemDark());
            C.Apply(dark);
            string first = null;
            foreach (var a in args) if (Ui.IsWeb(a)) { first = a; break; }
            var w = new MainWindow(first);
            app.Run(w);
            Store.WriteNow();
        }

        public static void ApplyTheme()
        {
            var th = Store.D.S.Theme;
            C.Apply(th == "dark" || (th != "light" && SystemDark()));
        }

        public static bool SystemDark()
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                {
                    var v = k == null ? null : k.GetValue("AppsUseLightTheme");
                    return v != null && (int)v == 0;
                }
            }
            catch { return true; }
        }
    }
}
