using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Microsoft.Win32;

namespace Air
{
    public partial class MainWindow
    {
        Grid sheetLayer;
        StackPanel sheetBody;
        TextBlock sheetTitle;
        StackPanel sheetActions;
        string sheetKind = "";

        public static readonly string[][] Langs = {
            new[]{"en","English"}, new[]{"ar","العربية"}, new[]{"es","Español"}, new[]{"fr","Français"}, new[]{"de","Deutsch"},
            new[]{"pt-BR","Português (Brasil)"}, new[]{"ru","Русский"}, new[]{"tr","Türkçe"}, new[]{"hi","हिन्दी"}, new[]{"ur","اردو"},
            new[]{"fa","فارسی"}, new[]{"id","Bahasa Indonesia"}, new[]{"it","Italiano"}, new[]{"nl","Nederlands"}, new[]{"ja","日本語"},
            new[]{"ko","한국어"}, new[]{"zh-CN","中文 (简体)"}, new[]{"bn","বাংলা"}, new[]{"pl","Polski"}, new[]{"sw","Kiswahili"} };

        static string LangName(string code) { var l = Langs.FirstOrDefault(x => x[0] == code); return l == null ? code : l[1]; }

        void BuildSheet()
        {
            sheetLayer = new Grid { Visibility = Visibility.Collapsed };
            sheetLayer.SetResourceReference(Panel.BackgroundProperty, "BG");
            Grid.SetRow(sheetLayer, 6);
            sheetLayer.RowDefinitions.Add(new RowDefinition { Height = new GridLength(64) });
            sheetLayer.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            var head = new Grid { Margin = new Thickness(20, 0, 20, 0) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var back = Btn.Icon("back", 44, 44, 22, 22); back.Click += () => CloseSheet();
            head.Children.Add(back);
            sheetTitle = Ui.Txt("", 20, "INK", true); sheetTitle.VerticalAlignment = VerticalAlignment.Center; sheetTitle.Margin = new Thickness(8, 0, 0, 0);
            Grid.SetColumn(sheetTitle, 1); head.Children.Add(sheetTitle);
            sheetActions = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(sheetActions, 2); head.Children.Add(sheetActions);
            sheetLayer.Children.Add(head);
            var sv = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            Grid.SetRow(sv, 1);
            sheetBody = new StackPanel { Width = 760, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 40) };
            sv.Content = sheetBody;
            sheetLayer.Children.Add(sv);
            root.Children.Add(sheetLayer);
        }

        void OpenSheet(string kind)
        {
            CloseMenus(); CloseFind();
            sheetKind = kind;
            sheetLayer.Visibility = Visibility.Visible;
            overviewLayer.Visibility = Visibility.Collapsed;
            UpdateViews();
            RenderSheet();
        }

        void CloseSheet()
        {
            CloseSheetQuiet();
            if (active != null && active.Home) RenderHome();
            else if (active != null && active.Wv != null) active.Wv.Focus();
        }

        void CloseSheetQuiet() { if (sheetLayer != null) { sheetLayer.Visibility = Visibility.Collapsed; sheetKind = ""; UpdateViews(); } }

        void RenderSheet()
        {
            sheetBody.Children.Clear(); sheetActions.Children.Clear();
            switch (sheetKind)
            {
                case "history": SheetHistory(); break;
                case "bookmarks": SheetBookmarks(); break;
                case "downloads": SheetDownloads(); break;
                case "recent": SheetRecent(); break;
                case "settings": SheetSettings(); break;
            }
        }

        Border Empty(string text)
        {
            var b = new Border { Margin = new Thickness(0, 80, 0, 0), HorizontalAlignment = HorizontalAlignment.Center };
            b.Child = Ui.Txt(text, 16, "MUTED");
            return b;
        }

        Btn ActBtn(string text, Action a)
        {
            var b = W.Pill(text, false, a); b.Margin = new Thickness(0, 0, 4, 0); return b;
        }

        void SheetHistory()
        {
            sheetTitle.Text = "History";
            sheetActions.Children.Add(ActBtn("Clear all", () => { History.Clear(); RenderSheet(); }));
            var list = Store.D.History.AsEnumerable().Reverse().Take(300).ToList();
            if (list.Count == 0) { sheetBody.Children.Add(Empty("No history yet")); return; }
            string lastDay = "";
            foreach (var h in list)
            {
                var d = DateTimeOffset.FromUnixTimeMilliseconds(h.Ts).LocalDateTime;
                string day = d.Date == DateTime.Today ? "Today" : d.Date == DateTime.Today.AddDays(-1) ? "Yesterday" : d.ToString("dddd, d MMMM");
                if (day != lastDay) { sheetBody.Children.Add(W.Heading(day)); lastDay = day; }
                var it = h;
                var x = Btn.Icon("close", 32, 32, 16, 16); x.Click += () => { Store.D.History.Remove(it); Store.Save(); RenderSheet(); };
                sheetBody.Children.Add(W.Row("recent", string.IsNullOrEmpty(h.Title) ? Ui.HostOf(h.Url) : h.Title, Ui.Pretty(h.Url) + "  ·  " + d.ToString("HH:mm"), x, () => { CloseSheetQuiet(); Navigate(it.Url); }, 58));
            }
        }

