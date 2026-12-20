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
        Grid overviewLayer;
        StackPanel overviewBody;
        Btn ovModeNormal, ovModePriv;
        TextBlock ovTitle;

        void BuildOverview()
        {
            overviewLayer = new Grid { Visibility = Visibility.Collapsed };
            overviewLayer.SetResourceReference(Panel.BackgroundProperty, "BG");
            Grid.SetRow(overviewLayer, 6);
            overviewLayer.RowDefinitions.Add(new RowDefinition { Height = new GridLength(64) });
            overviewLayer.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            var head = new Grid { Margin = new Thickness(20, 0, 20, 0) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var close = Btn.Icon("close", 44, 44, 22, 22); close.Click += () => HideOverview();
            head.Children.Add(close);
            var toggle = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            ovModeNormal = new Btn(null, "SHADE", 18) { Height = 36 }; ovModePriv = new Btn(null, "SHADE", 18) { Height = 36 };
            ovModeNormal.Click += () => { SetMode(false, true); RenderOverview(); };
            ovModePriv.Click += () => { SetMode(true, true); RenderOverview(); };
            toggle.Children.Add(ovModeNormal); toggle.Children.Add(ovModePriv);
            Grid.SetColumn(toggle, 1); head.Children.Add(toggle);
            var right = new StackPanel { Orientation = Orientation.Horizontal };
            var trash = Btn.Icon("trash", 44, 44, 22, 22); trash.ToolTip = "Close all tabs";
            trash.Click += () => { foreach (var t in Visible.ToList()) CloseTab(t, true); HideOverviewQuiet(); active = null; NewTab(""); };
            var add = Btn.Icon("plus", 44, 44, 22, 22); add.ToolTip = "New tab";
            add.Click += () => NewTab("");
            right.Children.Add(trash); right.Children.Add(add);
            Grid.SetColumn(right, 2); head.Children.Add(right);
            overviewLayer.Children.Add(head);

            var sv = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            Grid.SetRow(sv, 1);
            overviewBody = new StackPanel { Margin = new Thickness(24, 0, 24, 24) };
            sv.Content = overviewBody;
            overviewLayer.Children.Add(sv);
            root.Children.Add(overviewLayer);
        }

        void ModeBtn(Btn b, string text, bool on)
        {
            b.Child = null;
            var t = Ui.Txt(text, 13.5, on ? "WHITE" : "INK", true); t.Margin = new Thickness(18, 0, 18, 0);
            b.Child = t;
            b.Background = on ? (Brush)Application.Current.Resources["ACCENT"] : Brushes.Transparent;
            if (on) b.SetResourceReference(Border.BackgroundProperty, "ACCENT");
        }

        void ShowOverview()
        {
            CloseMenus(); CloseFind();
            var t = active;
            if (t != null && !t.Home) { var tt = t; tt.CaptureThumb().ContinueWith(x => Dispatcher.BeginInvoke(new Action(() => { if (overlayOpen) RenderOverview(); }))); }
            overviewLayer.Visibility = Visibility.Visible;
            UpdateViews(); RenderOverview();
        }

        void HideOverview()
        {
            overviewLayer.Visibility = Visibility.Collapsed;
            UpdateViews();
            if (active != null && active.Home) RenderHome();
            else if (active != null && active.Wv != null) active.Wv.Focus();
        }

        void HideOverviewQuiet() { if (overviewLayer != null) { overviewLayer.Visibility = Visibility.Collapsed; UpdateViews(); } }

        void RenderOverview()
        {
            ModeBtn(ovModeNormal, "Tabs", !priv); ModeBtn(ovModePriv, "InPrivate", priv);
            overviewBody.Children.Clear();
            var list = Visible.ToList();
            if (list.Count == 0)
            {
                var e = Ui.Txt(priv ? "No InPrivate tabs" : "No tabs open", 16, "MUTED"); e.HorizontalAlignment = HorizontalAlignment.Center; e.Margin = new Thickness(0, 80, 0, 0);
                overviewBody.Children.Add(e);
                return;
            }
            var loose = list.Where(t => GroupOf(t) == null).ToList();
            if (loose.Count > 0) overviewBody.Children.Add(CardGrid(loose));
            foreach (var g in Store.D.Groups)
            {
                var gt = list.Where(t => t.GroupId == g.Id).ToList();
                if (gt.Count == 0) continue;
                var col = GroupColor(g);
                var h = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(4, 22, 0, 10) };
                h.Children.Add(new Border { Width = 12, Height = 12, CornerRadius = new CornerRadius(6), Background = new SolidColorBrush(col), Margin = new Thickness(0, 0, 10, 0), VerticalAlignment = VerticalAlignment.Center });
                h.Children.Add(Ui.Txt(g.Name, 15, "INK", true));
                h.Children.Add(Ui.Txt("  " + gt.Count, 14, "MUTED"));
                overviewBody.Children.Add(h);
                overviewBody.Children.Add(CardGrid(gt));
            }
        }

        FrameworkElement CardGrid(List<Tab> ts)
        {
            var wp = new WrapPanel();
            foreach (var t in ts) wp.Children.Add(TabCard(t));
            return wp;
        }

        FrameworkElement TabCard(Tab t)
        {
            bool on = t == active;
            var b = new Btn("CARD", "SHADE", 18) { Width = 268, Height = 210, Margin = new Thickness(0, 0, 14, 14) };
            var outer = new Border { CornerRadius = new CornerRadius(18), BorderThickness = new Thickness(2), IsHitTestVisible = false };
            if (on) outer.SetResourceReference(Border.BorderBrushProperty, "LINK"); else outer.SetResourceReference(Border.BorderBrushProperty, "LINE");
            var g = new Grid { IsHitTestVisible = false };
            g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(44) });
            g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            var head = new Grid { Margin = new Thickness(12, 0, 4, 0) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var fav = t.Fav != null && !t.Home ? (FrameworkElement)new Image { Source = t.Fav, Width = 16, Height = 16 } : LogoImg(18);
            fav.Margin = new Thickness(0, 0, 8, 0); fav.VerticalAlignment = VerticalAlignment.Center; head.Children.Add(fav);
            var tt = Ui.Txt(t.Label, 13.5, "INK", true); tt.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(tt, 1); head.Children.Add(tt);
            g.Children.Add(head);
            var pic = new Border { Margin = new Thickness(8, 0, 8, 8), CornerRadius = new CornerRadius(12), ClipToBounds = true };
            pic.SetResourceReference(Border.BackgroundProperty, "BG");
            Grid.SetRow(pic, 1);
            if (t.Thumb != null) pic.Child = new Image { Source = t.Thumb, Stretch = Stretch.UniformToFill, VerticalAlignment = VerticalAlignment.Top };
            else
            {
                var h = Ui.HostOf(t.Url);
                var l = Ui.Txt(t.Home ? "New tab" : (h.Length > 0 ? h : "…"), 14, "MUTED"); l.HorizontalAlignment = HorizontalAlignment.Center; l.VerticalAlignment = VerticalAlignment.Center;
                pic.Child = l;
            }
            g.Children.Add(pic);
            var wrap = new Grid();
            wrap.Children.Add(g); wrap.Children.Add(outer);
            b.Child = wrap;
            var x = Btn.Icon("close", 30, 30, 16, 15); x.HorizontalAlignment = HorizontalAlignment.Right; x.VerticalAlignment = VerticalAlignment.Top; x.Margin = new Thickness(0, 7, 6, 0);
            x.SetValue(Panel.ZIndexProperty, 5);
            var holder = new Grid(); holder.Children.Add(b); holder.Children.Add(x);
            b.Click += () => Activate(t);
            x.Click += () => { CloseTab(t, true); if (overlayOpen) { if (!Visible.Any()) { HideOverviewQuiet(); NewTab(""); } else { if (!tabs.Contains(active) || active == null) active = Visible.First(); RenderOverview(); RebuildStrip(); SyncChrome(); } } };
            b.MouseRightButtonUp += (s, e) => { TabMenu(t, b); e.Handled = true; };
            return holder;
        }
    }
}
