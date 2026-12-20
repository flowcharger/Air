using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;

namespace Air
{
    // The start page, ported from Air for Android's buildHome() and NewsView:
    // a first screen as tall as the page (nothing on it but the background),
    // then, scrolling down, the NEWS feed of large picture cards.
    public partial class MainWindow
    {
        Grid homeView;
        ScrollViewer homeScroll;
        StackPanel homePage;
        Border homeFirst;
        Border loadPill;
        StackPanel newsList, newsChips;
        string newsFilter = null;
        int homeToken;

        static readonly Brush GlassCard = Frozen(Color.FromArgb(0xCC, 0x2E, 0x31, 0x40));
        static readonly Brush GlassText = Frozen(Colors.White);
        static readonly Brush GlassMuted = Frozen(Color.FromRgb(0xB9, 0xBD, 0xCB));
        static Brush Frozen(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }

        void BuildHome()
        {
            homeView = new Grid { Visibility = Visibility.Collapsed };
            homeScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
            homePage = new StackPanel { LayoutTransform = Ui.Zoom() };
            homeScroll.Content = homePage;
            homeView.Children.Add(homeScroll);

            // "Load new content" shows at the top once you are reading and the news has gone stale.
            var pt = Ui.Txt("Load new content", 14, "WHITE", true); pt.Margin = new Thickness(18, 10, 18, 10);
            loadPill = new Border { CornerRadius = new CornerRadius(22), Child = pt, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 12, 0, 0), Visibility = Visibility.Collapsed, Cursor = Cursors.Hand, Effect = Ui.Shadow() };
            loadPill.SetResourceReference(Border.BackgroundProperty, "LINK");
            loadPill.MouseLeftButtonUp += (s, e) => { loadPill.Visibility = Visibility.Collapsed; LoadNews(true); };
            homeView.Children.Add(loadPill);
            homeScroll.ScrollChanged += (s, e) =>
            {
                bool show = homeScroll.VerticalOffset > homeScroll.ViewportHeight * 0.6 && News.IsStale && Store.D.S.NewsOn && !priv;
                loadPill.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
            };
            homeScroll.SizeChanged += (s, e) => { if (homeFirst != null) homeFirst.Height = Math.Max(100, homeScroll.ActualHeight / Ui.Scale); };
            PagesHost.Children.Add(homeView);
        }

        static Color G(uint rgb) { return Color.FromRgb((byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb); }

        // ThemeBg.make(): plain, or a top-to-bottom gradient per preset, or the picked picture.
        void PaintHomeBg()
        {
            var bg = Store.D.S.Bg ?? "plain";
            if (bg == "picture" && System.IO.File.Exists(Store.D.S.BgImage ?? ""))
            {
                try
                {
                    var bi = new BitmapImage(); bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.UriSource = new Uri(Store.D.S.BgImage); bi.EndInit();
                    homeView.Background = new ImageBrush(bi) { Stretch = Stretch.UniformToFill };
                    return;
                }
                catch { }
            }
            uint[] g = null; bool d = C.Dark;
            switch (bg)
            {
                case "gold": g = d ? new uint[] { 0x2A2306, 0x161618 } : new uint[] { 0xFFF1CC, 0xFBFAF4 }; break;
                case "blush": g = d ? new uint[] { 0x2C1A20, 0x161618 } : new uint[] { 0xFBE0E8, 0xFBF6F7 }; break;
                case "sage": g = d ? new uint[] { 0x1F2A22, 0x161618 } : new uint[] { 0xDDEBD8, 0xF4F6EF }; break;
                case "sky": g = d ? new uint[] { 0x182534, 0x161618 } : new uint[] { 0xD8ECFA, 0xF3F8FC }; break;
            }
            if (g == null) homeView.SetResourceReference(Panel.BackgroundProperty, "BG");
            else homeView.Background = new LinearGradientBrush(G(g[0]), G(g[1]), 90);
        }

        public void RenderHome()
        {
            PaintHomeBg();
            homePage.Children.Clear();
            homeFirst = new Border { Height = Math.Max(100, (homeScroll.ActualHeight > 0 ? homeScroll.ActualHeight : 500) / Ui.Scale) };
            homePage.Children.Add(homeFirst);
            if (!Store.D.S.NewsOn || priv) return;

            // CappedFrame(660) centred, column padding 16,8,16,40
            var column = new StackPanel { MaxWidth = 660, HorizontalAlignment = HorizontalAlignment.Stretch, Margin = new Thickness(16, 8, 16, 40) };
            var head = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(2, 8, 18, 8) };
            head.Children.Add(new Border { Width = 3, Height = 30, CornerRadius = new CornerRadius(2), Background = GlassText, Margin = new Thickness(0, 0, 10, 0) });
            var nt = new TextBlock { Text = "NEWS", FontSize = 28, FontWeight = FontWeights.Bold, Foreground = GlassText, FontFamily = Ui.Font, Effect = new DropShadowEffect { BlurRadius = 8, ShadowDepth = 2, Direction = 270, Opacity = 0.6, Color = Colors.Black } };
            head.Children.Add(nt);
            head.Margin = new Thickness(2, 8, 18, 20);
            column.Children.Add(head);

            var chipScroll = new ScrollViewer { HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Margin = new Thickness(0, 0, 0, 12) };
            newsChips = new StackPanel { Orientation = Orientation.Horizontal };
            chipScroll.Content = newsChips;
            column.Children.Add(chipScroll);
            newsList = new StackPanel();
            column.Children.Add(newsList);
            homePage.Children.Add(column);
            LoadNews(false);
        }

