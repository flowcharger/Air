using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Windows.Threading;

namespace Air
{
    public class Settings
    {
        public string Language { get; set; } = "";
        public string Theme { get; set; } = "system";
        public string Engine { get; set; } = "brave";
        public bool AdBlock { get; set; } = true;
        public int AdLevel { get; set; } = 1;
        public bool BlockPopups { get; set; } = false;   // off by default, like Air for Android
        public bool BookmarkBar { get; set; } = true;
        public bool Https { get; set; } = true;
        public bool Restore { get; set; } = true;
        public bool NewsOn { get; set; } = true;
        public List<string> NewsSources { get; set; } = new List<string> { "bbc", "aljazeera", "dw", "verge" };
        public string Bg { get; set; } = "plain";
        public string BgImage { get; set; } = "";
        public bool Suggestions { get; set; } = true;
        public bool SafeSearch { get; set; } = true;
        public bool ClearOnExit { get; set; } = false;
        public bool AskLocation { get; set; } = true;
        public bool AskMedia { get; set; } = true;
        public string CustomEngine { get; set; } = "";
    }

    public class Bookmark { public string Url { get; set; } = ""; public string Title { get; set; } = ""; public long Ts { get; set; } }
    public class HistItem { public string Url { get; set; } = ""; public string Title { get; set; } = ""; public long Ts { get; set; } }
    public class Group { public string Id { get; set; } = ""; public string Name { get; set; } = "Group"; public string Color { get; set; } = "#5b8def"; public bool Collapsed { get; set; } }

    // Per-site choices, same meaning as Air for Android's Sites: 0 default/ask, 1 allow, 2 block.
    public class SiteCfg
    {
        public int Ads { get; set; }
        public int Js { get; set; }
        public int Loc { get; set; }
        public int Cam { get; set; }
        public int Mic { get; set; }
        public int Notif { get; set; }
        public int Pop { get; set; }
        public bool IsEmpty { get { return Ads == 0 && Js == 0 && Loc == 0 && Cam == 0 && Mic == 0 && Notif == 0 && Pop == 0; } }

        public int Get(string k)
        {
            switch (k) { case "ads": return Ads; case "js": return Js; case "loc": return Loc; case "cam": return Cam; case "mic": return Mic; case "notif": return Notif; case "pop": return Pop; }
            return 0;
        }
        public void Set(string k, int v)
        {
            switch (k) { case "ads": Ads = v; break; case "js": Js = v; break; case "loc": Loc = v; break; case "cam": Cam = v; break; case "mic": Mic = v; break; case "notif": Notif = v; break; case "pop": Pop = v; break; }
        }
    }

    public class SavedTab { public string Url { get; set; } = ""; public string Title { get; set; } = ""; public string Group { get; set; } = ""; }
    public class SessionData { public List<SavedTab> Tabs { get; set; } = new List<SavedTab>(); public int Active { get; set; } }

    public class Data
    {
        public Settings S { get; set; } = new Settings();
        public List<Bookmark> Bookmarks { get; set; } = new List<Bookmark>();
        public List<HistItem> History { get; set; } = new List<HistItem>();
        public List<Group> Groups { get; set; } = new List<Group>();
        public Dictionary<string, SiteCfg> Sites { get; set; } = new Dictionary<string, SiteCfg>();
        public SessionData Session { get; set; } = null;
    }

    public static class Store
    {
        public static Data D = new Data();
        public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Air");
        static string FilePath { get { return Path.Combine(Dir, "air-data.json"); } }
        static DispatcherTimer timer;

        public static void Load()
        {
            try
            {
                Directory.CreateDirectory(Dir);
                if (File.Exists(FilePath)) D = JsonSerializer.Deserialize<Data>(File.ReadAllText(FilePath)) ?? new Data();
            }
            catch { D = new Data(); }
            if (D.S == null) D.S = new Settings();
            if (D.Sites == null) D.Sites = new Dictionary<string, SiteCfg>();
        }

        public static void Save()
        {
            if (timer == null)
            {
                timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(800) };
                timer.Tick += (s, e) => { timer.Stop(); WriteNow(); };
            }
            timer.Stop(); timer.Start();
        }

        public static void WriteNow()
        {
            try
            {
                Directory.CreateDirectory(Dir);
                var tmp = FilePath + ".tmp";
                File.WriteAllText(tmp, JsonSerializer.Serialize(D));
                if (File.Exists(FilePath)) File.Delete(FilePath);
                File.Move(tmp, FilePath);
            }
            catch { }
        }

        public static SiteCfg Site(string host) { SiteCfg c; return D.Sites.TryGetValue(host ?? "", out c) ? c : new SiteCfg(); }
        public static void SetSite(string host, string key, int val)
        {
            if (string.IsNullOrEmpty(host)) return;
            SiteCfg c;
            if (!D.Sites.TryGetValue(host, out c)) { c = new SiteCfg(); D.Sites[host] = c; }
            c.Set(key, val);
            if (c.IsEmpty) D.Sites.Remove(host);
            Save();
        }
        public static void ResetSite(string host) { D.Sites.Remove(host); Save(); }
    }
}
