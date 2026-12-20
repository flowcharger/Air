using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace Air
{
    public partial class MainWindow
    {
        PopCard ctxCard;
        PopCard menuCard;

        public void CloseMenus()
        {
            if (menuCard != null && menuCard.IsOpen) menuCard.Close();
            if (ctxCard != null && ctxCard.IsOpen) ctxCard.Close();
            if (siteCard != null && siteCard.IsOpen) siteCard.Close();
        }

        static Color GroupColor(Group g)
        {
            try { return (Color)ColorConverter.ConvertFromString(g.Color); } catch { return Color.FromRgb(0x5b, 0x8d, 0xef); }
        }

        public static FrameworkElement LogoImg(double size)
        {
            var im = new Image { Width = size, Height = size, Source = new System.Windows.Media.Imaging.BitmapImage(new Uri("pack://application:,,,/Assets/logo.png", UriKind.Absolute)) };
            RenderOptions.SetBitmapScalingMode(im, BitmapScalingMode.HighQuality);
            return im;
        }

        Group GroupOf(Tab t) { return Store.D.Groups.FirstOrDefault(g => g.Id == t.GroupId); }

        // ---------- tab strip ----------
        public void RebuildStrip()
        {
            tabPanel.Children.Clear();
            foreach (var t in Visible) tabPanel.Children.Add(TabView(t, GroupOf(t)));
            tabPanel.Children.Add(btnPlus);
            counterText.Text = Visible.Count().ToString();
            RebuildGroupBoxes();
        }

        static double Lum(Color c) { return (0.299 * c.R + 0.587 * c.G + 0.114 * c.B) / 255; }

        Tab dragTab; Point dragStart; bool dragging;

        // ChromeTabDrawable: the open tab has a curved foot on each side that flows into the toolbar;
        // the others only get a thin divider on their right edge.
        FrameworkElement TabView(Tab t, Group g)
        {
            bool on = t == active;
            var b = new Grid { Height = 40, VerticalAlignment = VerticalAlignment.Bottom, Background = Brushes.Transparent };
            TabPanel.SetKind(b, 0);
            if (on)
            {
                var shape = new System.Windows.Shapes.Path { StrokeThickness = 0 };
                shape.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "BAR");
                b.SizeChanged += (s, e) =>
                {
                    double w = e.NewSize.Width, h = e.NewSize.Height, f = Math.Min(15, h * 0.38), r = f;
                    var sg = new StreamGeometry();
                    using (var c = sg.Open())
                    {
                        if (w < 2 * (f + r)) { c.BeginFigure(new Point(0, h + r), true, true); c.LineTo(new Point(0, r), true, false); c.LineTo(new Point(w, r), true, false); c.LineTo(new Point(w, h + r), true, false); }
                        else
                        {
                            c.BeginFigure(new Point(0, h), true, true);
                            c.QuadraticBezierTo(new Point(f, h), new Point(f, h - f), true, false);
                            c.LineTo(new Point(f, r), true, false);
                            c.QuadraticBezierTo(new Point(f, 0), new Point(f + r, 0), true, false);
                            c.LineTo(new Point(w - f - r, 0), true, false);
                            c.QuadraticBezierTo(new Point(w - f, 0), new Point(w - f, r), true, false);
                            c.LineTo(new Point(w - f, h - f), true, false);
                            c.QuadraticBezierTo(new Point(w - f, h), new Point(w, h), true, false);
                        }
                    }
                    sg.Freeze(); shape.Data = sg;
                };
                b.Children.Add(shape);
                if (g != null)
                {
                    var bar = new Border { Height = 3, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(30, 0, 30, 0), Background = new SolidColorBrush(GroupColor(g)), IsHitTestVisible = false };
                    b.Children.Add(bar);
                }
            }
            else
            {
                var div = new Border { Width = 1, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center, Height = 12, IsHitTestVisible = false };
                div.SetResourceReference(Border.BackgroundProperty, "LINE");
                b.Children.Add(div);
            }
            var grid = new Grid { Margin = new Thickness(24, 0, 22, 0) };
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            FrameworkElement fav;
            if (t.Fav != null && !t.Home && !t.Priv) fav = new Image { Source = t.Fav, Width = 18, Height = 18 };
            else if (t.Priv) { var pl = Ui.Txt("P", 12, "INK", true); pl.HorizontalAlignment = HorizontalAlignment.Center; pl.VerticalAlignment = VerticalAlignment.Center; fav = new Grid { Width = 20, Height = 20, Children = { pl } }; }
            else fav = LogoImg(18);
            fav.Margin = new Thickness(1, 0, 0, 0); fav.VerticalAlignment = VerticalAlignment.Center;
            grid.Children.Add(fav);
            var title = Ui.Txt(t.Label, 13, on ? "INK" : "MUTED");
            title.VerticalAlignment = VerticalAlignment.Center; title.Margin = new Thickness(8, 0, 4, 0);
            Grid.SetColumn(title, 1); grid.Children.Add(title);
            if (t.Audible)
            {
                var vi = Btn.Icon("volume", 28, 30, 16, 14);
                vi.VerticalAlignment = VerticalAlignment.Center;
                Grid.SetColumn(vi, 2); grid.Children.Add(vi);
            }
            var x = Btn.Icon("close", 30, 30, 14, 15);
            x.VerticalAlignment = VerticalAlignment.Center;
            x.Click += () => CloseTab(t);
            Grid.SetColumn(x, 3); grid.Children.Add(x);
            b.Children.Add(grid);
            b.MouseLeftButtonDown += (s, e) => { Activate(t); dragTab = t; dragStart = e.GetPosition(tabPanel); dragging = false; b.CaptureMouse(); e.Handled = true; };
            b.MouseMove += (s, e) =>
            {
                if (dragTab != t || e.LeftButton != MouseButtonState.Pressed) return;
                var p = e.GetPosition(tabPanel);
                if (!dragging && Math.Abs(p.X - dragStart.X) < 8) return;
                dragging = true;
                DragReorder(t, p.X);
            };
            b.MouseLeftButtonUp += (s, e) => { b.ReleaseMouseCapture(); dragTab = null; dragging = false; QueueSave(); };
            b.MouseRightButtonUp += (s, e) => { TabMenu(t, b); e.Handled = true; };
            b.MouseDown += (s, e) => { if (e.ChangedButton == MouseButton.Middle) { CloseTab(t); e.Handled = true; } };
            return b;
        }

        void DragReorder(Tab t, double x)
        {
            var vis = Visible.ToList();
            // find the tab view the pointer is over
            Tab over = null;
            int idx = 0;
            foreach (UIElement c in tabPanel.Children)
            {
                if (TabPanel.GetKind(c) != 0) continue;
                var fe = (FrameworkElement)c;
                var pos = fe.TranslatePoint(new Point(0, 0), tabPanel);
                if (x >= pos.X && x < pos.X + fe.ActualWidth)
                {
                    // match by order among drawn tabs
                    var drawn = vis.Where(v => { var gg = GroupOf(v); return !(gg != null && gg.Collapsed && v != active); }).ToList();
                    if (idx < drawn.Count) over = drawn[idx];
                    break;
                }
                idx++;
            }
            if (over == null || over == t) return;
            int a = tabs.IndexOf(t), bI = tabs.IndexOf(over);
            tabs.RemoveAt(a); tabs.Insert(bI, t);
            t.GroupId = over.GroupId;
            RebuildStrip();
            // keep mouse capture on the moved tab
            foreach (UIElement c in tabPanel.Children) { }
        }

        // ---------- tab menus ----------
        void OpenCtx(FrameworkElement anchor, StackPanel content, double width)
        {
            if (ctxCard != null && ctxCard.IsOpen) ctxCard.Close();
            ctxCard = new PopCard(width);
            ctxCard.SetContent(content);
            ctxCard.ShowBelowLeft(anchor);
        }

        void TabMenu(Tab t, FrameworkElement anchor)
        {
            var p = new StackPanel();
            p.Children.Add(W.Item("newtab", "New tab to the right", () => { ctxCard.Close(); NewTab("", t.Priv, t, true, t.GroupId); }));
            p.Children.Add(W.Item("copy", "Duplicate", () => { ctxCard.Close(); NewTab(t.Url, t.Priv, t, true, t.GroupId); }));
            p.Children.Add(W.Item("reload", "Reload", () => { ctxCard.Close(); if (t.Ready) t.Wv.CoreWebView2.Reload(); }));
            p.Children.Add(W.Sep());
            if (!t.Priv)
            {
                foreach (var g in Store.D.Groups.Take(4))
                {
                    var gg = g;
                    p.Children.Add(W.Item("group", t.GroupId == g.Id ? "In " + g.Name : "Add to " + g.Name, () => { ctxCard.Close(); t.GroupId = gg.Id; Store.Save(); RebuildStrip(); RebuildGroupBoxes(); QueueSave(); }));
                }
                if (Store.D.Groups.Count < 4) p.Children.Add(W.Item("plus", "Add to new group", () => { ctxCard.Close(); NewGroupWith(t); }));
                if (t.GroupId != "") p.Children.Add(W.Item("close", "Remove from group", () => { ctxCard.Close(); t.GroupId = ""; RebuildStrip(); RebuildGroupBoxes(); QueueSave(); }));
                p.Children.Add(W.Sep());
            }
            p.Children.Add(W.Item("close", "Close", () => { ctxCard.Close(); CloseTab(t); }));
            p.Children.Add(W.Item("close", "Close other tabs", () => { ctxCard.Close(); foreach (var o in Visible.Where(x => x != t).ToList()) CloseTab(o, true); Activate(t); }));
            OpenCtx(anchor, p, 250);
        }

        void NewGroupWith(Tab t)
        {
            if (Store.D.Groups.Count >= 4) { Toast("Four groups at most"); return; }
            string[] cols = { "#5b8def", "#e8710a", "#188038", "#d93025", "#9334e6", "#12b5cb", "#e52592", "#80868b" };
            var used = Store.D.Groups.Select(x => x.Color).ToList();
            var g = new Group { Id = Guid.NewGuid().ToString("N").Substring(0, 8), Name = "Group " + (Store.D.Groups.Count + 1), Color = cols.FirstOrDefault(c => !used.Contains(c)) ?? cols[0] };
            Store.D.Groups.Add(g);
            if (t != null) t.GroupId = g.Id;
            Store.Save(); RebuildStrip(); RebuildGroupBoxes(); QueueSave();
            var chip = tabPanel.Children.OfType<FrameworkElement>().FirstOrDefault(c => TabPanel.GetKind(c) == 1) ?? (FrameworkElement)tabPanel;
            GroupMenu(g, chip);
        }

        void GroupMenu(Group g, FrameworkElement anchor)
        {
            var p = new StackPanel { Margin = new Thickness(6) };
            var fb = new Border { CornerRadius = new CornerRadius(14), Height = 44, Margin = new Thickness(0, 0, 0, 10) };
            fb.SetResourceReference(Border.BackgroundProperty, "FIELD");
            var tb = new TextBox { Text = g.Name, BorderThickness = new Thickness(0), Background = Brushes.Transparent, VerticalContentAlignment = VerticalAlignment.Center, Padding = new Thickness(14, 0, 14, 0), FontSize = 15, MaxLength = 24 };
            tb.SetResourceReference(TextBox.ForegroundProperty, "INK");
            tb.SetResourceReference(TextBox.CaretBrushProperty, "INK");
            tb.TextChanged += (s, e) => { g.Name = tb.Text; Store.Save(); RebuildStrip(); RebuildGroupBoxes(); };
            fb.Child = tb; p.Children.Add(fb);
            var row = new WrapPanel { Margin = new Thickness(2, 0, 0, 10) };
            string[] cols = { "#5b8def", "#e8710a", "#188038", "#d93025", "#9334e6", "#12b5cb", "#e52592", "#80868b" };
            foreach (var c in cols)
            {
                var cc = c;
                var dot = new Border { Width = 28, Height = 28, CornerRadius = new CornerRadius(14), Margin = new Thickness(3), Background = new SolidColorBrush((Color)ColorConverter.ConvertFromString(c)), Cursor = Cursors.Hand, BorderThickness = new Thickness(2), BorderBrush = g.Color == c ? new SolidColorBrush(C.Col("INK")) : Brushes.Transparent };
                dot.MouseLeftButtonUp += (s, e) => { g.Color = cc; Store.Save(); ctxCard.Close(); RebuildStrip(); RebuildGroupBoxes(); };
                row.Children.Add(dot);
            }
            p.Children.Add(row);
            p.Children.Add(W.Item("newtab", "New tab in group", () => { ctxCard.Close(); NewTab("", false, null, true, g.Id); }));
            p.Children.Add(W.Item("close", "Ungroup", () => { ctxCard.Close(); foreach (var t in tabs.Where(x => x.GroupId == g.Id)) t.GroupId = ""; Store.D.Groups.Remove(g); Store.Save(); RebuildStrip(); RebuildGroupBoxes(); QueueSave(); }));
            p.Children.Add(W.Item("trash", "Close group", () => { ctxCard.Close(); foreach (var t in tabs.Where(x => x.GroupId == g.Id).ToList()) CloseTab(t, true); Store.D.Groups.Remove(g); Store.Save(); if (active == null || !tabs.Contains(active)) { var v = Visible.ToList(); if (v.Count > 0) Activate(v[0]); else NewTab(""); } RebuildStrip(); RebuildGroupBoxes(); }));
            OpenCtx(anchor, p, 270);
        }

        // ---------- group boxes in the bookmark bar ----------
        public void RebuildGroupBoxes()
        {
            groupBoxes.Children.Clear();
            var groups = Store.D.Groups.Where(g => Visible.Any(t => t.GroupId == g.Id)).Take(4).ToList();
            for (int slot = 0; slot < 4; slot++)
            {
                var g = slot < groups.Count ? groups[slot] : null;
                var box = new Btn(null, "HOVER", 8) { Width = 26, Height = 26, Margin = new Thickness(0, 0, 5, 0) };
                if (g != null)
                {
                    var col = GroupColor(g);
                    var inner = new Border { Background = new SolidColorBrush(col), CornerRadius = new CornerRadius(8), IsHitTestVisible = false };
                    var nm = (g.Name ?? "").Trim();
                    inner.Child = new TextBlock { Text = nm.Length > 0 ? nm.Substring(0, 1).ToUpperInvariant() : "G", FontSize = 12, FontWeight = FontWeights.Bold, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
                    box.Child = inner; box.ToolTip = "Tab group " + g.Name;
                    var gg = g;
                    box.Click += () => { var first = Visible.FirstOrDefault(t => t.GroupId == gg.Id); if (first != null) Activate(first); };
                    box.MouseRightButtonUp += (s, e) => { GroupMenu(gg, box); e.Handled = true; };
                }
                else
                {
                    var inner = new Border { CornerRadius = new CornerRadius(8), IsHitTestVisible = false };
                    inner.SetResourceReference(Border.BorderBrushProperty, "LINE"); inner.BorderThickness = new Thickness(1);
                    var pl = Ui.Txt("+", 15, "MUTED"); pl.HorizontalAlignment = HorizontalAlignment.Center; pl.VerticalAlignment = VerticalAlignment.Center;
                    inner.Child = pl; box.Child = inner; box.ToolTip = "New tab group";
                    box.Click += () => { if (active != null && !active.Priv) NewGroupWith(active); else Toast("Open a normal tab first"); };
                }
                groupBoxes.Children.Add(box);
            }
            var gap = new Border { Width = 1, Height = 18, Margin = new Thickness(3, 0, 8, 0) };
            gap.SetResourceReference(Border.BackgroundProperty, "LINE");
            groupBoxes.Children.Add(gap);
        }

        // ---------- bookmark bar ----------
        public void RebuildBookmarkBar()
        {
            bmItems.Children.Clear();
            foreach (var b in Store.D.Bookmarks.Take(60))
            {
                var bm = b;
                var btn = new Btn(null, "HOVER", 16) { Height = 30, Margin = new Thickness(0, 0, 4, 0) };
                var sp = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(10, 0, 12, 0), IsHitTestVisible = false };
                var host = Ui.HostOf(b.Url);
                var dot = new Border { Width = 18, Height = 18, CornerRadius = new CornerRadius(9), Margin = new Thickness(0, 0, 7, 0), VerticalAlignment = VerticalAlignment.Center };
                dot.SetResourceReference(Border.BackgroundProperty, "HOVER");
                var lt = Ui.Txt(host.Length > 0 ? host.Substring(0, 1).ToUpperInvariant() : "?", 10); lt.HorizontalAlignment = HorizontalAlignment.Center; lt.VerticalAlignment = VerticalAlignment.Center;
                dot.Child = lt;
                sp.Children.Add(dot);
                var t = Ui.Txt(string.IsNullOrEmpty(b.Title) ? host : b.Title, 13, "INK"); t.MaxWidth = 150; t.VerticalAlignment = VerticalAlignment.Center;
                sp.Children.Add(t);
                btn.Child = sp;
                btn.Click += () => Navigate(bm.Url);
                btn.MouseRightButtonUp += (s, e) =>
                {
                    if (MessageBox.Show(this, string.IsNullOrEmpty(bm.Title) ? bm.Url : bm.Title, "Remove bookmark?", MessageBoxButton.OKCancel) == MessageBoxResult.OK)
                    { Store.D.Bookmarks.Remove(bm); Store.Save(); RebuildBookmarkBar(); SyncChrome(); }
                    e.Handled = true;
                };
                bmItems.Children.Add(btn);
            }
            if (Store.D.Bookmarks.Count == 0)
            {
                var hint = Ui.Txt("Bookmarks you save show up here", 13, "MUTED"); hint.VerticalAlignment = VerticalAlignment.Center; hint.Margin = new Thickness(10, 0, 10, 0);
                bmItems.Children.Add(hint);
            }
            var all = new Btn(null, "HOVER", 16) { Height = 30, Margin = new Thickness(6, 0, 0, 0) };
            var asp = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(10, 0, 12, 0), IsHitTestVisible = false };
            var ai = Ui.Icon("bookmark", 16); ai.Margin = new Thickness(0, 0, 6, 0); ai.VerticalAlignment = VerticalAlignment.Center;
            asp.Children.Add(ai);
            var at = Ui.Txt("All bookmarks", 13); at.VerticalAlignment = VerticalAlignment.Center; asp.Children.Add(at);
            all.Child = asp; all.Click += () => OpenSheet("bookmarks");
            bmItems.Children.Add(all);
        }

        // ---------- address suggestions ----------
        PopCard sugCard; StackPanel sugList; bool sugOpen;

        void BuildSuggest()
        {
            sugCard = new PopCard(560);
            sugCard.Pop.StaysOpen = true;
            sugCard.Pop.Focusable = false;
            sugList = new StackPanel();
            sugCard.SetContent(sugList);
            sugCard.Card.Padding = new Thickness(6);
            sugCard.Closed += () => sugOpen = false;
        }

        List<string> sugUrls = new List<string>(); int sugSel = -1;

        void ShowSuggest(string q)
        {
            q = (q ?? "").Trim();
            sugList.Children.Clear(); sugUrls.Clear(); sugSel = -1;
            if (q.Length == 0) { HideSuggest(); return; }
            var low = q.ToLowerInvariant();
            sugUrls.Add(Norm(q));
            sugList.Children.Add(SugRow(Ui.IsWeb(Norm(q)) && Norm(q) != EngineUrl() + Uri.EscapeDataString(q) ? "globe" : "search", q, "Go or search", 0));
            var hits = new List<string[]>();
            foreach (var b in Store.D.Bookmarks) if (b.Url.ToLowerInvariant().Contains(low) || (b.Title ?? "").ToLowerInvariant().Contains(low)) hits.Add(new[] { "bookmark", b.Title, b.Url });
            foreach (var h in Store.D.History.AsEnumerable().Reverse()) { if (hits.Count > 6) break; if (h.Url.ToLowerInvariant().Contains(low) || (h.Title ?? "").ToLowerInvariant().Contains(low)) if (!hits.Any(x => x[2] == h.Url)) hits.Add(new[] { "recent", h.Title, h.Url }); }
            int i = 1;
            foreach (var h in hits.Take(6)) { sugUrls.Add(h[2]); sugList.Children.Add(SugRow(h[0], string.IsNullOrEmpty(h[1]) ? Ui.HostOf(h[2]) : h[1], Ui.Pretty(h[2]), i)); i++; }
            sugSel = 0; PaintSug();
            sugCard.Card.Width = Math.Max(420, omni.ActualWidth);
            sugCard.Pop.PlacementTarget = omni;
            sugCard.Pop.Placement = PlacementMode.Custom;
            sugCard.Pop.CustomPopupPlacementCallback = (ps, ts, o) => new[] { new CustomPopupPlacement(new Point(-18, ts.Height - 12), PopupPrimaryAxis.None) };
            sugCard.Pop.IsOpen = true; sugOpen = true;
        }

        Btn SugRow(string icon, string title, string sub, int idx)
        {
            var r = W.Row(icon, title, sub, null, () => { HideSuggest(); Navigate(sugUrls[idx]); }, 50);
            return r;
        }

        void PaintSug()
        {
            for (int i = 0; i < sugList.Children.Count; i++)
            {
                var b = (Btn)sugList.Children[i];
                if (i == sugSel) b.SetResourceReference(Border.BackgroundProperty, "HOVER"); else b.Background = Brushes.Transparent;
            }
        }

        void HideSuggest() { if (sugCard != null && sugCard.IsOpen) sugCard.Close(); sugOpen = false; }

        void AddressKey(object s, KeyEventArgs e)
        {
            if (e.Key == Key.Down && sugOpen) { sugSel = Math.Min(sugUrls.Count - 1, sugSel + 1); PaintSug(); e.Handled = true; }
            else if (e.Key == Key.Up && sugOpen) { sugSel = Math.Max(0, sugSel - 1); PaintSug(); e.Handled = true; }
            else if (e.Key == Key.Enter)
            {
                string target = sugOpen && sugSel >= 0 && sugSel < sugUrls.Count ? sugUrls[sugSel] : Norm(address.Text);
                HideSuggest();
                if (target.Length > 0) { Navigate(target); }
                e.Handled = true;
            }
            else if (e.Key == Key.Escape)
            {
                HideSuggest(); Keyboard.ClearFocus();
                if (active != null && active.Wv != null && !active.Home) active.Wv.Focus();
                e.Handled = true;
            }
        }
    }
}
