using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Xml.Linq;
using Microsoft.Web.WebView2.Core;

namespace Air
{
    public class HistoryStore
    {
        public void Add(string url, string title)
        {
            var h = Store.D.History;
            h.RemoveAll(x => x.Url == url);
            h.Insert(0, new HistItem { Url = url, Title = string.IsNullOrEmpty(title) ? url : title, Ts = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() });
            if (h.Count > 3000) h.RemoveRange(3000, h.Count - 3000);
            Store.Save();
        }
        public void Retitle(string url, string title, bool priv)
        {
            if (priv || string.IsNullOrEmpty(title)) return;
            var x = Store.D.History.FirstOrDefault(i => i.Url == url);
            if (x != null) { x.Title = title; Store.Save(); }
        }
        public void Clear() { Store.D.History.Clear(); Store.Save(); }
    }

    public class DownloadItem { public string Name = "", Path = ""; public long Got, Total; public string State = "going"; }

    public class DownloadList
    {
        public readonly List<DownloadItem> Items = new List<DownloadItem>();
        public event Action Changed;
        public event Action<string> Notice;

        public void Start(CoreWebView2DownloadStartingEventArgs a)
        {
            a.Handled = true;   // Air shows downloads itself instead of Edge's flyout
            string dir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
            try { Directory.CreateDirectory(dir); } catch { }
            string name = System.IO.Path.GetFileName(a.ResultFilePath);
            if (string.IsNullOrEmpty(name)) name = "download";
            string path = System.IO.Path.Combine(dir, name);
            string stem = System.IO.Path.GetFileNameWithoutExtension(name), ext = System.IO.Path.GetExtension(name);
            for (int i = 1; File.Exists(path); i++) path = System.IO.Path.Combine(dir, stem + " (" + i + ")" + ext);
            a.ResultFilePath = path;
            var item = new DownloadItem { Name = System.IO.Path.GetFileName(path), Path = path };
            Items.Insert(0, item);
            var op = a.DownloadOperation;
            op.BytesReceivedChanged += (s, e) =>
            {
                item.Got = Convert.ToInt64(op.BytesReceived);
                item.Total = Convert.ToInt64(op.TotalBytesToReceive ?? 0);
                if (Changed != null) Changed();
            };
            op.StateChanged += (s, e) =>
            {
                if (op.State == CoreWebView2DownloadState.Completed) { item.State = "completed"; if (Notice != null) Notice("Downloaded " + item.Name); }
                else if (op.State == CoreWebView2DownloadState.Interrupted) item.State = "failed";
                if (Changed != null) Changed();
            };
            if (Notice != null) Notice("Downloading " + item.Name);
            if (Changed != null) Changed();
        }

        public void Clear() { Items.RemoveAll(i => i.State != "going"); if (Changed != null) Changed(); }
    }

    public class NewsItem { public string Title, Link, Image, Source, SourceId; public DateTime Time; }

    // The same channels' own public feeds as Air for Android.
    public static class News
    {
        public static readonly Dictionary<string, string[]> Feeds = new Dictionary<string, string[]>
        {
            ["bbc"] = new[] { "BBC News", "https://feeds.bbci.co.uk/news/rss.xml" },
            ["aljazeera"] = new[] { "Al Jazeera", "https://www.aljazeera.com/xml/rss/all.xml" },
            ["dw"] = new[] { "DW", "https://rss.dw.com/rdf/rss-en-all" },
            ["guardian"] = new[] { "The Guardian", "https://www.theguardian.com/world/rss" },
            ["npr"] = new[] { "NPR", "https://feeds.npr.org/1001/rss.xml" },
            ["france24"] = new[] { "France 24", "https://www.france24.com/en/rss" },
            ["sky"] = new[] { "Sky News", "https://feeds.skynews.com/feeds/rss/world.xml" },
            ["cnn"] = new[] { "CNN", "http://rss.cnn.com/rss/edition.rss" },
            ["arabnews"] = new[] { "Arab News", "https://www.arabnews.com/rss.xml" },
            ["verge"] = new[] { "The Verge", "https://www.theverge.com/rss/index.xml" },
            ["techcrunch"] = new[] { "TechCrunch", "https://techcrunch.com/feed/" },
            ["ars"] = new[] { "Ars Technica", "https://feeds.arstechnica.com/arstechnica/index" },
        };

        static readonly HttpClient http = MakeClient();
        static HttpClient MakeClient() { var c = new HttpClient { Timeout = TimeSpan.FromSeconds(12) }; c.DefaultRequestHeaders.UserAgent.ParseAdd("Air/2.0 (desktop news)"); return c; }
        static List<NewsItem> cache = new List<NewsItem>();
        static string cacheKey = "";
        static DateTime cacheAt = DateTime.MinValue;
        public static DateTime At { get { return cacheAt; } }
        public static bool IsStale { get { return cache.Count > 0 && (DateTime.UtcNow - cacheAt).TotalMinutes > 3; } }

        static string Clean(string s)
        {
            if (s == null) return "";
            s = Regex.Replace(s, "<[^>]*>", " ");
            s = System.Net.WebUtility.HtmlDecode(s);
            return Regex.Replace(s, "\\s+", " ").Trim();
        }