        void SheetBookmarks()
        {
            sheetTitle.Text = "Bookmarks";
            if (Store.D.Bookmarks.Count == 0) { sheetBody.Children.Add(Empty("No bookmarks yet. Press Ctrl+D on a page.")); return; }
            foreach (var b in Store.D.Bookmarks.ToList())
            {
                var it = b;
                var x = Btn.Icon("trash", 32, 32, 18, 16); x.Click += () => { Store.D.Bookmarks.Remove(it); Store.Save(); RebuildBookmarkBar(); SyncChrome(); RenderSheet(); };
                sheetBody.Children.Add(W.Row("bookmark", string.IsNullOrEmpty(b.Title) ? Ui.HostOf(b.Url) : b.Title, Ui.Pretty(b.Url), x, () => { CloseSheetQuiet(); Navigate(it.Url); }, 58));
            }
        }

        static string Size(long n)
        {
            if (n <= 0) return "";
            if (n < 1024 * 1024) return (n / 1024) + " KB";
            return Math.Round(n / 1048576.0, 1) + " MB";
        }

        void SheetDownloads()
        {
            sheetTitle.Text = "Downloads";
            sheetActions.Children.Add(ActBtn("Clear list", () => { Downloads.Clear(); RenderSheet(); }));
            if (Downloads.Items.Count == 0) { sheetBody.Children.Add(Empty("No downloads")); return; }
            foreach (var d in Downloads.Items.AsEnumerable().Reverse())
            {
                var it = d;
                string sub = d.State == "going" ? "Downloading… " + Size(d.Got) + (d.Total > 0 ? " of " + Size(d.Total) : "") : d.State == "done" ? "Done  ·  " + Size(d.Total > 0 ? d.Total : d.Got) : "Failed";
                sheetBody.Children.Add(W.Row("download", d.Name, sub, null, () =>
                {
                    if (it.State == "done" && System.IO.File.Exists(it.Path)) { try { System.Diagnostics.Process.Start("explorer.exe", "/select,\"" + it.Path + "\""); } catch { } }
                }, 60));
            }
        }

        void SheetRecent()
        {
            sheetTitle.Text = "Recent tabs";
            if (closed.Count == 0) { sheetBody.Children.Add(Empty("No recently closed tabs")); return; }
            foreach (var c in closed.ToList())
            {
                var it = c;
                sheetBody.Children.Add(W.Row("recent", string.IsNullOrEmpty(c.Title) ? Ui.HostOf(c.Url) : c.Title, Ui.Pretty(c.Url), null, () => { closed.Remove(it); CloseSheetQuiet(); NewTab(it.Url, null, null, true, it.Group); }, 58));
            }
        }

        // ---------- settings ----------
        AirSwitch Sw(bool v, Action<bool> on) { var s = new AirSwitch(v); s.Toggled += on; return s; }

        void Sect(string title, params FrameworkElement[] rows)
        {
            sheetBody.Children.Add(W.Heading(title));
            var card = W.CardBox();
            var sp = new StackPanel();
            for (int i = 0; i < rows.Length; i++) { if (i > 0) sp.Children.Add(W.Sep(16)); sp.Children.Add(rows[i]); }
            card.Child = sp;
            sheetBody.Children.Add(card);
        }

        FrameworkElement Choice(string icon, string title, string current, Action open)
        {
            var t = Ui.Txt(current, 13.5, "MUTED");
            return W.Row(icon, title, null, t, open, 56, false);
        }

