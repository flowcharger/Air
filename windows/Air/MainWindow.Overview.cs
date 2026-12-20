using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Air
{
    // The tab overview, ported from Air for Android's buildOverviewShell / buildOverview / makeCard.
    public partial class MainWindow
    {
        Grid overviewLayer;
        StackPanel overviewBody;
        Border ovIndicator;
        Grid ovTrack;

        void BuildOverview()
        {
            overviewLayer = new Grid { Visibility = Visibility.Collapsed, LayoutTransform = Ui.Zoom() };
            overviewLayer.SetResourceReference(Panel.BackgroundProperty, "BG");
            Grid.SetRow(overviewLayer, 6);
            overviewLayer.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            overviewLayer.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            var head = new Grid { Margin = new Thickness(16, 14, 16, 10) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var add = new Btn("TONAL", "TONAL", 17) { Width = 50, Height = 50 };
            var ai = Ui.Icon("plus", 24); ai.HorizontalAlignment = HorizontalAlignment.Center; ai.VerticalAlignment = VerticalAlignment.Center;
            AddTintDark(ai);
            add.Child = ai; add.ToolTip = "New tab";
            add.Click += () => { HideOverviewQuiet(); NewTab("", priv); };
            head.Children.Add(add);

            ovTrack = new Grid { Height = 50, VerticalAlignment = VerticalAlignment.Center };
            var tr = new Border { CornerRadius = new CornerRadius(24), Padding = new Thickness(4) };
            tr.SetResourceReference(Border.BackgroundProperty, "SOFT");
            var inner = new Grid { Width = 116, Height = 42 };
            ovIndicator = new Border { Width = 58, Height = 42, CornerRadius = new CornerRadius(19), HorizontalAlignment = HorizontalAlignment.Left, RenderTransform = new TranslateTransform() };
            ovIndicator.SetResourceReference(Border.BackgroundProperty, "SHADE");
            inner.Children.Add(ovIndicator);
            var pair = new StackPanel { Orientation = Orientation.Horizontal };
            var n = Btn.Icon("globe", 58, 42, 22, 19); n.ToolTip = "Tabs"; n.Click += () => { SetMode(false, true); RenderOverview(); };
            var p = Btn.Icon("eye_off", 58, 42, 22, 19); p.ToolTip = "Private tabs"; p.Click += () => { SetMode(true, true); RenderOverview(); };
            pair.Children.Add(n); pair.Children.Add(p);
            inner.Children.Add(pair);
            tr.Child = inner;
            ovTrack.Children.Add(tr);
            Grid.SetColumn(ovTrack, 2); head.Children.Add(ovTrack);

            var trash = Btn.Icon("trash", 46, 46, 22, 23); trash.ToolTip = "Close all tabs";
            trash.Click += () => { foreach (var t in Visible.ToList()) CloseTab(t, true); HideOverviewQuiet(); active = null; if (priv) SetMode(false, true); NewTab(""); };
            Grid.SetColumn(trash, 4); head.Children.Add(trash);
            var close = Btn.Icon("close", 46, 46, 22, 23); close.ToolTip = "Close";
            close.Click += () => HideOverview();
            Grid.SetColumn(close, 5); head.Children.Add(close);
            overviewLayer.Children.Add(head);

            var sv = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            Grid.SetRow(sv, 1);
            overviewBody = new StackPanel { Margin = new Thickness(10, 4, 10, 24) };
            sv.Content = overviewBody;
            overviewLayer.Children.Add(sv);
            root.Children.Add(overviewLayer);
        }

        void AddTintDark(FrameworkElement icon)
        {
            // the plus on the tonal button is drawn in a fixed dark ink, as on Android
            var vb = icon as Viewbox;
            if (vb == null) return;
            var cv = vb.Child as Canvas;
            if (cv == null) return;
            foreach (var el in cv.Children.OfType<System.Windows.Shapes.Path>())
            {
                el.Stroke = new SolidColorBrush(Color.FromRgb(0x1B, 0x1F, 0x1D));
            }
        }

        void ShowOverview()
        {
            CloseMenus(); CloseFind();
            var t = active;
            if (t != null && !t.Home) t.CaptureThumb().ContinueWith(x => Dispatcher.BeginInvoke(new Action(() => { if (overviewLayer.Visibility == Visibility.Visible) RenderOverview(); })));
            overviewLayer.Visibility = Visibility.Visible;
            UpdateViews(); RenderOverview();
        }

        void HideOverview()
        {
            overviewLayer.Visibility = Visibility.Collapsed;
            UpdateViews();
            if (active == null) NewTab("");
            else if (active.Home) RenderHome();
            else if (active.Wv != null) active.Wv.Focus();
        }

        void HideOverviewQuiet() { if (overviewLayer != null) { overviewLayer.Visibility = Visibility.Collapsed; UpdateViews(); } }

        void RenderOverview()
        {
            var tt = ovIndicator.RenderTransform as TranslateTransform;
            if (tt != null) tt.BeginAnimation(TranslateTransform.XProperty, new System.Windows.Media.Animation.DoubleAnimation(priv ? 58 : 0, TimeSpan.FromMilliseconds(260)) { EasingFunction = new System.Windows.Media.Animation.CubicEase { EasingMode = System.Windows.Media.Animation.EasingMode.EaseOut } });
            overviewBody.Children.Clear();
            var list = Visible.ToList();
            if (list.Count == 0)
            {
                var e = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 70, 0, 0) };
                var h = Ui.Txt("No tabs open", 26, "INK", true); h.HorizontalAlignment = HorizontalAlignment.Center; e.Children.Add(h);
                var sub = Ui.Txt("Open a tab to start browsing", 15, "MUTED"); sub.HorizontalAlignment = HorizontalAlignment.Center; sub.Margin = new Thickness(0, 8, 0, 0); e.Children.Add(sub);
                var open = new Btn("ACCENT", "ACCENT", 26) { Margin = new Thickness(0, 26, 0, 0), HorizontalAlignment = HorizontalAlignment.Center };
                var ot = Ui.Txt("New tab", 16, "WHITE", true); ot.Margin = new Thickness(34, 14, 34, 14); open.Child = ot;
                open.Click += () => { HideOverviewQuiet(); NewTab(""); };
                e.Children.Add(open);
                overviewBody.Children.Add(e);
                return;
            }
            int cols = ActualWidth >= 900 ? 3 : 2;
            foreach (var g in Store.D.Groups.ToList())
            {
                var members = list.Where(t => t.GroupId == g.Id).ToList();
                if (members.Count == 0) continue;
                var col = GroupColor(g);
                var section = new Border { CornerRadius = new CornerRadius(22), Padding = new Thickness(6, 4, 6, 6), Margin = new Thickness(0, 0, 0, 10), Background = new SolidColorBrush(Color.FromArgb(0x26, col.R, col.G, col.B)) };
                var sp = new StackPanel();
                var h = new Grid { Margin = new Thickness(12, 8, 8, 4) };
                h.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                h.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                h.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                h.Children.Add(new Border { Width = 14, Height = 14, CornerRadius = new CornerRadius(7), Background = new SolidColorBrush(col), Margin = new Thickness(0, 0, 10, 0), VerticalAlignment = VerticalAlignment.Center });
                var nm = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
                nm.Children.Add(Ui.Txt(g.Name, 16, "INK", true));
                nm.Children.Add(Ui.Txt(members.Count == 1 ? "  ·  1 tab" : "  ·  " + members.Count + " tabs", 14, "MUTED"));
                Grid.SetColumn(nm, 1); h.Children.Add(nm);
                var edit = Btn.Icon("tune", 38, 38, 20, 19);
                var gg = g;
                edit.Click += () => GroupMenu(gg, edit);
                Grid.SetColumn(edit, 2); h.Children.Add(edit);
                sp.Children.Add(h);
                sp.Children.Add(CardGrid(members, cols));
                section.Child = sp;
                overviewBody.Children.Add(section);
            }
            var loose = list.Where(t => GroupOf(t) == null).ToList();
            if (loose.Count > 0) overviewBody.Children.Add(CardGrid(loose, cols));
        }

        FrameworkElement CardGrid(List<Tab> ts, int cols)
        {
            var ug = new System.Windows.Controls.Primitives.UniformGrid { Columns = cols };
            foreach (var t in ts) ug.Children.Add(TabCard(t));
            return ug;
        }

        // One tab like Brave's: the site and a close button on top, the page's picture below.
        FrameworkElement TabCard(Tab t)
        {
            bool on = t == active;
            var wrap = new Grid { Margin = new Thickness(6) };
            var card = new Border { CornerRadius = new CornerRadius(18), BorderThickness = new Thickness(3), ClipToBounds = true, Cursor = Cursors.Hand };
            card.SetResourceReference(Border.BackgroundProperty, "TILE");
            if (on) card.SetResourceReference(Border.BorderBrushProperty, "LINK"); else card.BorderBrush = Brushes.Transparent;
            var col = new StackPanel();
            var top = new Grid { Height = 44, Margin = new Thickness(12, 0, 2, 0) };
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            FrameworkElement fav;
            if (t.Fav != null && !t.Home && !t.Priv) fav = new Image { Source = t.Fav, Width = 22, Height = 22 };
            else
            {
                var lt = Ui.Txt((t.Label.Length > 0 ? t.Label.Substring(0, 1) : "?").ToUpperInvariant(), 11); lt.HorizontalAlignment = HorizontalAlignment.Center; lt.VerticalAlignment = VerticalAlignment.Center;
                var fb = new Border { Width = 22, Height = 22, CornerRadius = new CornerRadius(11), Child = lt };
                fb.SetResourceReference(Border.BackgroundProperty, "SHADE");
                fav = fb;
            }
            fav.Margin = new Thickness(0, 0, 10, 0); fav.VerticalAlignment = VerticalAlignment.Center;
            top.Children.Add(fav);
            var tt = Ui.Txt(t.Label, 14, "INK", on); tt.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(tt, 1); top.Children.Add(tt);
            var x = Btn.Icon("close", 42, 42, 16, 21);
            x.Click += () => { CloseTab(t, true); AfterOverviewClose(); };
            Grid.SetColumn(x, 2); top.Children.Add(x);
            col.Children.Add(top);
            var pic = new Border { Height = 168, CornerRadius = new CornerRadius(13), Margin = new Thickness(6, 0, 6, 6), ClipToBounds = true };
            pic.SetResourceReference(Border.BackgroundProperty, "SHADE");
            if (t.Thumb != null) pic.Child = new Image { Source = t.Thumb, Stretch = Stretch.UniformToFill, VerticalAlignment = VerticalAlignment.Top };
            col.Children.Add(pic);
            card.Child = col;
            wrap.Children.Add(card);
            card.MouseLeftButtonUp += (s, e) => { if (!x.IsMouseOver) Activate(t); };
            card.MouseRightButtonUp += (s, e) => { TabMenu(t, card); e.Handled = true; };
            return wrap;
        }

        void AfterOverviewClose()
        {
            if (!Visible.Any()) { HideOverviewQuiet(); active = null; NewTab(""); return; }
            if (active == null || !tabs.Contains(active)) active = Visible.First();
            RenderOverview(); RebuildStrip(); SyncChrome();
        }
    }
}
