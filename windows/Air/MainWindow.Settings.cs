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
    // Settings, ported from SettingsPage.kt: sections on the left, the chosen section on the right.
    public partial class MainWindow
    {
        string settingsSection = "general";
        string settingsQuery = "";
        StackPanel settingsNav, settingsCol;
        ScrollViewer settingsScroll;

        static readonly string[][] SettingsSections = {
            new[] { "general", "General", "tune" }, new[] { "themes", "Themes", "palette" }, new[] { "news", "News", "newtab" },
            new[] { "privacy", "Privacy and security", "shield" }, new[] { "downloads", "Downloads", "download" },
            new[] { "data", "Import and export", "swap" }, new[] { "about", "About", "info" } };

        // Title, what it does, section: the search box looks through these.
        static readonly string[][] SettingsIndex = {
            new[] { "Search engine", "google brave duckduckgo default search bing startpage ecosia qwant yahoo yandex mojeek perplexity wikipedia", "general" },
            new[] { "Search suggestions", "autocomplete address bar suggestions typing", "general" },
            new[] { "SafeSearch", "google safe adult filter", "general" },
            new[] { "Restore tabs", "startup open pages last time", "general" },
            new[] { "News on the start page", "news channels feed headlines bbc al jazeera guardian verge", "news" },
            new[] { "Bookmarks bar", "toolbar bookmarks show", "themes" },
            new[] { "Start page background", "wallpaper picture image custom upload", "themes" },
            new[] { "Language", "translate websites language", "themes" },
            new[] { "Theme", "light dark system", "themes" },
            new[] { "Clear browsing data", "history cache cookies delete", "privacy" },
            new[] { "Clear data on exit", "forget cookies site data", "privacy" },
            new[] { "Air Block", "ads trackers blocking strength light standard strong aggressive", "privacy" },
            new[] { "HTTPS-only mode", "secure connection https", "privacy" },
            new[] { "Block pop-ups and sneaky redirects", "popups redirects windows", "privacy" },
            new[] { "Ask before using location", "location permission", "privacy" },
            new[] { "Ask before using camera and microphone", "camera microphone permission", "privacy" },
            new[] { "Open downloads", "downloads files", "downloads" },
            new[] { "Import bookmarks", "chrome brave firefox html", "data" },
            new[] { "Export bookmarks", "backup html", "data" },
            new[] { "About Air", "version licence open source", "about" } };

        void BuildSettings()
        {
            settingsHost.Children.Clear();
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(264) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var navCol = new StackPanel();
            navCol.Children.Add(SearchBox());
            settingsNav = new StackPanel { Margin = new Thickness(12, 8, 12, 16) };
            navCol.Children.Add(settingsNav);
            var navScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = navCol };
            g.Children.Add(navScroll);
            var div = new Border { Width = 1 }; div.SetResourceReference(Border.BackgroundProperty, "LINE");
            Grid.SetColumn(div, 1); g.Children.Add(div);

            settingsCol = new StackPanel { MaxWidth = 760, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 4, 0, 40) };
            var wrapper = new Grid { Margin = new Thickness(24, 0, 24, 0) };
            wrapper.Children.Add(settingsCol);
            settingsScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = wrapper };
            Grid.SetColumn(settingsScroll, 2); g.Children.Add(settingsScroll);
            settingsHost.Children.Add(g);
            RenderSettings();
        }

        UIElement SearchBox()
        {
            var wrap = new Border { Padding = new Thickness(12, 10, 12, 6) };
            var box = new Border { Height = 48, CornerRadius = new CornerRadius(26) };
            box.SetResourceReference(Border.BackgroundProperty, "SOFT");
            var gr = new Grid { Margin = new Thickness(16, 0, 8, 0) };
            gr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            gr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            gr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var ic = Ui.Icon("search", 20); ic.Margin = new Thickness(0, 0, 12, 0); ic.VerticalAlignment = VerticalAlignment.Center; gr.Children.Add(ic);
            var tb = new TextBox { Text = settingsQuery, BorderThickness = new Thickness(0), Background = Brushes.Transparent, FontSize = 16, VerticalContentAlignment = VerticalAlignment.Center, FontFamily = Ui.Font };
            tb.SetResourceReference(TextBox.ForegroundProperty, "INK"); tb.SetResourceReference(TextBox.CaretBrushProperty, "INK");
            var hint = Ui.Txt("Search settings", 16, "MUTED"); hint.IsHitTestVisible = false; hint.Visibility = settingsQuery.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
            var tg = new Grid(); tg.Children.Add(tb); tg.Children.Add(hint);
            Grid.SetColumn(tg, 1); gr.Children.Add(tg);
            var clear = Btn.Icon("close", 40, 40, 18, 20); clear.Visibility = settingsQuery.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
            clear.Click += () => tb.Text = "";
            Grid.SetColumn(clear, 2); gr.Children.Add(clear);
            tb.TextChanged += (s, e) =>
            {
                settingsQuery = tb.Text; hint.Visibility = tb.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
                clear.Visibility = tb.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
                RenderSettings();
            };
            box.Child = gr; wrap.Child = box;
            return wrap;
        }

        void DrawSettingsNav()
        {
            settingsNav.Children.Clear();
            foreach (var s in SettingsSections)
            {
                bool on = settingsSection == s[0];
                var key = s[0];
                var item = new Btn(on ? "MINT" : null, "HOVER", 26) { Height = 50, Margin = new Thickness(0, 0, 0, 4) };
                var sp = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(16, 0, 16, 0), IsHitTestVisible = false };
                var ic = Ui.Icon(s[2], 22); ic.Margin = new Thickness(0, 0, 16, 0); ic.VerticalAlignment = VerticalAlignment.Center; sp.Children.Add(ic);
                var t = Ui.Txt(s[1], 15.5, "INK", on); t.VerticalAlignment = VerticalAlignment.Center; sp.Children.Add(t);
                item.Child = sp;
                item.Click += () => { if (settingsSection != key || settingsQuery.Length > 0) { settingsSection = key; RenderSettings(); } };
                settingsNav.Children.Add(item);
            }
        }

        void RenderSettings()
        {
            DrawSettingsNav();
            var col = settingsCol; col.Children.Clear();
            if (settingsQuery.Trim().Length > 0) { SettingsResults(col); return; }
            var title = SettingsSections.First(x => x[0] == settingsSection)[1];
            var big = Ui.Txt(title, 28, "INK", true); big.Margin = new Thickness(8, 14, 8, 4); col.Children.Add(big);
            switch (settingsSection)
            {
                case "themes": SThemes(col); break;
                case "news": SNews(col); break;
                case "privacy": SPrivacy(col); break;
                case "downloads": SDownloads(col); break;
                case "data": SData(col); break;
                case "about": SAbout(col); break;
                default: SGeneral(col); break;
            }
        }

        void SettingsResults(StackPanel col)
        {
            var words = settingsQuery.ToLowerInvariant().Split(' ').Where(w => w.Trim().Length > 0).ToArray();
            var hits = SettingsIndex.Where(e => words.All(w => (e[0] + " " + e[1]).ToLowerInvariant().Contains(w))).ToList();
            if (hits.Count == 0) { SNote(col, "No setting matches \"" + settingsQuery.Trim() + "\"."); return; }
            SHeading(col, hits.Count == 1 ? "1 result" : hits.Count + " results");
            var card = SCard(col);
            foreach (var e in hits)
            {
                var sec = SettingsSections.First(x => x[0] == e[2]);
                var key = e[2];
                SRow(card, e[0], sec[1], Ui.Txt("\u203A", 22, "MUTED"), false, () => { settingsSection = key; settingsQuery = ""; BuildSettings(); });
            }
        }

        // ---- building blocks (heading, note, card, row, toggle, radio, choice) ----

        void SHeading(StackPanel col, string s)
        {
            var h = Ui.Txt(s.ToUpperInvariant(), 11.5, "MUTED", true); h.Margin = new Thickness(8, 26, 6, 8); col.Children.Add(h);
        }

        void SNote(StackPanel col, string s)
        {
            var t = Ui.Txt(s, 12.5, "MUTED"); t.TextWrapping = TextWrapping.Wrap; t.TextTrimming = TextTrimming.None; t.Margin = new Thickness(8, 10, 8, 0); col.Children.Add(t);
        }

        StackPanel SCard(StackPanel col)
        {
            var b = new Border { CornerRadius = new CornerRadius(22), BorderThickness = new Thickness(1), Margin = new Thickness(0, 0, 0, 10), ClipToBounds = true };
            b.SetResourceReference(Border.BackgroundProperty, "SOFT"); b.SetResourceReference(Border.BorderBrushProperty, "LINE");
            var sp = new StackPanel(); b.Child = sp; col.Children.Add(b);
            return sp;
        }

        Btn SRow(StackPanel card, string title, string sub, FrameworkElement trailing, bool danger, Action click)
        {
            if (card.Children.Count > 0)
            {
                var d = new Border { Height = 1, Margin = new Thickness(16, 0, 16, 0) }; d.SetResourceReference(Border.BackgroundProperty, "LINE"); card.Children.Add(d);
            }
            var r = new Btn(null, "HOVER", 0) { MinHeight = 60 };
            if (click == null) r.IsHitTestVisible = false;
            var g = new Grid { Margin = new Thickness(18, 13, 16, 13) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var st = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            st.Children.Add(Ui.Txt(title, 15.5, danger ? "DANGER" : "INK", true));
            if (!string.IsNullOrEmpty(sub)) { var sb = Ui.Txt(sub, 13, "MUTED"); sb.TextWrapping = TextWrapping.Wrap; sb.TextTrimming = TextTrimming.None; sb.Margin = new Thickness(0, 3, 12, 0); st.Children.Add(sb); }
            g.Children.Add(st);
            if (trailing != null) { trailing.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(trailing, 1); g.Children.Add(trailing); }
            r.Child = g;
            if (click != null) r.Click += click;
            card.Children.Add(r);
            return r;
        }

        void SToggle(StackPanel card, string title, string sub, bool value, Action<bool> change)
        {
            var sw = new AirSwitch(value); sw.Toggled += v => change(v);
            SRow(card, title, sub, sw, false, () => sw.Flip());
        }

        FrameworkElement RadioMark(bool on)
        {
            var ring = new Border { Width = 22, Height = 22, CornerRadius = new CornerRadius(11), BorderThickness = new Thickness(2) };
            ring.SetResourceReference(Border.BorderBrushProperty, on ? "INK" : "MUTED");
            if (on) { var dot = new Border { Width = 10, Height = 10, CornerRadius = new CornerRadius(5), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }; dot.SetResourceReference(Border.BackgroundProperty, "INK"); ring.Child = dot; }
            return ring;
        }

        void SRadio(StackPanel card, string title, string sub, bool selected, Action click)
        {
            SRow(card, title, sub, RadioMark(selected), false, click);
        }

        void SChoice(StackPanel card, string title, string[] names, int selected, Action<int> pick)
        {
            Btn row = null;
            row = SRow(card, title, names[Math.Max(0, Math.Min(names.Length - 1, selected))], Ui.Txt("\u203A", 22, "MUTED"), false, () =>
            {
                var p = new StackPanel();
                for (int i = 0; i < names.Length; i++)
                {
                    int v = i;
                    var it = new Btn(null, "HOVER", 12) { Height = 46 };
                    var gr = new Grid { Margin = new Thickness(14, 0, 14, 0) };
                    gr.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                    gr.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                    var t = Ui.Txt(names[i], 15, "INK", selected == i); t.VerticalAlignment = VerticalAlignment.Center; gr.Children.Add(t);
                    if (selected == i) { var ck = Ui.Txt("\u2713", 17, "INK", true); ck.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(ck, 1); gr.Children.Add(ck); }
                    it.Child = gr; it.Click += () => { ctxCard.Close(); if (selected != v) pick(v); };
                    p.Children.Add(it);
                }
                OpenCtx(row, p, 240);
            });
        }

        // ---- sections ----

        void SGeneral(StackPanel col)
        {
            var S = Store.D.S;
            var keys = Engines.Keys.ToArray();
            var names = Engines.Values.Select(v => v[0]).ToArray();
            SHeading(col, "Search");
            var c = SCard(col);
            SChoice(c, "Search engine", names, Math.Max(0, Array.IndexOf(keys, S.Engine)), i => { S.Engine = keys[i]; Store.Save(); Toast("Search engine: " + names[i]); RenderSettings(); });
            SToggle(c, "Search suggestions", "Shows suggestions from your bookmarks and history while you type in the address bar.", S.Suggestions, v => { S.Suggestions = v; Store.Save(); Toast(v ? "Suggestions on" : "Suggestions off"); });
            SToggle(c, "SafeSearch", "Applies to Google searches. Other search engines use their own setting.", S.SafeSearch, v => { S.SafeSearch = v; Store.Save(); Toast(v ? "SafeSearch on" : "SafeSearch off"); });
            SHeading(col, "On startup and pages");
            var d = SCard(col);
            SToggle(d, "Restore tabs", "Open the pages you had open last time. Private tabs are never saved.", S.Restore, v => { S.Restore = v; if (!v) Store.D.Session = new SessionData(); Store.Save(); Toast(v ? "Tabs will be restored" : "Tabs will not be restored"); });
        }

        void SThemes(StackPanel col)
        {
            var S = Store.D.S;
            SHeading(col, "Toolbar");
            var a = SCard(col);
            SToggle(a, "Bookmarks bar", "Show your bookmarks under the address bar", S.BookmarkBar, v => { S.BookmarkBar = v; Store.Save(); ApplyBookmarkBar(); });
            SHeading(col, "Start page background");
            var b = SCard(col);
            string[] ids = { "plain", "gold", "blush", "sage", "sky" }, nm = { "Plain", "Gold", "Blush", "Sage", "Sky" };
            bool picture = S.Bg == "picture" && System.IO.File.Exists(S.BgImage ?? "");
            for (int i = 0; i < ids.Length; i++) { var id = ids[i]; SRadio(b, nm[i], null, !picture && S.Bg == id, () => { S.Bg = id; Store.Save(); RenderSettings(); if (homeView.Visibility == Visibility.Visible) RenderHome(); }); }
            SRow(b, "Use my own picture", picture ? "In use. Click to choose another." : "Pick any photo from this PC", Ui.Txt("\u203A", 22, "MUTED"), false, () =>
            {
                var dlg = new OpenFileDialog { Filter = "Images|*.jpg;*.jpeg;*.png;*.bmp" };
                if (dlg.ShowDialog() == true) { S.BgImage = dlg.FileName; S.Bg = "picture"; Store.Save(); RenderSettings(); }
            });
            if (picture) SRow(b, "Remove my picture", null, null, false, () => { S.Bg = "plain"; S.BgImage = ""; Store.Save(); RenderSettings(); });
            SNote(col, "This colour or picture shows behind the start page.");
            SHeading(col, "Language and translation");
            var l = SCard(col);
            var cur = Ui.Txt(LangName(S.Language), 14, "LINK", true);
            SRow(l, "Language", "Websites are asked for this language, and Air translates other languages into it.", cur, false, () =>
                ShowLanguagePicker(() => { S.Language = langChoice; Store.Save(); RenderSettings(); }, true));
            SHeading(col, "Theme");
            var box = new Border { CornerRadius = new CornerRadius(20), Padding = new Thickness(10, 14, 10, 12) };
            box.SetResourceReference(Border.BackgroundProperty, "SOFT");
            var ug = new System.Windows.Controls.Primitives.UniformGrid { Columns = 3 };
            string[] tk = { "system", "light", "dark" }, tn = { "System default", "Light", "Dark" };
            for (int i = 0; i < 3; i++) ug.Children.Add(ThemeTile(tk[i], tn[i]));
            box.Child = ug; col.Children.Add(box);
            SNote(col, "System default follows your Windows light or dark setting.");
        }

        FrameworkElement ThemeTile(string key, string name)
        {
            bool on = Store.D.S.Theme == key;
            var tile = new Btn(null, "HOVER", 16) { Margin = new Thickness(6, 0, 6, 0) };
            var sp = new StackPanel { IsHitTestVisible = false };
            var ring = new Border { Height = 84, CornerRadius = new CornerRadius(18), BorderThickness = new Thickness(3), Padding = new Thickness(0) };
            if (on) ring.BorderBrush = new SolidColorBrush(C.Col("LINK")); else ring.BorderBrush = Brushes.Transparent;
            var prev = new Border { CornerRadius = new CornerRadius(15), ClipToBounds = true };
            Func<uint, uint, UIElement> mini = (bg, bar) =>
            {
                var f = new Grid { Background = new SolidColorBrush(G(bg)) };
                f.Children.Add(new Border { Height = 14, Margin = new Thickness(8, 10, 8, 0), VerticalAlignment = VerticalAlignment.Top, CornerRadius = new CornerRadius(6), Background = new SolidColorBrush(G(bar)) });
                f.Children.Add(new Border { Height = 6, Margin = new Thickness(8, 36, 22, 0), VerticalAlignment = VerticalAlignment.Top, CornerRadius = new CornerRadius(3), Background = new SolidColorBrush(G(bar)) });
                return f;
            };
            if (key == "light") prev.Child = mini(0xF4F2E9, 0xFFFFFF);
            else if (key == "dark") prev.Child = mini(0x101412, 0x343B38);
            else { var h = new System.Windows.Controls.Primitives.UniformGrid { Columns = 2 }; h.Children.Add(mini(0xF4F2E9, 0xFFFFFF)); h.Children.Add(mini(0x101412, 0x343B38)); prev.Child = h; }
            ring.Child = prev; sp.Children.Add(ring);
            var lab = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 10, 0, 6), HorizontalAlignment = HorizontalAlignment.Left };
            var rm = RadioMark(on); rm.Width = 20; rm.Height = 20; rm.Margin = new Thickness(0, 0, 8, 0); lab.Children.Add(rm);
            var t = Ui.Txt(name, 14, "INK", on); t.VerticalAlignment = VerticalAlignment.Center; lab.Children.Add(t);
            sp.Children.Add(lab);
            tile.Child = sp;
            tile.Click += () => { if (Store.D.S.Theme != key) { Store.D.S.Theme = key; Store.Save(); Program.ApplyTheme(); Toast("Theme: " + name); RenderSettings(); RebuildStrip(); RebuildBookmarkBar(); if (homeView.Visibility == Visibility.Visible) RenderHome(); } };
            return tile;
        }

        void SNews(StackPanel col)
        {
            var S = Store.D.S;
            SHeading(col, "Start page");
            var c = SCard(col);
            SToggle(c, "News on the start page", "Headlines on the start page, loaded straight from each channel's own feed. Off in private tabs.", S.NewsOn, v => { S.NewsOn = v; Store.Save(); RenderSettings(); });
            if (S.NewsOn)
                foreach (var f in News.Feeds)
                {
                    var id = f.Key;
                    SToggle(c, f.Value[0], null, S.NewsSources.Contains(id), on => { if (on) { if (!S.NewsSources.Contains(id)) S.NewsSources.Add(id); } else S.NewsSources.Remove(id); Store.Save(); });
                }
            SNote(col, "News comes straight from each channel's own public feed. Nothing is loaded in private tabs.");
        }

        void SPrivacy(StackPanel col)
        {
            var S = Store.D.S;
            SHeading(col, "Cookies and site data");
            var a = SCard(col);
            SToggle(a, "Clear cookies and site data on exit", "Forgets them the next time Air starts.", S.ClearOnExit, v => { S.ClearOnExit = v; Store.Save(); });
            SRow(a, "Clear browsing data", "History, cookies and cached files", Ui.Txt("\u203A", 22, "MUTED"), false, () => ClearDialog());
            SHeading(col, "Air Block");
            var b = SCard(col);
            SToggle(b, "Air Block", "Stops requests to " + AdBlock.HostCount.ToString("N0") + " known ad and tracker servers before they load, and hides the empty ad boxes. It never changes a page's own layout.", S.AdBlock, v => { S.AdBlock = v; Store.Save(); foreach (var t in tabs) t.RefreshScript(); Toast(v ? "Air Block on" : "Air Block off"); RenderSettings(); });
            if (S.AdBlock)
            {
                SHeading(col, "Blocking strength");
                var c = SCard(col);
                string[][] lv = {
                    new[] { "Light", "Only servers that exist just to show ads. The safest choice for fussy sites." },
                    new[] { "Standard", "Also trackers loaded by other sites, and hides empty ad boxes. Recommended." },
                    new[] { "Strong", "Also blocks requests that look like ads and hides common ad boxes." },
                    new[] { "Aggressive", "The strictest: wide matching and removes \"turn off your ad blocker\" walls. A few sites may not like it." } };
                for (int i = 0; i < 4; i++) { int v = i; SRadio(c, lv[i][0], lv[i][1], S.AdLevel == i, () => { S.AdLevel = v; Store.Save(); Toast("Blocking strength: " + lv[v][0]); RenderSettings(); }); }
                SNote(col, "YouTube, sign-in pages, banks, shops, streaming and captcha pages are always kept on the gentlest setting so they keep working. Changes apply the next time a page loads.");
            }
            SHeading(col, "Safe browsing and hacker protection");
            var d = SCard(col);
            SToggle(d, "HTTPS-only mode", "Typed addresses open over a secure connection first.", S.Https, v => { S.Https = v; Store.Save(); });
            SToggle(d, "Block pop-ups and sneaky redirects", "Stops pages from opening windows you didn't ask for.", S.BlockPopups, v => { S.BlockPopups = v; Store.Save(); });
            SHeading(col, "Site permissions");
            var e = SCard(col);
            SToggle(e, "Ask before using location", "Turn off to block every site from your location.", S.AskLocation, v => { S.AskLocation = v; Store.Save(); });
            SToggle(e, "Ask before using camera and microphone", "Turn off to block every site from both.", S.AskMedia, v => { S.AskMedia = v; Store.Save(); });
        }

        bool clrHist = true, clrCookies = true, clrCache = true; string clrRange = "all";

        void ClearDialog()
        {
            var p = new StackPanel { Margin = new Thickness(8) };
            p.Children.Add(Ui.Txt("Delete browsing data", 16, "INK", true));
            var chips = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 10, 0, 6) };
            Action draw = null;
            Action<StackPanel> build = null;
            build = pp => { };
            var holder = new StackPanel();
            Action paint = () =>
            {
                holder.Children.Clear();
                var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 10, 0, 6) };
                foreach (var r in new[] { new[] { "hour", "Last hour" }, new[] { "day", "Today" }, new[] { "all", "All time" } })
                {
                    var k = r[0]; bool on = clrRange == k;
                    var b = new Btn(on ? "INK" : "CARD", "SHADE", 18) { Height = 36, Width = 90, Margin = new Thickness(0, 0, 8, 0) };
                    var t = Ui.Txt(r[1], 13, on ? "ON_INK" : "INK", true); t.HorizontalAlignment = HorizontalAlignment.Center; t.VerticalAlignment = VerticalAlignment.Center; b.Child = t;
                    b.Click += () => { clrRange = k; draw(); };
                    row.Children.Add(b);
                }
                holder.Children.Add(row);
                Action<string, bool, Action<bool>> chk = (label, val, set) =>
                {
                    var cb = new CheckBox { Content = label, IsChecked = val, FontSize = 15, Margin = new Thickness(0, 6, 0, 6), FontFamily = Ui.Font };
                    cb.SetResourceReference(Control.ForegroundProperty, "INK");
                    cb.Click += (s, e) => set(cb.IsChecked == true);
                    holder.Children.Add(cb);
                };
                chk("Browsing history", clrHist, v => clrHist = v);
                chk("Cookies and site data", clrCookies, v => clrCookies = v);
                chk("Cached images and files", clrCache, v => clrCache = v);
                var go = new Btn("CARD", "SHADE", 22) { Height = 44, Margin = new Thickness(0, 12, 0, 0), HorizontalAlignment = HorizontalAlignment.Left };
                var gt = Ui.Txt("Delete data", 15, "INK", true); gt.Margin = new Thickness(26, 0, 26, 0); gt.VerticalAlignment = VerticalAlignment.Center; go.Child = gt;
                go.Click += () => { ctxCard.Close(); DoClear(); };
                holder.Children.Add(go);
            };
            draw = paint; paint();
            p.Children.Add(holder);
            OpenCtx(sheetTitle, p, 380);
        }

        async void DoClear()
        {
            if (!clrHist && !clrCookies && !clrCache) { Toast("Choose what to delete."); return; }
            try
            {
                if (clrHist)
                {
                    long now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                    long since = clrRange == "hour" ? now - 3600000L : clrRange == "day" ? now - (now % 86400000L) : 0;
                    Store.D.History.RemoveAll(h => h.Ts >= since); Store.Save();
                }
                var t = tabs.FirstOrDefault(x => x.Ready && !x.Priv);
                if (t != null && (clrCookies || clrCache))
                {
                    var kinds = (Microsoft.Web.WebView2.Core.CoreWebView2BrowsingDataKinds)0;
                    if (clrCookies) kinds |= Microsoft.Web.WebView2.Core.CoreWebView2BrowsingDataKinds.Cookies | Microsoft.Web.WebView2.Core.CoreWebView2BrowsingDataKinds.LocalStorage | Microsoft.Web.WebView2.Core.CoreWebView2BrowsingDataKinds.IndexedDb;
                    if (clrCache) kinds |= Microsoft.Web.WebView2.Core.CoreWebView2BrowsingDataKinds.DiskCache;
                    await t.Wv.CoreWebView2.Profile.ClearBrowsingDataAsync(kinds);
                }
                Toast("Browsing data deleted");
            }
            catch (Exception e) { Toast("Couldn't clear: " + e.Message); }
        }

        void SDownloads(StackPanel col)
        {
            SHeading(col, "Downloads");
            var c = SCard(col);
            SRow(c, "Location", "Downloads folder on this PC", Ui.Txt("Downloads", 14, "MUTED"), false, null);
            SRow(c, "Open downloads", "See and open what you have downloaded", Ui.Txt("\u203A", 22, "MUTED"), false, () => OpenSheet("downloads"));
            SRow(c, "Open the Downloads folder", null, Ui.Txt("\u203A", 22, "MUTED"), false, () => { try { System.Diagnostics.Process.Start("explorer.exe", Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) + "\\Downloads"); } catch { } });
            SRow(c, "Clear download list", "Takes everything off the list. The files stay on your PC.", null, false, () => { Downloads.Clear(); Toast("Download list cleared"); });
        }

        void SData(StackPanel col)
        {
            SHeading(col, "Move from another browser");
            var a = SCard(col);
            SRow(a, "How do I get these files?", "Steps for Chrome, Brave, Edge and Firefox", Ui.Txt("\u203A", 22, "MUTED"), false, () =>
                MessageBox.Show(this,
                    "Chrome, Brave and Edge:\n- Bookmarks: open the bookmark manager, menu, Export bookmarks.\n\nFirefox:\n- Bookmarks: Library, Import and Backup, Export Bookmarks to HTML.\n\nThen tap Import bookmarks here and choose the file.\n\nCookies and open tabs can't be moved: browsers lock them to the device they were made on.",
                    "Exporting from your old browser"));
            SHeading(col, "Bookmarks");
            var b = SCard(col);
            SRow(b, "Import bookmarks", "From a Chrome, Brave, Edge or Firefox .html file", Ui.Txt("\u203A", 22, "MUTED"), false, () => ImportBookmarks());
            SRow(b, "Export bookmarks", Store.D.Bookmarks.Count + " bookmarks, saved as an .html file", Ui.Txt("\u203A", 22, "MUTED"), false, () => ExportBookmarks());
            SNote(col, "These files use the same formats as Chrome and Brave, so you can move your data in or out of Air.");
        }

        void SAbout(StackPanel col)
        {
            SHeading(col, "About");
            var c = SCard(col);
            SRow(c, "Air 2.0", "Engine: Chromium (through Microsoft WebView2)", null, false, null);
            SRow(c, "Licences", "Air's code: MIT. The Air logo: all rights reserved. Engine: Chromium and Microsoft Edge WebView2, see their licences.", null, false, null);
            SRow(c, "Ad and tracker lists", "Built from EasyList and EasyPrivacy (CC BY-SA 3.0 / GPLv3) plus a short hand-picked list. " + AdBlock.HostCount.ToString("N0") + " servers blocked.", null, false, null);
        }
    }
}