        void SheetSettings()
        {
            sheetTitle.Text = "Settings";
            var S = Store.D.S;
            Sect("General",
                Choice("globe", "Language", LangName(S.Language), () => ShowLanguagePicker(() => { Store.D.S.Language = langChoice; Store.Save(); foreach (var t in tabs) t.Dispose(); var keep = tabs.ToList(); tabs.Clear(); active = null; foreach (var k in keep) NewTab(k.Url, k.Priv, null, false); var v = Visible.ToList(); if (v.Count > 0) Activate(v[0]); else NewTab(""); OpenSheet("settings"); }, true)),
                Choice("palette", "Theme", S.Theme == "dark" ? "Dark" : S.Theme == "light" ? "Light" : "System", () => Pick("Theme", new[] { new[] { "system", "System" }, new[] { "light", "Light" }, new[] { "dark", "Dark" } }, S.Theme, v => { S.Theme = v; Store.Save(); Program.ApplyTheme(); RenderSheet(); })),
                Choice("search", "Search engine", Engines.ContainsKey(S.Engine) ? Engines[S.Engine][0] : "Brave Search", () => Pick("Search engine", Engines.Select(e => new[] { e.Key, e.Value[0] }).ToArray(), S.Engine, v => { S.Engine = v; Store.Save(); RenderSheet(); })),
                W.Row("recent", "Restore tabs on start", null, Sw(S.Restore, on => { S.Restore = on; Store.Save(); }), null),
                W.Row("bookmark", "Show bookmark bar", null, Sw(S.BookmarkBar, on => { S.BookmarkBar = on; Store.Save(); ApplyBookmarkBar(); }), null));
            Sect("Privacy and security",
                W.Row("shield", "Air Block", "Blocks ads and trackers in every page", Sw(S.AdBlock, on => { S.AdBlock = on; Store.Save(); foreach (var t in tabs) t.RefreshScript(); }), null),
                W.Row("lock", "Always use HTTPS", "Typed addresses start with https://", Sw(S.Https, on => { S.Https = on; Store.Save(); }), null),
                W.Row("shield", "Block pop-ups and redirects", "Off by default. You can also set this per site with the gear.", Sw(S.BlockPopups, on => { S.BlockPopups = on; Store.Save(); }), null),
                W.Row("trash", "Clear browsing data", "History, cookies and cache", null, () => ClearData(), 60, true));
            Sect("Start page",
                W.Row("globe", "Show news", "From each outlet's own public feed", Sw(S.NewsOn, on => { S.NewsOn = on; Store.Save(); }), null),
                Choice("image", "Background", S.Bg == "plain" ? "Plain" : S.Bg == "picture" ? "Picture" : char.ToUpper(S.Bg[0]) + S.Bg.Substring(1), () => Pick("Background", new[] { new[] { "plain", "Plain" }, new[] { "gold", "Gold" }, new[] { "blush", "Blush" }, new[] { "sage", "Sage" }, new[] { "sky", "Sky" }, new[] { "picture", "Picture…" } }, S.Bg, v =>
                {
                    if (v == "picture")
                    {
                        var dlg = new OpenFileDialog { Filter = "Images|*.jpg;*.jpeg;*.png;*.bmp;*.webp" };
                        if (dlg.ShowDialog() == true) { S.BgImage = dlg.FileName; S.Bg = "picture"; }
                    }
                    else S.Bg = v;
                    Store.Save(); RenderSheet();
                })),
                NewsSources());
            Sect("Bookmarks",
                W.Row("download", "Import bookmarks", "From an HTML file exported by any browser", null, () => ImportBookmarks(), 60, true),
                W.Row("share", "Export bookmarks", "Save as an HTML file", null, () => ExportBookmarks(), 60, true));
            Sect("About",
                W.Row("logo", "Air for Windows", "Chromium engine through Microsoft WebView2. Version 2.0", null, null, 60));
        }

        FrameworkElement NewsSources()
        {
            var wp = new WrapPanel { Margin = new Thickness(16, 8, 16, 12) };
            foreach (var f in News.Feeds)
            {
                var id = f.Key;
                bool on = Store.D.S.NewsSources.Contains(id);
                var pill = W.Pill(f.Value[0], on, () =>
                {
                    if (Store.D.S.NewsSources.Contains(id)) Store.D.S.NewsSources.Remove(id); else Store.D.S.NewsSources.Add(id);
                    Store.Save(); RenderSheet();
                });
                pill.Margin = new Thickness(0, 0, 8, 8);
                wp.Children.Add(pill);
            }
            var box = new StackPanel();
            var h = Ui.Txt("News sources", 15, "INK", true); h.Margin = new Thickness(16, 12, 0, 0);
            box.Children.Add(h); box.Children.Add(wp);
            return box;
        }

        void Pick(string title, string[][] opts, string cur, Action<string> chosen)
        {
            var p = new StackPanel();
            foreach (var o in opts)
            {
                var key = o[0];
                p.Children.Add(W.Row(key == cur ? "check" : null, o[1], null, null, () => { ctxCard.Close(); chosen(key); }, 48));
            }
            OpenCtx(sheetTitle, p, 300);
        }

