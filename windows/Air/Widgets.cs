using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;

namespace Air
{
    // A flat button with a hover tint, no default WPF chrome.
    public class Btn : Border
    {
        public event Action Click;
        readonly string rest, hover;
        bool down;

        public Btn(string rest = null, string hover = "HOVER", double radius = 12)
        {
            this.rest = rest; this.hover = hover;
            CornerRadius = new CornerRadius(radius);
            Cursor = Cursors.Hand;
            Paint(false);
        }

        void Paint(bool on)
        {
            if (on) SetResourceReference(BackgroundProperty, hover);
            else if (rest != null) SetResourceReference(BackgroundProperty, rest);
            else Background = Brushes.Transparent;
        }

        public void Fire() { if (Click != null) Click(); }
        protected override void OnMouseEnter(MouseEventArgs e) { base.OnMouseEnter(e); Paint(true); }
        protected override void OnMouseLeave(MouseEventArgs e) { base.OnMouseLeave(e); Paint(false); down = false; }
        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e) { down = true; CaptureMouse(); e.Handled = true; }
        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
        {
            if (down) { down = false; ReleaseMouseCapture(); if (IsMouseOver) Fire(); }
            e.Handled = true;
        }

        public static Btn Icon(string name, double w = 38, double h = 40, double size = 22, double radius = 12, string key = "INK")
        {
            var b = new Btn(null, "HOVER", radius) { Width = w, Height = h };
            var ic = Ui.Icon(name, size, key);
            ic.HorizontalAlignment = HorizontalAlignment.Center; ic.VerticalAlignment = VerticalAlignment.Center;
            b.Child = ic;
            return b;
        }

        public void SetIcon(string name, double size = 22, string key = "INK")
        {
            var ic = Ui.Icon(name, size, key);
            ic.HorizontalAlignment = HorizontalAlignment.Center; ic.VerticalAlignment = VerticalAlignment.Center;
            Child = ic;
        }

