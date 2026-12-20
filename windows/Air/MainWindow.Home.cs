using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Air
{
    public partial class MainWindow
    {
        Grid homeView;
        ScrollViewer homeScroll;
        StackPanel homeBody;
        int homeToken;

        static readonly Dictionary<string, uint[]> Backs = new Dictionary<string, uint[]>
        {
            ["gold"] = new uint[] { 0xFFFFF3D6, 0xFF2A2415 },
            ["blush"] = new uint[] { 0xFFFFE6EC, 0xFF2D1A20 },
            ["sage"] = new uint[] { 0xFFE3F1E4, 0xFF182118 },
            ["sky"] = new uint[] { 0xFFDDEEFF, 0xFF15202B },
        };

        void BuildHome()
        {
            homeView = new Grid { Visibility = Visibility.Collapsed };
            homeView.SetResourceReference(Panel.BackgroundProperty, "BG");
            homeScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
            homeBody = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Width = 860, Margin = new Thickness(0, 0, 0, 40) };
            homeScroll.Content = homeBody;
            homeView.Children.Add(homeScroll);
            PagesHost.Children.Add(homeView);
        }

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
            uint[] c;
            if (Backs.TryGetValue(bg, out c)) homeView.Background = C.Solid(c[C.Dark ? 1 : 0]);
            else homeView.SetResourceReference(Panel.BackgroundProperty, "BG");
        }

        public void RenderHome()
        {
            PaintHomeBg();
            homeBody.Children.Clear();
            var logo = new Image { Source = new BitmapImage(new Uri("pack://application:,,,/Assets/logo.png", UriKind.Absolute)), Width = 84, Height = 84, Margin = new Thickness(0, 54, 0, 8), HorizontalAlignment = HorizontalAlignment.Center };
            RenderOptions.SetBitmapScalingMode(logo, BitmapScalingMode.HighQuality);
            homeBody.Children.Add(logo);
            var name = Ui.Txt("Air", 30, "INK", true); name.HorizontalAlignment = HorizontalAlignment.Center; name.Margin = new Thickness(0, 0, 0, 26);
            homeBody.Children.Add(name);

            // bookmark tiles, 5 per row
            var tiles = new UniformGrid { Columns = 5, Margin = new Thickness(0, 0, 0, 10) };
            foreach (var b in Store.D.Bookmarks.Take(10)) tiles.Children.Add(Tile(b));
            tiles.Children.Add(AddTile());
            homeBody.Children.Add(tiles);

            if (Store.D.S.NewsOn) RenderNewsShell(); 
        }

        FrameworkElement Tile(Bookmark b)
        {
            var host = Ui.HostOf(b.Url);
            var box = new Btn(null, "HOVER", 16) { Margin = new Thickness(6), Height = 104 };
            var sp = new StackPanel { VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
            var circle = new Border { Width = 52, Height = 52, CornerRadius = new CornerRadius(26), HorizontalAlignment = HorizontalAlignment.Center };
            circle.SetResourceReference(Border.BackgroundProperty, "TILE");
            circle.Child = new TextBlock { Text = host.Length > 0 ? host.Substring(0, 1).ToUpperInvariant() : "?", FontSize = 22, FontWeight = FontWeights.SemiBold, Foreground = new SolidColorBrush(Ui.Tint(host).A == 0 ? Colors.White : Ui.Tint(host)), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            sp.Children.Add(circle);
            var t = Ui.Txt(string.IsNullOrEmpty(b.Title) ? host : b.Title, 12.5); t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(6, 8, 6, 0); t.MaxWidth = 130;
            sp.Children.Add(t);
            box.Child = sp;
            var bm = b;
            box.Click += () => Navigate(bm.Url);
            box.MouseRightButtonUp += (s, e) =>
            {
                var p = new StackPanel();
                p.Children.Add(W.Item("newtab", "Open in new tab", () => { ctxCard.Close(); NewTab(bm.Url); }));
                p.Children.Add(W.Item("trash", "Remove", () => { ctxCard.Close(); Store.D.Bookmarks.Remove(bm); Store.Save(); RebuildBookmarkBar(); RenderHome(); }));
                OpenCtx(box, p, 240); e.Handled = true;
            };
            return box;
        }

        FrameworkElement AddTile()
        {
            var box = new Btn(null, "HOVER", 16) { Margin = new Thickness(6), Height = 104 };
            var sp = new StackPanel { VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
            var circle = new Border { Width = 52, Height = 52, CornerRadius = new CornerRadius(26), HorizontalAlignment = HorizontalAlignment.Center };
            circle.SetResourceReference(Border.BackgroundProperty, "TILE");
            var pl = Ui.Icon("plus", 22); pl.HorizontalAlignment = HorizontalAlignment.Center; pl.VerticalAlignment = VerticalAlignment.Center;
            circle.Child = pl; sp.Children.Add(circle);
            var t = Ui.Txt("Add", 12.5); t.HorizontalAlignment = HorizontalAlignment.Center; t.Margin = new Thickness(0, 8, 0, 0);
            sp.Children.Add(t);
            box.Child = sp;
            box.Click += () => OpenSheet("bookmarks");
            return box;
        }

        // ---------- news ----------
        StackPanel newsHost;
        string newsFilter = "";

        void RenderNewsShell()
        {
            var head = new Grid { Margin = new Thickness(6, 18, 6, 10) };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.Children.Add(Ui.Txt("News", 20, "INK", true));
            var more = W.Pill("Load new content", false, () => LoadNews(true));
            more.Margin = new Thickness(0);
            Grid.SetColumn(more, 1); head.Children.Add(more);
            homeBody.Children.Add(head);

            var chips = new WrapPanel { Margin = new Thickness(0, 0, 0, 10) };
            var ids = Store.D.S.NewsSources.Where(i => News.Feeds.ContainsKey(i)).ToList();
            chips.Children.Add(W.Pill("All", newsFilter == "", () => { newsFilter = ""; RenderHome(); }));
            foreach (var id in ids) { var i2 = id; chips.Children.Add(W.Pill(News.Feeds[id][0], newsFilter == id, () => { newsFilter = i2; RenderHome(); })); }
            homeBody.Children.Add(chips);
            newsHost = new StackPanel();
            homeBody.Children.Add(newsHost);
            LoadNews(false);
        }

        async void LoadNews(bool force)
        {
            int tok = ++homeToken;
            newsHost.Children.Clear();
            var host = newsHost;
            var wait = Ui.Txt("Loading news…", 14, "MUTED"); wait.Margin = new Thickness(8, 12, 0, 0);
            host.Children.Add(wait);
            List<NewsItem> items;
            try { items = await News.Fetch(Store.D.S.NewsSources.ToList(), force); } catch { items = new List<NewsItem>(); }
            if (tok != homeToken || host != newsHost) return;
            host.Children.Clear();
            if (newsFilter != "" && News.Feeds.ContainsKey(newsFilter)) { var nm = News.Feeds[newsFilter][0]; items = items.Where(i => i.Source == nm || i.Source == newsFilter).ToList(); }
            if (items.Count == 0) { var e = Ui.Txt("No news right now. Check your connection.", 14, "MUTED"); e.Margin = new Thickness(8, 12, 0, 0); host.Children.Add(e); return; }
            foreach (var it in items.Take(30)) host.Children.Add(NewsCard(it));
        }

        FrameworkElement NewsCard(NewsItem it)
        {
            var b = new Btn("CARD", "SHADE", 18) { Margin = new Thickness(0, 0, 0, 10), MinHeight = 96 };
            var g = new Grid { Margin = new Thickness(16, 12, 12, 12) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var st = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            var src = Ui.Txt(it.Source + (it.Time == DateTime.MinValue ? "" : " · " + News.Ago(it.Time)), 12, "LINK", true);
            st.Children.Add(src);
            var title = Ui.Txt(it.Title, 15.5, "INK", true); title.TextWrapping = TextWrapping.Wrap; title.TextTrimming = TextTrimming.None; title.MaxHeight = 62; title.Margin = new Thickness(0, 4, 12, 0);
            st.Children.Add(title);
            g.Children.Add(st);
            if (!string.IsNullOrEmpty(it.Image))
            {
                try
                {
                    var bi = new BitmapImage(); bi.BeginInit(); bi.DecodePixelWidth = 240; bi.UriSource = new Uri(it.Image); bi.EndInit();
                    var img = new Border { Width = 120, Height = 80, CornerRadius = new CornerRadius(12), Background = new ImageBrush(bi) { Stretch = Stretch.UniformToFill }, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
                    Grid.SetColumn(img, 1); g.Children.Add(img);
                }
                catch { }
            }
            b.Child = g;
            var link = it.Link;
            b.Click += () => NewTab(link);
            return b;
        }
    }
}