        static List<NewsItem> Parse(string xml, string id)
        {
            var list = new List<NewsItem>();
            XDocument doc;
            try { doc = XDocument.Parse(xml); } catch { return list; }
            foreach (var e in doc.Descendants().Where(x => x.Name.LocalName == "item" || x.Name.LocalName == "entry"))
            {
                string title = Clean(e.Elements().FirstOrDefault(x => x.Name.LocalName == "title")?.Value);
                var le = e.Elements().FirstOrDefault(x => x.Name.LocalName == "link");
                string link = le == null ? "" : (le.Attribute("href") != null ? le.Attribute("href").Value : le.Value.Trim());
                string ds = e.Elements().FirstOrDefault(x => x.Name.LocalName == "pubDate" || x.Name.LocalName == "updated" || x.Name.LocalName == "published" || x.Name.LocalName == "date")?.Value;
                DateTime t; if (!DateTime.TryParse(ds, out t)) t = DateTime.MinValue;
                string img = "";
                foreach (var m in e.Descendants())
                {
                    var ln = m.Name.LocalName;
                    if ((ln == "content" || ln == "thumbnail") && m.Attribute("url") != null) { img = m.Attribute("url").Value; break; }
                    if (ln == "enclosure" && m.Attribute("url") != null && (m.Attribute("type")?.Value ?? "").StartsWith("image")) { img = m.Attribute("url").Value; break; }
                }
                if (img == "")
                {
                    var mm = Regex.Match(e.ToString(), "<img[^>]*src=[\"']([^\"']+)[\"']", RegexOptions.IgnoreCase);
                    if (mm.Success) img = System.Net.WebUtility.HtmlDecode(mm.Groups[1].Value);
                }
                if (img.Contains("1x1") || img.Contains("pixel") || !img.StartsWith("http")) img = "";
                link = link.Replace("http://", "https://"); img = img.Replace("http://", "https://");
                if (title.Length > 0 && link.StartsWith("https://")) list.Add(new NewsItem { Title = title, Link = link, Image = img, Time = t, Source = Feeds[id][0], SourceId = id });
            }
            return list;
        }

        public static async Task<List<NewsItem>> Fetch(List<string> ids, bool force)
        {
            ids = ids.Where(i => Feeds.ContainsKey(i)).ToList();
            string key = string.Join(",", ids);
            if (!force && cacheKey == key && (DateTime.UtcNow - cacheAt).TotalMinutes < 10 && cache.Count > 0) return cache;
            var tasks = ids.Select(async id =>
            {
                try { var xml = await http.GetStringAsync(Feeds[id][1]); return Parse(xml, id).Take(8).ToList(); }
                catch { return new List<NewsItem>(); }
            }).ToList();
            var lists = await Task.WhenAll(tasks);
            var merged = new List<NewsItem>();
            for (int i = 0; merged.Count < 48 && lists.Any(l => i < l.Count); i++)
                foreach (var l in lists) if (i < l.Count) merged.Add(l[i]);
            if (merged.Count > 0) { cache = merged; cacheKey = key; cacheAt = DateTime.UtcNow; }
            return cache;
        }

        public static string Ago(DateTime t)
        {
            if (t == DateTime.MinValue) return "";
            long m = (long)(DateTime.Now - t.ToLocalTime()).TotalMinutes;
            if (m < 1) return "just now";
            if (m < 60) return m == 1 ? "1 minute ago" : m + " minutes ago";
            if (m < 60 * 24) return m < 120 ? "1 hour ago" : (m / 60) + " hours ago";
            return (m / (60 * 24)) + " days ago";
        }
    }

    public static class BookmarkIo
    {
        public static string ToHtml(List<Bookmark> list)
        {
            var sb = new System.Text.StringBuilder();
            long now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            sb.Append("<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">\n<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n    <DT><H3 ADD_DATE=\"" + now + "\" PERSONAL_TOOLBAR_FOLDER=\"true\">Air</H3>\n    <DL><p>\n");
            foreach (var b in list)
                sb.Append("        <DT><A HREF=\"" + System.Net.WebUtility.HtmlEncode(b.Url) + "\" ADD_DATE=\"" + (b.Ts / 1000) + "\">" + System.Net.WebUtility.HtmlEncode(string.IsNullOrEmpty(b.Title) ? b.Url : b.Title) + "</A>\n");
            sb.Append("    </DL><p>\n</DL><p>\n");
            return sb.ToString();
        }

        public static List<Bookmark> FromHtml(string text)
        {
            var list = new List<Bookmark>();
            var seen = new HashSet<string>();
            foreach (Match m in Regex.Matches(text, "<a\\s([^>]*)>([\\s\\S]*?)</a>", RegexOptions.IgnoreCase))
            {
                var h = Regex.Match(m.Groups[1].Value, "href\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", RegexOptions.IgnoreCase);
                if (!h.Success) continue;
                string url = System.Net.WebUtility.HtmlDecode(h.Groups[1].Success ? h.Groups[1].Value : h.Groups[2].Value);
                if (!Ui.IsWeb(url) || !seen.Add(url)) continue;
                var ad = Regex.Match(m.Groups[1].Value, "add_date\\s*=\\s*\"?(\\d+)", RegexOptions.IgnoreCase);
                long ts = ad.Success ? long.Parse(ad.Groups[1].Value) * 1000 : DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                string title = System.Net.WebUtility.HtmlDecode(Regex.Replace(m.Groups[2].Value, "<[^>]*>", "")).Trim();
                list.Add(new Bookmark { Url = url, Title = title.Length > 0 ? title : url, Ts = ts });
            }
            return list;
        }
    }
}