        public bool Enabled { set { IsEnabled = value; Opacity = value ? 1 : 0.3; } }
    }

    // Air's switch: a track and a thumb that glides.
    public class AirSwitch : Grid
    {
        readonly Border track;
        readonly Ellipse thumb;
        readonly TranslateTransform tt = new TranslateTransform();
        bool on;
        public event Action<bool> Toggled;
        public bool On { get { return on; } }

        public AirSwitch(bool value)
        {
            Width = 46; Height = 28; Cursor = Cursors.Hand;
            track = new Border { CornerRadius = new CornerRadius(14) };
            thumb = new Ellipse { Width = 21, Height = 21, Fill = Brushes.White, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(4, 0, 0, 0), RenderTransform = tt };
            Children.Add(track); Children.Add(thumb);
            Set(value, false);
        }

        public void Set(bool v, bool animate)
        {
            on = v;
            if (v) track.SetResourceReference(Border.BackgroundProperty, "ACCENT"); else track.Background = new SolidColorBrush(Color.FromArgb(0x66, 0x80, 0x80, 0x80));
            double to = v ? 17 : 0;
            if (animate) tt.BeginAnimation(TranslateTransform.XProperty, new DoubleAnimation(to, TimeSpan.FromMilliseconds(180)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
            else { tt.BeginAnimation(TranslateTransform.XProperty, null); tt.X = to; }
        }

        public void Flip() { Set(!on, true); if (Toggled != null) Toggled(on); }
        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) { Flip(); e.Handled = true; }
    }

    // Lays tabs out like Chrome: every tab shares the width, the "+" button follows the last one.
    public class TabPanel : Panel
    {
        public static readonly DependencyProperty KindProperty = DependencyProperty.RegisterAttached("Kind", typeof(int), typeof(TabPanel), new PropertyMetadata(0));
        public static void SetKind(DependencyObject o, int v) { o.SetValue(KindProperty, v); }
        public static int GetKind(DependencyObject o) { return (int)o.GetValue(KindProperty); } // 0 tab, 1 chip, 2 plus

        protected override Size MeasureOverride(Size avail)
        {
            double fixedW = 0; int tabs = 0;
            foreach (UIElement c in InternalChildren)
            {
                int k = GetKind(c);
                if (k == 0) { tabs++; continue; }
                c.Measure(new Size(double.PositiveInfinity, avail.Height));
                fixedW += c.DesiredSize.Width;
            }
            double each = tabs == 0 ? 0 : Math.Max(150, Math.Min(320, (avail.Width - fixedW) / tabs));
            double used = fixedW;
            foreach (UIElement c in InternalChildren)
                if (GetKind(c) == 0) { c.Measure(new Size(each, avail.Height)); used += each; }
            return new Size(Math.Min(used, double.IsInfinity(avail.Width) ? used : avail.Width), avail.Height);
        }

        protected override Size ArrangeOverride(Size size)
        {
            double x = 0;
            foreach (UIElement c in InternalChildren)
            {
                double w = c.DesiredSize.Width;
                c.Arrange(new Rect(x, 0, w, size.Height));
                x += w;
            }
            return size;
        }
    }

    // A floating card (menu, gear panel, suggestions): rounded, with a soft shadow.
    public class PopCard
    {
        public readonly Popup Pop;
        public readonly Border Card;
        public event Action Closed;
        double width;

        public PopCard(double width)
        {
            this.width = width;
            Card = new Border { CornerRadius = new CornerRadius(24), Padding = new Thickness(8), Width = width, Effect = Ui.Shadow(), Margin = new Thickness(18), LayoutTransform = Ui.Zoom() };
            Card.SetResourceReference(Border.BackgroundProperty, "BAR");
            Ui.Line(Card, "LINE");
            Pop = new Popup { AllowsTransparency = true, StaysOpen = false, Child = Card, PopupAnimation = PopupAnimation.Fade };
            Pop.Closed += (s, e) => { if (Closed != null) Closed(); };
        }

        public bool IsOpen { get { return Pop.IsOpen; } }
        public void Close() { Pop.IsOpen = false; }
        public void SetContent(UIElement c) { Card.Child = c; }

        // Opens below `target`, its right edge lined up with the target's right edge.
        public void ShowBelowRight(FrameworkElement target)
        {
            Pop.PlacementTarget = target;
            Pop.Placement = PlacementMode.Custom;
            double w = width + 36;
            Pop.CustomPopupPlacementCallback = (popupSize, targetSize, offset) => new[] { new CustomPopupPlacement(new Point(targetSize.Width - popupSize.Width + 10, targetSize.Height - 6), PopupPrimaryAxis.None) };
            Pop.IsOpen = true;
        }

        public void ShowBelowLeft(FrameworkElement target)
        {
            Pop.PlacementTarget = target;
            Pop.Placement = PlacementMode.Custom;
            Pop.CustomPopupPlacementCallback = (popupSize, targetSize, offset) => new[] { new CustomPopupPlacement(new Point(-10, targetSize.Height - 6), PopupPrimaryAxis.None) };
            Pop.IsOpen = true;
        }

        public void ShowAt(FrameworkElement target, Point p)
        {
            Pop.PlacementTarget = target;
            Pop.Placement = PlacementMode.Custom;
            Pop.CustomPopupPlacementCallback = (popupSize, targetSize, offset) => new[] { new CustomPopupPlacement(new Point(p.X - 18, p.Y - 18), PopupPrimaryAxis.None) };
            Pop.IsOpen = true;
        }
    }

    public static class W
    {
        // A list row: icon, title with optional small line, and something on the right.
        public static Btn Row(string icon, string title, string sub, FrameworkElement trailing, Action click, double minH = 56, bool chevron = false)
        {
            var b = new Btn(null, "HOVER", 16) { MinHeight = minH };
            var g = new Grid { Margin = new Thickness(16, 6, 12, 6) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            if (icon != null)
            {
                var ic = Ui.Icon(icon, 22); ic.Margin = new Thickness(0, 0, 14, 0); ic.VerticalAlignment = VerticalAlignment.Center;
                g.Children.Add(ic);
            }
            var st = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            st.Children.Add(Ui.Txt(title, 15, "INK", true));
            if (!string.IsNullOrEmpty(sub))
            {
                var s = Ui.Txt(sub, 12.5, "MUTED"); s.TextWrapping = TextWrapping.Wrap; s.TextTrimming = TextTrimming.None; s.Margin = new Thickness(0, 2, 0, 0);
                st.Children.Add(s);
            }
            Grid.SetColumn(st, 1); g.Children.Add(st);
            FrameworkElement tr = trailing;
            if (tr == null && chevron) { var ch = Ui.Icon("back", 20); ch.RenderTransformOrigin = new Point(0.5, 0.5); ch.RenderTransform = new RotateTransform(180); ch.Opacity = 0.6; tr = ch; }
            if (tr != null) { tr.VerticalAlignment = VerticalAlignment.Center; tr.Margin = new Thickness(10, 0, 0, 0); Grid.SetColumn(tr, 2); g.Children.Add(tr); }
            b.Child = g;
            if (click != null) b.Click += click;
            else b.Cursor = Cursors.Arrow;
            return b;
        }

        public static Border Sep(double margin = 7)
        {
            var s = new Border { Height = 1, Margin = new Thickness(margin, 6, margin, 6) };
            s.SetResourceReference(Border.BackgroundProperty, "LINE");
            return s;
        }

        // A menu item with an icon and one line of text.
        public static Btn Item(string icon, string text, Action click)
        {
            var b = new Btn(null, "HOVER", 14) { Height = 48 };
            var g = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(14, 0, 12, 0) };
            var ic = Ui.Icon(icon, 22); ic.Margin = new Thickness(0, 0, 16, 0); ic.VerticalAlignment = VerticalAlignment.Center;
            g.Children.Add(ic);
            var t = Ui.Txt(text, 15); t.VerticalAlignment = VerticalAlignment.Center;
            g.Children.Add(t);
            b.Child = g;
            b.Click += click;
            return b;
        }

        public static Border CardBox()
        {
            var b = new Border { CornerRadius = new CornerRadius(20), Margin = new Thickness(0, 0, 0, 10), ClipToBounds = true };
            b.SetResourceReference(Border.BackgroundProperty, "CARD");
            Ui.Line(b, "LINE");
            return b;
        }

        public static TextBlock Heading(string s)
        {
            var t = Ui.Txt(s.ToUpperInvariant(), 11.5, "MUTED", true);
            t.Margin = new Thickness(14, 20, 0, 6);
            return t;
        }

        public static Btn Pill(string text, bool on, Action click)
        {
            var b = new Btn(on ? "ACCENT" : "SOFT", "SHADE", 17) { Height = 34, Margin = new Thickness(0, 0, 8, 0) };
            var t = Ui.Txt(text, 13.5, "INK", true);
            t.Foreground = on ? Brushes.White : null;
            if (!on) t.SetResourceReference(TextBlock.ForegroundProperty, "INK");
            t.Margin = new Thickness(16, 0, 16, 0);
            b.Child = t;
            b.Click += click;
            return b;
        }
    }
}
