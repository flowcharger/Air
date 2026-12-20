using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Air
{
    // Palette and helpers, ported from Air for Android's UiKit.kt. Colours live as resources so a theme change repaints everything.
    public static class C
    {
        public static bool Dark = true;
        static readonly Dictionary<string, uint[]> Pal = new Dictionary<string, uint[]>
        {
            // key           dark         light
            ["INK"] = new uint[] { 0xFFF0F0F2, 0xFF1C1D21 },
            ["MUTED"] = new uint[] { 0xFFA0A1A8, 0xFF5E606B },
            ["LINE"] = new uint[] { 0xFF303136, 0xFFE1E2E7 },
            ["BAR"] = new uint[] { 0xFF161618, 0xFFFFFFFF },
            ["BG"] = new uint[] { 0xFF101012, 0xFFFFFFFF },
            ["FIELD"] = new uint[] { 0xFF26272B, 0xFFF1F2F5 },
            ["SOFT"] = new uint[] { 0xFF26272B, 0xFFF1F2F5 },
            ["SHADE"] = new uint[] { 0x1FFFFFFF, 0x14000000 },
            ["CARD"] = new uint[] { 0xFF1C1C1F, 0xFFF6F7F9 },
            ["STRIP"] = new uint[] { 0xFF2B2C30, 0xFFE8E9ED },
            ["LINK"] = new uint[] { 0xFFA0A5FF, 0xFF4C54D2 },
            ["TILE"] = new uint[] { 0xFF2B2C30, 0xFFF1F3F4 },
            ["HOVER"] = new uint[] { 0x24FFFFFF, 0x12000000 },
            ["ACCENT"] = new uint[] { 0xFF6C71F5, 0xFF6C71F5 },
            ["TONAL"] = new uint[] { 0xFFC5C9F6, 0xFFD6DDFF },
            ["DANGER"] = new uint[] { 0xFFFF6B5E, 0xFFD93025 },
            ["MINT"] = new uint[] { 0xFF303136, 0xFFE6E8EE },
            ["ON_INK"] = new uint[] { 0xFF101012, 0xFFFFFFFF },
            ["WHITE"] = new uint[] { 0xFFFFFFFF, 0xFFFFFFFF },
        };

        public static Color Hex(uint v) { return Color.FromArgb((byte)(v >> 24), (byte)(v >> 16), (byte)(v >> 8), (byte)v); }

        public static void Apply(bool dark)
        {
            Dark = dark;
            var res = Application.Current.Resources;
            foreach (var kv in Pal)
            {
                var col = Hex(kv.Value[dark ? 0 : 1]);
                var b = res[kv.Key] as SolidColorBrush;
                if (b == null || b.IsFrozen) res[kv.Key] = new SolidColorBrush(col); else b.Color = col;
            }
        }

        public static Color Col(string key) { return Hex(Pal[key][Dark ? 0 : 1]); }
        public static Brush Fixed(string key) { return new SolidColorBrush(Col(key)); }
        public static SolidColorBrush Solid(uint argb) { return new SolidColorBrush(Hex(argb)); }
    }

    public static class Ui
    {
        // Android dp are 1/160 inch, WPF units 1/96 inch: scale everything drawn by Air so it keeps its proportions.
        public const double Scale = 1.3;
        public static ScaleTransform Zoom() { return new ScaleTransform(Scale, Scale); }
        public static readonly FontFamily Font = new FontFamily("Segoe UI Variable Text, Segoe UI");

        public static void Res(FrameworkElement e, DependencyProperty p, string key) { e.SetResourceReference(p, key); }

        public static TextBlock Txt(string s, double size = 14, string key = "INK", bool bold = false)
        {
            var t = new TextBlock { Text = s, FontSize = size, FontFamily = Font, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
            t.SetResourceReference(TextBlock.ForegroundProperty, key);
            if (bold) t.FontWeight = FontWeights.SemiBold;
            return t;
        }

        static Brush BrushFor(string spec, string inkKey, out bool isRes, out string resKey)
        {
            isRes = false; resKey = null;
            if (spec == "none") return null;
            if (spec == "ink") { isRes = true; resKey = inkKey; return null; }
            return new SolidColorBrush(C.Hex(Convert.ToUInt32(spec.Substring(1), 16)));
        }

        // An icon from Air for Android, drawn from its own vector data.
        public static FrameworkElement Icon(string name, double size = 22, string key = "INK")
        {
            IconDef def;
            if (!IconData.All.TryGetValue(name, out def)) def = IconData.All["info"];
            var canvas = new Canvas { Width = def.View, Height = def.View };
            foreach (var p in def.Paths)
            {
                var path = new Path { Data = Geometry.Parse((p.EvenOdd ? "F1 " : "") + p.D) };
                bool r; string rk;
                var f = BrushFor(p.Fill, key, out r, out rk);
                if (r) path.SetResourceReference(Shape.FillProperty, rk); else if (f != null) path.Fill = f;
                var s = BrushFor(p.Stroke, key, out r, out rk);
                if (r) path.SetResourceReference(Shape.StrokeProperty, rk); else if (s != null) path.Stroke = s;
                if (p.Stroke != "none")
                {
                    path.StrokeThickness = p.W;
                    path.StrokeStartLineCap = p.Cap == 1 ? PenLineCap.Round : p.Cap == 2 ? PenLineCap.Square : PenLineCap.Flat;
                    path.StrokeEndLineCap = path.StrokeStartLineCap;
                    path.StrokeLineJoin = p.Join == 1 ? PenLineJoin.Round : p.Join == 2 ? PenLineJoin.Bevel : PenLineJoin.Miter;
                }
                canvas.Children.Add(path);
            }
            return new Viewbox { Width = size, Height = size, Child = canvas, IsHitTestVisible = false };
        }

        public static Border Box(string bgKey, double radius = 0, Thickness? pad = null)
        {
            var b = new Border { CornerRadius = new CornerRadius(radius) };
            if (bgKey != null) b.SetResourceReference(Border.BackgroundProperty, bgKey);
            if (pad.HasValue) b.Padding = pad.Value;
            return b;
        }

        public static void Line(Border b, string key, double thickness = 1)
        {
            b.SetResourceReference(Border.BorderBrushProperty, key);
            b.BorderThickness = new Thickness(thickness);
        }

        public static System.Windows.Media.Effects.DropShadowEffect Shadow()
        {
            return new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 24, ShadowDepth = 6, Direction = 270, Opacity = 0.35, Color = Colors.Black };
        }

        public static Color Tint(string host)
        {
            int h = 0;
            foreach (char c in host) h = h * 31 + c;
            double hue = Math.Abs((long)h) % 360;
            return FromHsl(hue, C.Dark ? 0.38 : 0.48, C.Dark ? 0.42 : 0.60);
        }

        public static Color FromHsl(double h, double s, double l)
        {
            double c = (1 - Math.Abs(2 * l - 1)) * s, x = c * (1 - Math.Abs((h / 60) % 2 - 1)), m = l - c / 2, r = 0, g = 0, b = 0;
            if (h < 60) { r = c; g = x; } else if (h < 120) { r = x; g = c; } else if (h < 180) { g = c; b = x; }
            else if (h < 240) { g = x; b = c; } else if (h < 300) { r = x; b = c; } else { r = c; b = x; }
            return Color.FromRgb((byte)((r + m) * 255), (byte)((g + m) * 255), (byte)((b + m) * 255));
        }

        public static string HostOf(string url)
        {
            try { var h = new Uri(url).Host; return h.StartsWith("www.") ? h.Substring(4) : h; } catch { return ""; }
        }
        public static bool IsWeb(string url) { return url != null && (url.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || url.StartsWith("https://", StringComparison.OrdinalIgnoreCase)); }
        public static string Pretty(string url)
        {
            if (url == null) return "";
            if (url.StartsWith("https://")) url = url.Substring(8);
            if (url.EndsWith("/") && url.IndexOf('/') == url.Length - 1) url = url.TrimEnd('/');
            return url;
        }
    }
}