        void ImportBookmarks()
        {
            var dlg = new OpenFileDialog { Filter = "Bookmarks|*.html;*.htm" };
            if (dlg.ShowDialog() != true) return;
            try
            {
                var list = BookmarkIo.FromHtml(System.IO.File.ReadAllText(dlg.FileName));
                int n = 0;
                foreach (var b in list) if (!Store.D.Bookmarks.Any(x => x.Url == b.Url)) { Store.D.Bookmarks.Add(b); n++; }
                Store.Save(); RebuildBookmarkBar(); Toast("Imported " + n + " bookmarks");
            }
            catch { Toast("Couldn't read that file"); }
        }

        void ExportBookmarks()
        {
            var dlg = new SaveFileDialog { Filter = "Bookmarks|*.html", FileName = "air-bookmarks.html" };
            if (dlg.ShowDialog() != true) return;
            try { System.IO.File.WriteAllText(dlg.FileName, BookmarkIo.ToHtml(Store.D.Bookmarks)); Toast("Bookmarks exported"); }
            catch { Toast("Couldn't save the file"); }
        }

        // ---------- first-run language picker ----------
        Grid langLayer;
        bool langOpen;
        string langChoice = "en";
        Action langDone;

        void BuildLanguageLayer(Grid outer)
        {
            langLayer = new Grid { Visibility = Visibility.Collapsed };
            langLayer.SetResourceReference(Panel.BackgroundProperty, "BG");
            outer.Children.Add(langLayer);
        }

        void ShowLanguagePicker(Action done, bool cancellable = false)
        {
            langOpen = true; langDone = done;
            if (string.IsNullOrEmpty(langChoice)) langChoice = "en";
            UpdateViews();
            langLayer.Children.Clear();
            var sv = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            var col = new StackPanel { Width = 700, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 40, 0, 40) };
            var logo = new System.Windows.Controls.Image { Source = new System.Windows.Media.Imaging.BitmapImage(new Uri("pack://application:,,,/Assets/logo.png", UriKind.Absolute)), Width = 72, Height = 72, HorizontalAlignment = HorizontalAlignment.Center };
            col.Children.Add(logo);
            var h = Ui.Txt("Choose your language", 26, "INK", true); h.HorizontalAlignment = HorizontalAlignment.Center; h.Margin = new Thickness(0, 14, 0, 4); col.Children.Add(h);
            var sub = Ui.Txt("Websites and the Air translator will use it. You can change it later in Settings.", 13.5, "MUTED"); sub.HorizontalAlignment = HorizontalAlignment.Center; sub.Margin = new Thickness(0, 0, 0, 22); col.Children.Add(sub);
            var wp = new WrapPanel { HorizontalAlignment = HorizontalAlignment.Center };
            foreach (var l in Langs)
            {
                var code = l[0];
                var b = new Btn(code == langChoice ? "ACCENT" : "SOFT", "SHADE", 18) { Width = 220, Height = 52, Margin = new Thickness(5) };
                var t = Ui.Txt(l[1], 15, code == langChoice ? "WHITE" : "INK", true); t.HorizontalAlignment = HorizontalAlignment.Center; t.VerticalAlignment = VerticalAlignment.Center;
                b.Child = t;
                b.Click += () => { langChoice = code; ShowLanguagePicker(done, cancellable); };
                wp.Children.Add(b);
            }
            col.Children.Add(wp);
            var go = new Btn("ACCENT", "ACCENT", 24) { Height = 48, Width = 240, Margin = new Thickness(0, 28, 0, 0), HorizontalAlignment = HorizontalAlignment.Center };
            var gt = Ui.Txt("Continue", 16, "WHITE", true); gt.HorizontalAlignment = HorizontalAlignment.Center; gt.VerticalAlignment = VerticalAlignment.Center; go.Child = gt;
            go.Click += () => { langLayer.Visibility = Visibility.Collapsed; langOpen = false; UpdateViews(); if (langDone != null) langDone(); };
            col.Children.Add(go);
            if (cancellable)
            {
                var c = new Btn(null, "HOVER", 20) { Height = 40, Width = 160, Margin = new Thickness(0, 8, 0, 0), HorizontalAlignment = HorizontalAlignment.Center };
                var ct = Ui.Txt("Cancel", 14, "MUTED"); ct.HorizontalAlignment = HorizontalAlignment.Center; ct.VerticalAlignment = VerticalAlignment.Center; c.Child = ct;
                c.Click += () => { langLayer.Visibility = Visibility.Collapsed; langOpen = false; UpdateViews(); };
                col.Children.Add(c);
            }
            sv.Content = col;
            langLayer.Children.Add(sv);
            langLayer.Visibility = Visibility.Visible;
        }
    }
}
