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
        bool siteChanged;
        string siteHost = "";

        // ---------- main menu ----------
        void ShowMenu()
        {
            if (menuCard != null && menuCard.IsOpen) { menuCard.Close(); return; }
            CloseMenus();
            menuCard = new PopCard(340);
            var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, MaxHeight = Math.Max(300, ActualHeight - 120) };
            var p = new StackPanel();
            var tiles = new Grid { Margin = new Thickness(0, 0, 0, 6) };
            string[][] tl = { new[] { "newtab", "New tab" }, new[] { "eye_off", "InPrivate" }, new[] { "bookmark", "Bookmarks" }, new[] { "history", "History" } };
            Action[] acts = {
                () => NewTab(""), () => { SetMode(true); }, () => OpenSheet("bookmarks"), () => OpenSheet("history") };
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
            if (!priv) item("group", "New tab group", () => { if (active != null) NewGroupWith(active); });
            item("copy", "Duplicate tab", () => { if (active != null) NewTab(active.Url, active.Priv, active, true, active.GroupId); });
            item("close", "Close other tabs", () => { var keep = active; foreach (var o in Visible.Where(x => x != keep).ToList()) CloseTab(o, true); if (keep != null) Activate(keep); });
            p.Children.Add(W.Sep());
            item("download", "Downloads", () => OpenSheet("downloads"));
            item("recent", "Recent tabs", () => OpenSheet("recent"));
            item("trash", "Clear browsing data", () => ClearData());
            item("newtab", "Reopen closed tab", () => ReopenClosed());
            p.Children.Add(W.Sep());
            if (page)
            {
                item("star", "Bookmark this page", () => ToggleBookmark());
                item("image", "Screenshot", () => Screenshot());
                item("file", "Save as PDF", () => SavePdf());
                item("globe", "Translate page", () => Navigate("https://translate.google.com/translate?sl=auto&tl=" + (Store.D.S.Language.Length >= 2 ? Store.D.S.Language : "en") + "&u=" + Uri.EscapeDataString(active.Url)));
                item("search", "Find in page", () => OpenFind());
                item("copy", "Copy link", () => { try { Clipboard.SetText(active.Url); Toast("Link copied"); } catch { } });
                item("code", "Developer tools", () => RunShortcut("devtools"));
                p.Children.Add(W.Sep());
            }
            item("desktop", fullscreen ? "Exit full screen" : "Full screen", () => SetFullscreen(!fullscreen));

            // zoom row
            var zr = new Grid { Margin = new Thickness(14, 4, 8, 4), Height = 44 };
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            zr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var zi = Ui.Icon("zoom", 22); zi.Margin = new Thickness(0, 0, 16, 0); zi.VerticalAlignment = VerticalAlignment.Center; zr.Children.Add(zi);
            var zt = Ui.Txt("Zoom " + Math.Round((t0 == null ? 1 : t0.Zoom) * 100) + "%", 15); zt.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(zt, 1); zr.Children.Add(zt);
            var zb = new StackPanel { Orientation = Orientation.Horizontal }; Grid.SetColumn(zb, 2);
            var zm = Btn.Icon("close", 34, 34, 1, 17); var zp = Btn.Icon("plus", 34, 34, 18, 17);
            zm.SetIcon("back", 16); zm.RenderTransformOrigin = new Point(0.5, 0.5); zm.RenderTransform = new RotateTransform(-90);
            zp.SetIcon("plus", 18);
            zm.Click += () => { if (active != null) { StepZoom(active, -1); zt.Text = "Zoom " + Math.Round(active.Zoom * 100) + "%"; SyncChrome(); } };
            zp.Click += () => { if (active != null) { StepZoom(active, 1); zt.Text = "Zoom " + Math.Round(active.Zoom * 100) + "%"; SyncChrome(); } };
            zb.Children.Add(zm); zb.Children.Add(zp); zr.Children.Add(zb);
            p.Children.Add(zr);
            p.Children.Add(W.Sep());
            item("gear", "Settings", () => OpenSheet("settings"));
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

        // ---------- gear: site panel ----------
        void ShowSitePanel()
        {
            var t = active;
            if (siteCard != null && siteCard.IsOpen) { siteCard.Close(); return; }
            CloseMenus();
            if (t == null || t.Home || !Ui.IsWeb(t.Url)) { Toast("Open a website first"); return; }
            siteHost = t.PageHost.Length > 0 ? t.PageHost : Ui.HostOf(t.Url);
            siteChanged = false;
            siteCard = new PopCard(360);
            siteCard.Closed += () => { if (siteChanged && active != null && active.Ready) { siteChanged = false; active.RefreshScript(); active.Wv.CoreWebView2.Reload(); } };
            SiteMain();
            siteCard.ShowBelowLeft(btnGear);
        }

        void SiteMain()
        {
            var t = active; var host = siteHost; var cfg = Store.Site(host);
            var p = new StackPanel();
            var head = new StackPanel { Margin = new Thickness(14, 8, 14, 8) };
            head.Children.Add(Ui.Txt(host, 17, "INK", true));
            bool secure = t.Url.StartsWith("https://");
            var sec = Ui.Txt(secure ? "Connection is secure" : "Connection is not secure", 12.5, secure ? "MUTED" : "DANGER");
            head.Children.Add(sec);
            p.Children.Add(head);

            var air = new AirSwitch(cfg.Ads != 2);
            air.Toggled += on => { Store.SetSite(host, "ads", on ? 0 : 2); siteChanged = true; };
            p.Children.Add(W.Row("shield", "Air Block", t.Blocked + " blocked on this page", air, () => air.Flip()));
            var js = new AirSwitch(cfg.Js != 2);
            js.Toggled += on => { Store.SetSite(host, "js", on ? 0 : 2); siteChanged = true; };
            p.Children.Add(W.Row("code", "JavaScript", null, js, () => js.Flip()));
            var pop = new AirSwitch((Store.Site(host).Pop == 2) || (Store.Site(host).Pop == 0 && Store.D.S.BlockPopups));
            pop.Toggled += on => { Store.SetSite(host, "pop", on ? 2 : 1); siteChanged = true; };
            p.Children.Add(W.Row("shield", "Block pop-ups and redirects", null, pop, () => pop.Flip()));
            p.Children.Add(W.Sep());
            p.Children.Add(W.Row("key", "Permissions", "Location, camera, microphone, notifications", null, () => SitePerms(), 60, true));
            p.Children.Add(W.Sep());
            p.Children.Add(W.Item("trash", "Shred site data", async () =>
            {
                siteCard.Close();
                try { if (t.Ready) { await t.Wv.CoreWebView2.CallDevToolsProtocolMethodAsync("Storage.clearDataForOrigin", "{\"origin\":\"" + new Uri(t.Url).GetLeftPart(UriPartial.Authority) + "\",\"storageTypes\":\"all\"}"); t.Wv.CoreWebView2.Reload(); Toast("Cleared data for " + host); } } catch { Toast("Couldn't clear site data"); }
            }));
            p.Children.Add(W.Item("reload", "Reset settings for this site", () => { Store.ResetSite(host); siteChanged = true; siteCard.Close(); Toast("Site settings reset"); }));
            siteCard.SetContent(p);
        }

        void SitePerms()
        {
            var host = siteHost;
            var p = new StackPanel();
            var back = W.Row("back", "Permissions", null, null, () => SiteMain(), 52);
            p.Children.Add(back);
            string[][] keys = { new[] { "loc", "Location", "globe" }, new[] { "cam", "Camera", "camera" }, new[] { "mic", "Microphone", "mic" }, new[] { "notif", "Notifications", "bell" } };
            foreach (var k in keys)
            {
                var key = k[0];
                var row = new StackPanel { Margin = new Thickness(6, 4, 6, 4) };
                var h = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(8, 4, 0, 6) };
                var ic = Ui.Icon(k[2], 20); ic.Margin = new Thickness(0, 0, 12, 0); h.Children.Add(ic); h.Children.Add(Ui.Txt(k[1], 15, "INK", true));
                row.Children.Add(h);
                var pills = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(8, 0, 0, 4) };
                string[] names = { "Ask", "Allow", "Block" };
                Action paint = null;
                paint = () =>
                {
                    pills.Children.Clear();
                    int cur = Store.Site(host).Get(key);
                    for (int i = 0; i < 3; i++) { int v = i; pills.Children.Add(W.Pill(names[i], cur == v, () => { Store.SetSite(host, key, v); siteChanged = true; paint(); })); }
                };
                paint();
                row.Children.Add(pills);
                p.Children.Add(row);
            }
            siteCard.SetContent(p);
        }
    }
}
