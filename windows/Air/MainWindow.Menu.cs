using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Air
{
    public partial class MainWindow
    {
        PopCard siteCard;
        bool desktopMode;
        bool siteChanged;
        string siteHost = "";

        // ---------- main menu ----------
        void ShowMenu()
        {
            if (menuCard != null && menuCard.IsOpen) { menuCard.Close(); return; }
            CloseMenus();
            menuCard = new PopCard(330);
            var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, MaxHeight = Math.Max(300, ActualHeight - 120) };
            var p = new StackPanel();
            var tiles = new Grid { Margin = new Thickness(0, 0, 0, 6) };
            string[][] tl = { new[] { "newtab", "New tab" }, new[] { "eye_off", "Private" }, new[] { "bookmark", "Bookmarks" }, new[] { "history", "History" } };
            Action[] acts = {
                () => NewTab(""), () => NewTab("", true), () => OpenSheet("bookmarks"), () => OpenSheet("history") };
            for (int i = 0; i < 4; i++)
            {
                tiles.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                var a = acts[i];
                var t = new Btn("TILE", "SHADE", 16) { Height = 74, Margin = new Thickness(3) };
                var sp = new StackPanel { VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
                var ic = Ui.Icon(tl[i][0], 24); ic.HorizontalAlignment = HorizontalAlignment.Center; sp.Children.Add(ic);
                var tx = Ui.Txt(tl[i][1], 11.5); tx.HorizontalAlignment = HorizontalAlignment.Center; tx.Margin = new Thickness(0, 6, 0, 0); sp.Children.Add(tx);
                t.Child = sp; t.Click += () => { menuCard.Close(); a(); };
                Grid.SetColumn(t, i); tiles.Children.Add(t);
            }
            p.Children.Add(tiles);

            Action<string, string, Action> item = (ic, text, act) => p.Children.Add(W.Item(ic, text, () => { menuCard.Close(); act(); }));
            var t0 = active;
            bool page = t0 != null && !t0.Home && Ui.IsWeb(t0.Url);
            item("group", t0 != null && t0.GroupId != "" ? "Tab group..." : "Add tab to group...", () => { if (active != null && !active.Priv) NewGroupWith(active); else Toast("Open a normal tab first"); });
            item("copy", "Duplicate tab", () => { if (active != null && !active.Home && Ui.IsWeb(active.Url)) NewTab(active.Url, active.Priv, active, true, active.GroupId); else Toast("Open a page first"); });
            item("close", "Close other tabs", () =>
            {
                var keep = active; var others = Visible.Where(x => x != keep).ToList();
                foreach (var o in others) CloseTab(o, true);
                if (keep != null) Activate(keep);
                Toast(others.Count == 0 ? "No other tabs" : "Closed " + others.Count + " tabs");
            });
            p.Children.Add(W.Sep());
            item("download", "Downloads", () => OpenSheet("downloads"));
            item("recent", "Recent tabs", () => OpenSheet("recent"));
            item("trash", "Clear browsing data", () => ClearData());
            if (closed.Count > 0) item("newtab", "Reopen closed tab", () => ReopenClosed());
            p.Children.Add(W.Sep());
            bool saved = t0 != null && Store.D.Bookmarks.Any(x => x.Url == t0.Url);
            item("bookmark", saved ? "Remove bookmark" : "Bookmark page", () => ToggleBookmark());
            item("camera", "Save screenshot", () => Screenshot());
            item("file", "Save as PDF", () => SavePdf());
            if (page) item("globe", "Translate page", () => Navigate("https://translate.google.com/translate?sl=auto&tl=" + (Store.D.S.Language.Length >= 2 ? Store.D.S.Language : "en") + "&u=" + Uri.EscapeDataString(active.Url)));
            item("search", "Find in page", () => OpenFind());
            item("copy", "Copy link", () => { if (page) { try { Clipboard.SetText(active.Url); Toast("Link copied"); } catch { } } else Toast("Open a page first"); });
            item("share", "Share page", () => { if (page) { try { Clipboard.SetText(active.Url); Toast("Link copied to share"); } catch { } } else Toast("Open a page first"); });

            // zoom row
            var zr = new Grid { Margin = new Thickness(14, 0, 4, 0), Height = 48 };
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var zi = Ui.Icon("zoom", 22); zi.Margin = new Thickness(0, 0, 16, 0); zi.VerticalAlignment = VerticalAlignment.Center; zr.Children.Add(zi);
            var zl = Ui.Txt("Zoom", 15.5); zl.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(zl, 1); zr.Children.Add(zl);
            var zb = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; Grid.SetColumn(zb, 2);
            var zt = Ui.Txt(Math.Round((t0 == null ? 1 : t0.Zoom) * 100) + "%", 13); zt.Width = 46; zt.TextAlignment = TextAlignment.Center; zt.VerticalAlignment = VerticalAlignment.Center;
            Func<string, Btn> step = lab => { var sb = new Btn("SOFT", "SHADE", 16) { Width = 34, Height = 34 }; var tx = Ui.Txt(lab, 20, "INK", true); tx.HorizontalAlignment = HorizontalAlignment.Center; tx.VerticalAlignment = VerticalAlignment.Center; sb.Child = tx; return sb; };
            var zm = step("\u2212"); var zp = step("+");
            zm.Click += () => { if (active != null) { active.SetZoom(Math.Max(0.25, Math.Round(active.Zoom * 10 - 1) / 10)); zt.Text = Math.Round(active.Zoom * 100) + "%"; SyncChrome(); } };
            zp.Click += () => { if (active != null) { active.SetZoom(Math.Min(5, Math.Round(active.Zoom * 10 + 1) / 10)); zt.Text = Math.Round(active.Zoom * 100) + "%"; SyncChrome(); } };
            zb.Children.Add(zm); zb.Children.Add(zt); zb.Children.Add(zp); zr.Children.Add(zb);
            p.Children.Add(zr);
            p.Children.Add(W.Sep());
            item("tune", "Settings", () => OpenSheet("settings"));
            scroll.Content = p;
            menuCard.SetContent(scroll);
            menuCard.ShowBelowRight(btnMenu);
        }

        async void Screenshot()
        {
            if (active == null || !active.Ready) return;
            try
            {
                var dir = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
                var path = System.IO.Path.Combine(dir, "Air-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".png");
                using (var fs = System.IO.File.Create(path))
                    await active.Wv.CoreWebView2.CapturePreviewAsync(Microsoft.Web.WebView2.Core.CoreWebView2CapturePreviewImageFormat.Png, fs);
                Toast("Screenshot saved in Pictures");
            }
            catch (Exception e) { Toast("Screenshot failed: " + e.Message); }
        }

        async void SavePdf()
        {
            if (active == null || !active.Ready) return;
            try
            {
                var dir = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
                var path = System.IO.Path.Combine(dir, "Air-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".pdf");
                await active.Wv.CoreWebView2.PrintToPdfAsync(path);
                Toast("PDF saved in Documents");
            }
            catch (Exception e) { Toast("PDF failed: " + e.Message); }
        }

        async void ClearData()
        {
            try
            {
                var t = tabs.FirstOrDefault(x => x.Ready && !x.Priv);
                if (t != null) await t.Wv.CoreWebView2.Profile.ClearBrowsingDataAsync();
                Store.D.History.Clear(); Store.Save();
                Toast("Browsing data cleared");
            }
            catch (Exception e) { Toast("Couldn't clear: " + e.Message); }
        }

        // ---------- gear: site panel (ported from SitePanel.kt) ----------
        string siteKey = "main";

        void ShowSitePanel()
        {
            var t = active;
            if (siteCard != null && siteCard.IsOpen) { siteCard.Close(); return; }
            CloseMenus();
            if (t == null || t.Home || !Ui.IsWeb(t.Url)) { Toast("Open a website to see its status"); return; }
            siteHost = t.PageHost.Length > 0 ? t.PageHost : Ui.HostOf(t.Url);
            siteChanged = false; siteKey = "main";
            siteCard = new PopCard(364);
            siteCard.Card.CornerRadius = new CornerRadius(14);
            siteCard.Card.Padding = new Thickness(0);
            siteCard.Card.ClipToBounds = true;
            siteCard.Closed += () =>
            {
                btnGear.Background = Brushes.Transparent;
                if (siteChanged && active != null && active.Ready) { siteChanged = false; active.RefreshScript(); active.Wv.CoreWebView2.Reload(); }
            };
            RenderSitePage();
            btnGear.SetResourceReference(Border.BackgroundProperty, "SHADE");
            siteCard.ShowBelowLeft(btnGear);
        }

        void SiteGo(string key) { siteKey = key; RenderSitePage(); }

        void RenderSitePage()
        {
            var col = new StackPanel { Margin = new Thickness(4, 4, 4, 6) };
            var t = active; var host = siteHost;
            if (t == null) return;
            if (siteKey == "shields") SiteShields(col, t, host);
            else if (siteKey == "perms") SitePermsPage(col, host);
            else if (siteKey.StartsWith("perm:")) SitePerm(col, siteKey.Substring(5), host);
            else SiteMain(col, t, host);
            var sv = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, MaxHeight = Math.Max(300, ActualHeight - 190), Content = col };
            siteCard.SetContent(sv);
        }

        Border SiteDivider(double left)
        {
            var d = new Border { Height = 0.5, Margin = new Thickness(left, 0, 0, 0) };
            d.Background = new SolidColorBrush(C.Dark ? Color.FromArgb(0x33, 255, 255, 255) : Color.FromArgb(0x26, 0, 0, 0));
            return d;
        }

        Btn SiteRow(string icon, string title, string sub, FrameworkElement trailing, string goKey, Action click = null)
        {
            var r = new Btn(null, "HOVER", 0) { MinHeight = 62 };
            var g = new Grid { Margin = new Thickness(16, 8, 14, 8) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var chip = new Border { Width = 36, Height = 36, CornerRadius = new CornerRadius(12), Margin = new Thickness(0, 0, 14, 0), VerticalAlignment = VerticalAlignment.Center };
            chip.SetResourceReference(Border.BackgroundProperty, "SOFT");
            var ic = Ui.Icon(icon, 20); ic.HorizontalAlignment = HorizontalAlignment.Center; ic.VerticalAlignment = VerticalAlignment.Center;
            chip.Child = ic; g.Children.Add(chip);
            var st = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            st.Children.Add(Ui.Txt(title, 15.5));
            if (sub != null) { var sb = Ui.Txt(sub, 12.5, "MUTED"); sb.TextWrapping = TextWrapping.Wrap; sb.TextTrimming = TextTrimming.None; st.Children.Add(sb); }
            Grid.SetColumn(st, 1); g.Children.Add(st);
            FrameworkElement end = trailing;
            if (end == null && goKey != null) end = Ui.Txt("\u203A", 22, "MUTED");
            if (end != null) { end.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(end, 2); g.Children.Add(end); }
            r.Child = g;
            if (goKey != null) r.Click += () => SiteGo(goKey);
            else if (click != null) r.Click += click;
            return r;
        }

        AirSwitch SiteSwitch(bool on, Action<bool> change)
        {
            var sw = new AirSwitch(on);
            sw.Toggled += v => { var tm = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(190) }; tm.Tick += (s, e) => { tm.Stop(); change(v); }; tm.Start(); };
            return sw;
        }

        void SiteInfo(StackPanel col, string title, string body)
        {
            var b = new StackPanel { Margin = new Thickness(20, 12, 18, 6) };
            if (title.Length > 0) b.Children.Add(Ui.Txt(title, 15.5, "INK", true));
            var t = Ui.Txt(body, 13.5, "MUTED"); t.TextWrapping = TextWrapping.Wrap; t.TextTrimming = TextTrimming.None; t.Margin = new Thickness(0, title.Length == 0 ? 0 : 3, 0, 0);
            b.Children.Add(t);
            col.Children.Add(b);
        }

        void SiteSub(StackPanel col, string title, string back)
        {
            var h = new Grid { Margin = new Thickness(4, 6, 16, 6) };
            h.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            h.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var b = Btn.Icon("back", 44, 44, 22, 22); b.Click += () => SiteGo(back);
            h.Children.Add(b);
            var t = Ui.Txt(title, 18, "INK", true); t.Margin = new Thickness(6, 0, 0, 0); t.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(t, 1); h.Children.Add(t);
            col.Children.Add(h);
            col.Children.Add(SiteDivider(0));
        }

        Btn OptionRow(string label, bool on, Action pick)
        {
            var r = new Btn(null, "HOVER", 8) { MinHeight = 44 };
            var g = new Grid { Margin = new Thickness(0, 0, 0, 0) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var t = Ui.Txt(label, 15, "INK", on); t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(66, 0, 0, 0); g.Children.Add(t);
            if (on) { var c = Ui.Icon("check", 18); c.Margin = new Thickness(0, 0, 14, 0); c.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(c, 1); g.Children.Add(c); }
            r.Child = g; r.Click += pick;
            return r;
        }

        void SiteMain(StackPanel col, Tab t, string host)
        {
            var S = Store.D.S; var cfg = Store.Site(host);
            bool secure = t.Url.StartsWith("https://", StringComparison.OrdinalIgnoreCase);
            bool shieldsUp = S.AdBlock && cfg.Ads != 2;
            string name = host.StartsWith("www.") ? host.Substring(4) : host; if (name.Length == 0) name = t.Url;
            var head = new Grid { Margin = new Thickness(16, 14, 6, 10) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var badgeC = new Border { Width = 42, Height = 42, CornerRadius = new CornerRadius(21), Margin = new Thickness(0, 0, 12, 0) };
            badgeC.SetResourceReference(Border.BackgroundProperty, "SOFT");
            var lt = Ui.Txt(name.Substring(0, 1).ToUpperInvariant(), 18, "INK", true); lt.HorizontalAlignment = HorizontalAlignment.Center; lt.VerticalAlignment = VerticalAlignment.Center;
            badgeC.Child = lt; head.Children.Add(badgeC);
            var ts = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            ts.Children.Add(Ui.Txt(name, 17, "INK", true));
            var state = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 2, 0, 0) };
            var lk = Ui.Icon("lock", 13); lk.Opacity = 0.8; lk.Margin = new Thickness(0, 0, 5, 0); lk.VerticalAlignment = VerticalAlignment.Center; state.Children.Add(lk);
            var st = Ui.Txt(secure ? "Secure connection" : "Not secure", 12.5, secure ? "MUTED" : "DANGER"); state.Children.Add(st);
            ts.Children.Add(state);
            Grid.SetColumn(ts, 1); head.Children.Add(ts);
            var x = Btn.Icon("close", 44, 44, 20, 22); x.Click += () => siteCard.Close(); Grid.SetColumn(x, 2); head.Children.Add(x);
            col.Children.Add(head);

            int total = t.Blocked;
            var air = SiteSwitch(shieldsUp, on =>
            {
                if (on && !S.AdBlock) { S.AdBlock = true; Store.Save(); }
                Store.SetSite(host, "ads", on ? 0 : 2);
                siteChanged = true; RenderSitePage();
            });
            var wrap = new Border { Padding = new Thickness(12, 4, 12, 8), Child = SiteRow("shield", "Air Block", shieldsUp ? total + " ads and trackers blocked on this page" : "Off for this site", air, "shields") };
            col.Children.Add(wrap);
            col.Children.Add(SiteDivider(66));
            bool js = cfg.Js != 2;
            col.Children.Add(SiteRow("code", "JavaScript", js ? "Allowed" : "Blocked on this site", SiteSwitch(js, on => { Store.SetSite(host, "js", on ? 0 : 2); siteChanged = true; RenderSitePage(); }), null));
            col.Children.Add(SiteDivider(66));
            col.Children.Add(SiteRow("tune", "Permissions", PermSummary(host), null, "perms"));
            col.Children.Add(SiteDivider(66));
            col.Children.Add(SiteRow("trash", "Shred site data", "Cookies, storage and cache for this site", null, null, () => Shred(t, host)));
            col.Children.Add(SiteDivider(66));
            var foot = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(16, 4, 12, 2) };
            if (!Store.Site(host).IsEmpty)
            {
                var reset = Ui.Txt("Reset for this site", 14.5, "LINK", true); reset.Margin = new Thickness(0, 10, 16, 10); reset.Cursor = Cursors.Hand;
                reset.MouseLeftButtonUp += (s, e) => { Store.ResetSite(host); siteChanged = true; RenderSitePage(); };
                foot.Children.Add(reset);
            }
            var more = Ui.Txt("Privacy settings", 14.5, "LINK", true); more.Margin = new Thickness(0, 10, 0, 10); more.Cursor = Cursors.Hand;
            more.MouseLeftButtonUp += (s, e) => { siteCard.Close(); OpenSheet("settings"); };
            foot.Children.Add(more);
            col.Children.Add(foot);
        }

        static readonly string[] AskWords = { "Ask", "Allow", "Block" };

        string PermSummary(string host)
        {
            var c = Store.Site(host); var parts = new List<string>();
            if (c.Loc != 0) parts.Add("Location " + AskWords[Math.Min(2, c.Loc)].ToLowerInvariant());
            if (c.Cam != 0) parts.Add("Camera " + AskWords[Math.Min(2, c.Cam)].ToLowerInvariant());
            if (c.Mic != 0) parts.Add("Microphone " + AskWords[Math.Min(2, c.Mic)].ToLowerInvariant());
            if (c.Notif != 0) parts.Add("Notifications " + AskWords[Math.Min(2, c.Notif)].ToLowerInvariant());
            if (c.Pop != 0) parts.Add("Pop-ups " + AskWords[Math.Min(2, c.Pop)].ToLowerInvariant());
            return parts.Count == 0 ? "Location, camera, microphone, notifications and more" : string.Join("  \u00B7  ", parts);
        }

        void SiteShields(StackPanel col, Tab t, string host)
        {
            SiteSub(col, "Air Block", "main");
            SiteInfo(col, t.Blocked + " blocked on this page", "Requests to known ad and tracker servers were stopped before they loaded.");
            var l = new Label0();
            var lbl = Ui.Txt("Blocking strength", 13, "MUTED", true); lbl.Margin = new Thickness(20, 10, 16, 2); col.Children.Add(lbl);
            string[] names = { "Light", "Standard", "Strong", "Aggressive" };
            int lvl = Math.Max(0, Math.Min(3, Store.D.S.AdLevel));
            for (int i = 0; i < 4; i++) { int v = i; col.Children.Add(OptionRow(names[i] + (i == 1 ? "  (recommended)" : ""), i == lvl, () => { Store.D.S.AdLevel = v; Store.Save(); siteChanged = true; RenderSitePage(); })); }
        }

        class Label0 { }

        static readonly string[][] PermList = {
            new[] { "loc", "Location", "pin" }, new[] { "cam", "Camera", "camera" }, new[] { "mic", "Microphone", "mic" },
            new[] { "notif", "Notifications", "bell" }, new[] { "pop", "Pop-ups and redirects", "desktop" } };

        void SitePermsPage(StackPanel col, string host)
        {
            SiteSub(col, "Permissions", "main");
            foreach (var p in PermList)
            {
                var key = p[0]; int v = Math.Min(2, Store.Site(host).Get(key));
                string[] words = key == "pop" ? new[] { "Default", "Allow", "Block" } : AskWords;
                var tune = Btn.Icon("tune", 40, 40, 22, 20);
                col.Children.Add(SiteRow(p[2], p[1], v == 0 ? words[0] + " (default)" : words[v], tune, "perm:" + key));
            }
            SiteInfo(col, "", "Your choice is remembered for this site only. The page reloads when you close this panel so a change takes effect.");
        }

        void SitePerm(StackPanel col, string key, string host)
        {
            var p = PermList.First(x => x[0] == key);
            SiteSub(col, p[1], "perms");
            string[] labels = key == "pop" ? new[] { "Follow my Settings", "Allow", "Block" } : new[] { "Ask every time", "Allow", "Block" };
            int now = Math.Min(2, Store.Site(host).Get(key));
            for (int i = 0; i < 3; i++) { int v = i; col.Children.Add(OptionRow(labels[i], now == i, () => { Store.SetSite(host, key, v); siteChanged = true; RenderSitePage(); })); }
            SiteInfo(col, "", "Ask means the site has to ask you each time.");
        }

        async void Shred(Tab t, string host)
        {
            string name = host.StartsWith("www.") ? host.Substring(4) : host;
            if (name.Length == 0) return;
            if (MessageBox.Show(this, "Cookies, local storage, cached files and your permission choices for this site are deleted. You'll be signed out of it.", "Shred data for " + name + "?", MessageBoxButton.OKCancel) != MessageBoxResult.OK) return;
            siteCard.Close();
            try
            {
                if (t.Ready) await t.Wv.CoreWebView2.CallDevToolsProtocolMethodAsync("Storage.clearDataForOrigin", "{\"origin\":\"" + new Uri(t.Url).GetLeftPart(UriPartial.Authority) + "\",\"storageTypes\":\"all\"}");
                Store.ResetSite(host);
                Toast("Shredded data for " + name);
                if (t.Ready) t.Wv.CoreWebView2.Reload();
            }
            catch { Toast("Couldn't shred the data"); }
        }
    }
}