        List<NewsItem> newsItems = new List<NewsItem>();

        async void LoadNews(bool force)
        {
            if (newsList == null) return;
            int tok = ++homeToken;
            var list = newsList; var chips = newsChips;
            var chosen = Store.D.S.NewsSources.Where(i => News.Feeds.ContainsKey(i)).ToList();
            DrawChips(chosen);
            if (chosen.Count == 0) { Status("No news channels chosen. Pick some in Settings > General > News."); return; }
            if (newsItems.Count == 0) Status("Loading news...");
            List<NewsItem> items;
            try { items = await News.Fetch(chosen, force); } catch { items = new List<NewsItem>(); }
            if (tok != homeToken || list != newsList) return;
            if (items.Count > 0) newsItems = items;
            DrawNews();
        }

        void Status(string msg)
        {
            newsList.Children.Clear();
            var t = new TextBlock { Text = msg, FontSize = 14, Foreground = GlassText, FontFamily = Ui.Font, TextWrapping = TextWrapping.Wrap };
            newsList.Children.Add(new Border { Background = GlassCard, CornerRadius = new CornerRadius(14), Padding = new Thickness(16, 14, 16, 14), Child = t });
        }

        void DrawChips(List<string> chosen)
        {
            newsChips.Children.Clear();
            if (newsFilter != null && !chosen.Contains(newsFilter)) newsFilter = null;
            Action<string, string> chip = (label, id) =>
            {
                bool on = newsFilter == id;
                var t = new TextBlock { Text = label, FontSize = 14, Foreground = GlassText, FontFamily = Ui.Font, FontWeight = on ? FontWeights.Bold : FontWeights.Normal };
                var b = new Border { CornerRadius = new CornerRadius(17), Padding = new Thickness(14, 7, 14, 7), Margin = new Thickness(0, 0, 8, 0), Cursor = Cursors.Hand, Child = t };
                b.Background = on ? Frozen(Color.FromRgb(0x3B, 0x6F, 0xE0)) : GlassCard;
                b.MouseLeftButtonUp += (s, e) => { newsFilter = id; DrawChips(chosen); DrawNews(); };
                newsChips.Children.Add(b);
            };
            chip("All", null);
            foreach (var id in chosen) chip(News.Feeds[id][0], id);
        }

        void DrawNews()
        {
            var shown = newsItems.Where(i => newsFilter == null || i.SourceId == newsFilter).ToList();
            if (shown.Count == 0) { Status("Couldn't load the news. Check your connection."); return; }
            newsList.Children.Clear();
            foreach (var it in shown) newsList.Children.Add(NewsCard(it));
        }

        FrameworkElement NewsCard(NewsItem it)
        {
            var card = new Border { Background = GlassCard, CornerRadius = new CornerRadius(18), Margin = new Thickness(0, 0, 0, 16), Cursor = Cursors.Hand, ClipToBounds = true };
            var col = new StackPanel();
            if (!string.IsNullOrEmpty(it.Image))
            {
                var img = new Image { Stretch = Stretch.UniformToFill };
                try { var bi = new BitmapImage(); bi.BeginInit(); bi.DecodePixelWidth = 700; bi.CacheOption = BitmapCacheOption.OnLoad; bi.UriSource = new Uri(it.Image); bi.EndInit(); img.Source = bi; } catch { }
                var frame = new Border { Background = new SolidColorBrush(Color.FromArgb(0x33, 255, 255, 255)), Child = img, ClipToBounds = true };
                frame.SizeChanged += (s, e) => { frame.Height = e.NewSize.Width * 9 / 16; };
                frame.Height = 660 * 9 / 16.0 - 24;
                col.Children.Add(frame);
            }
            var body = new StackPanel { Margin = new Thickness(18, 14, 18, 16) };
            var title = new TextBlock { Text = it.Title, FontSize = 17, FontWeight = FontWeights.Bold, Foreground = GlassText, TextWrapping = TextWrapping.Wrap, TextTrimming = TextTrimming.CharacterEllipsis, MaxHeight = 78, FontFamily = Ui.Font };
            body.Children.Add(title);
            if (it.Time != DateTime.MinValue) body.Children.Add(new TextBlock { Text = News.Ago(it.Time), FontSize = 13, Foreground = GlassMuted, Margin = new Thickness(0, 6, 0, 0), FontFamily = Ui.Font });
            body.Children.Add(new TextBlock { Text = News.Feeds.ContainsKey(it.SourceId ?? "") ? News.Feeds[it.SourceId][0] : (it.Source ?? ""), FontSize = 14, Foreground = GlassText, Margin = new Thickness(0, 8, 0, 0), FontFamily = Ui.Font });
            col.Children.Add(body);
            card.Child = col;
            var link = it.Link;
            card.MouseLeftButtonUp += (s, e) => Navigate(link);
            return card;
        }
    }
}
