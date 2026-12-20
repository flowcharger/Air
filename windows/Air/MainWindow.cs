using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shell;
using System.Windows.Threading;

namespace Air
{
    public class ClosedTab { public string Url, Title, Group; }

    // The browser window. Layout, sizes and behaviour follow Air for Android's MainActivity.
    public partial class MainWindow : Window
    {
        public readonly HistoryStore History = new HistoryStore();
        public readonly DownloadList Downloads = new DownloadList();
        public Grid PagesHost;

        readonly List<Tab> tabs = new List<Tab>();
        readonly List<ClosedTab> closed = new List<ClosedTab>();
        Tab active;
        bool priv;
        readonly string firstUrl;

        Grid root;
        Border strip, toolbar, bmbar, progressTrack, progressBar, permBar, findBar;
        TabPanel tabPanel;
        Btn btnBack, btnFwd, btnReload, btnHome, btnGear, btnStar, btnZoom, btnMenu, btnCounter, btnEye, btnPlus;
        Border omni, badge;
        TextBlock badgeText, counterText;
        TextBox address, findBox;
        TextBlock addrHint, findCount;
        StackPanel groupBoxes, bmItems;
        Grid overlayHost;
        Border toastBox; TextBlock toastText;
        DispatcherTimer toastTimer;
        ScaleTransform progressScale = new ScaleTransform(0, 1);

        public MainWindow(string first)
        {
            firstUrl = first;
            Title = "Air";
            var wa = SystemParameters.WorkArea;
            Width = Math.Min(1360, wa.Width); Height = Math.Min(860, wa.Height); Left = wa.Left + (wa.Width - Width) / 2; Top = wa.Top + (wa.Height - Height) / 2;
            MinWidth = 640; MinHeight = 420;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.CanResize;
            FontFamily = Ui.Font;
            SetResourceReference(BackgroundProperty, "BG");
            UseLayoutRounding = true;
            SnapsToDevicePixels = true;
            WindowChrome.SetWindowChrome(this, new WindowChrome { CaptionHeight = 0, ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0), UseAeroCaptionButtons = false, CornerRadius = new CornerRadius(0) });
            Icon = System.Windows.Media.Imaging.BitmapFrame.Create(new Uri("pack://application:,,,/air.ico", UriKind.Absolute), System.Windows.Media.Imaging.BitmapCreateOptions.None, System.Windows.Media.Imaging.BitmapCacheOption.OnLoad);
            Build();
            Loaded += (s, e) => Start();
            StateChanged += (s, e) => { root.Margin = WindowState == WindowState.Maximized && !fullscreen ? new Thickness(7) : new Thickness(0); maxIcon(); };
            PreviewKeyDown += (s, e) => { if (HandleKey(e)) e.Handled = true; };
            Closing += (s, e) => { SaveSession(); Store.WriteNow(); };
            Deactivated += (s, e) => CloseMenus();
            Downloads.Changed += () => { if (sheetKind == "downloads") RenderSheet(); };
            Downloads.Notice += m => Toast(m);
        }

        // ---------- building the window ----------
        void Build()
        {
            root = new Grid();
            overlayHost = new Grid();
            var outer = new Grid();
            outer.Children.Add(root);
            Content = outer;

            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(3) });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // permission bar
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // find bar
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            BuildStrip();
            BuildToolbar();
            BuildBookmarkBar();
            BuildProgress();
            BuildPermBar();
            BuildFindBar();

            PagesHost = new Grid();
            PagesHost.SetResourceReference(Panel.BackgroundProperty, "BG");
            Grid.SetRow(PagesHost, 6);
            root.Children.Add(PagesHost);
            BuildHome();

            // Full-page layers (tab grid, tool pages) sit over everything under the tab strip.
            BuildOverview();
            BuildSheet();
            BuildLanguageLayer(outer);

            toastText = Ui.Txt("", 13.5, "WHITE");
            toastBox = new Border { Background = new SolidColorBrush(Color.FromRgb(0x22, 0x22, 0x22)), CornerRadius = new CornerRadius(22), Padding = new Thickness(20, 11, 20, 11), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 28), Visibility = Visibility.Collapsed, Child = toastText, Effect = Ui.Shadow(), IsHitTestVisible = false };
            outer.Children.Add(toastBox);
            toastTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(2600) };
            toastTimer.Tick += (s, e) => { toastTimer.Stop(); toastBox.Visibility = Visibility.Collapsed; };
        }

        public void Toast(string msg)
        {
            toastText.Text = msg; toastBox.Visibility = Visibility.Visible;
            toastTimer.Stop(); toastTimer.Start();
        }

        Btn btnMax;
        void maxIcon() { }

        void BuildStrip()
        {
            strip = new Border { Height = 46, LayoutTransform = Ui.Zoom() };
            strip.SetResourceReference(Border.BackgroundProperty, "STRIP");
            Grid.SetRow(strip, 0);
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            tabPanel = new TabPanel { Margin = new Thickness(8, 0, 0, 0), Background = Brushes.Transparent };
            g.Children.Add(tabPanel);

            btnPlus = Btn.Icon("plus", 36, 36, 20, 12);
            btnPlus.VerticalAlignment = VerticalAlignment.Bottom; btnPlus.Margin = new Thickness(4, 0, 0, 5);
            TabPanel.SetKind(btnPlus, 2);
            btnPlus.Click += () => NewTab("");

            btnEye = Btn.Icon("eye", 40, 36, 22, 12);
            btnEye.VerticalAlignment = VerticalAlignment.Bottom; btnEye.Margin = new Thickness(0, 0, 6, 5);
            btnEye.ToolTip = "Go InPrivate (Ctrl+Shift+N)";
            btnEye.Click += () => SetMode(!priv);
            Grid.SetColumn(btnEye, 1); g.Children.Add(btnEye);

            var caption = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Top };
            var bMin = CaptionBtn("M0,5 L10,5", false); bMin.Click += () => WindowState = WindowState.Minimized;
            btnMax = CaptionBtn("M0.5,0.5 L9.5,0.5 L9.5,9.5 L0.5,9.5 Z", false); btnMax.Click += () => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
            var bClose = CaptionBtn("M0,0 L10,10 M10,0 L0,10", true); bClose.Click += () => Close();
            caption.Children.Add(bMin); caption.Children.Add(btnMax); caption.Children.Add(bClose);
            btnMax.Child = CaptionGlyph("M0.5,0.5 L9.5,0.5 L9.5,9.5 L0.5,9.5 Z");
            Grid.SetColumn(caption, 2); g.Children.Add(caption);
            strip.Child = g;
            root.Children.Add(strip);

            strip.MouseLeftButtonDown += (s, e) =>
            {
                if (e.ClickCount == 2) { WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized; return; }
                try { DragMove(); } catch { }
            };
        }

        FrameworkElement CaptionGlyph(string data)
        {
            var p = new System.Windows.Shapes.Path { Data = Geometry.Parse(data), StrokeThickness = 1, Stretch = Stretch.None, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Fill = Brushes.Transparent };
            p.SetResourceReference(System.Windows.Shapes.Shape.StrokeProperty, "INK");
            return p;
        }

        Btn CaptionBtn(string data, bool close)
        {
            var b = new Btn(null, close ? "DANGER" : "HOVER", 0) { Width = 46, Height = 32 };
            b.Child = CaptionGlyph(data);
            return b;
        }

        void BuildToolbar()
        {
            toolbar = new Border { Height = 52, LayoutTransform = Ui.Zoom() };
            toolbar.SetResourceReference(Border.BackgroundProperty, "BAR");
            Grid.SetRow(toolbar, 1);
            var g = new Grid { Margin = new Thickness(6, 0, 6, 0) };
            for (int i = 0; i < 4; i++) g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            btnHome = Btn.Icon("home", 38, 40, 25, 20); btnBack = Btn.Icon("back", 38, 40, 25, 20); btnFwd = Btn.Icon("forward", 38, 40, 25, 20); btnReload = Btn.Icon("reload", 38, 40, 25, 20);
            btnHome.ToolTip = "Home"; btnBack.ToolTip = "Back (Alt+Left)"; btnFwd.ToolTip = "Forward (Alt+Right)"; btnReload.ToolTip = "Reload (Ctrl+R)";
            Btn[] nav = { btnHome, btnBack, btnFwd, btnReload };
            for (int i = 0; i < 4; i++) { Grid.SetColumn(nav[i], i); nav[i].VerticalAlignment = VerticalAlignment.Center; g.Children.Add(nav[i]); }
            btnHome.Click += () => GoHome();
            btnBack.Click += () => { if (active != null && active.Ready) active.Wv.CoreWebView2.GoBack(); };
            btnFwd.Click += () => { if (active != null && active.Ready) active.Wv.CoreWebView2.GoForward(); };
            btnReload.Click += () => { if (active == null || !active.Ready || active.Home) return; if (active.Loading) active.Wv.CoreWebView2.Stop(); else active.Wv.CoreWebView2.Reload(); };

            omni = new Border { Height = 40, CornerRadius = new CornerRadius(20), Margin = new Thickness(2, 0, 6, 0), BorderThickness = new Thickness(2), BorderBrush = Brushes.Transparent };
            omni.SetResourceReference(Border.BackgroundProperty, "FIELD");
            var og = new Grid();
            og.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            og.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            og.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            og.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            btnGear = Btn.Icon("gear", 36, 36, 22, 18);
            btnGear.ToolTip = "Site settings and permissions";
            btnGear.Click += () => ShowSitePanel();
            btnGear.VerticalAlignment = VerticalAlignment.Center;
            og.Children.Add(btnGear);

            badgeText = Ui.Txt("", 9, "WHITE", true); badgeText.HorizontalAlignment = HorizontalAlignment.Center;
            badge = new Border { Background = new SolidColorBrush(Color.FromRgb(0x2D, 0x7F, 0xE8)), CornerRadius = new CornerRadius(7), MinWidth = 14, Height = 14, Padding = new Thickness(3, 0, 3, 0), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(21, 0, 0, 3), Child = badgeText, Visibility = Visibility.Collapsed, IsHitTestVisible = false };
            og.Children.Add(badge);

            address = new TextBox { BorderThickness = new Thickness(0), Background = Brushes.Transparent, FontSize = 14.5, VerticalContentAlignment = VerticalAlignment.Center, Padding = new Thickness(4, 0, 4, 0), FontFamily = Ui.Font };
            address.SetResourceReference(TextBox.ForegroundProperty, "INK");
            address.SetResourceReference(TextBox.CaretBrushProperty, "INK");
            address.SetResourceReference(TextBox.SelectionBrushProperty, "LINK");
            Grid.SetColumn(address, 1); og.Children.Add(address);
            addrHint = Ui.Txt("Search or URL", 14.5, "MUTED"); addrHint.IsHitTestVisible = false; addrHint.Margin = new Thickness(8, 0, 0, 0);
            Grid.SetColumn(addrHint, 1); og.Children.Add(addrHint);

            btnZoom = Btn.Icon("zoom", 36, 36, 20, 18); btnZoom.Visibility = Visibility.Collapsed;
            btnZoom.Click += () => { if (active != null) { active.SetZoom(1); SyncChrome(); Toast("Zoom reset"); } };
            Grid.SetColumn(btnZoom, 2); og.Children.Add(btnZoom);
            btnStar = Btn.Icon("bookmark", 36, 36, 20, 18);
            btnStar.ToolTip = "Bookmark page (Ctrl+D)";
            btnStar.Click += () => ToggleBookmark();
            Grid.SetColumn(btnStar, 3); og.Children.Add(btnStar);
            omni.Child = og;
            Grid.SetColumn(omni, 4); omni.VerticalAlignment = VerticalAlignment.Center;
            g.Children.Add(omni);

            counterText = Ui.Txt("1", 12, "INK", true); counterText.HorizontalAlignment = HorizontalAlignment.Center; counterText.VerticalAlignment = VerticalAlignment.Center;
            var box = new Border { Width = 24, Height = 24, CornerRadius = new CornerRadius(6), BorderThickness = new Thickness(2), Child = counterText, IsHitTestVisible = false };
            box.SetResourceReference(Border.BorderBrushProperty, "INK");
            btnCounter = new Btn(null, "HOVER", 20) { Width = 40, Height = 40, Child = box, ToolTip = "Tabs" };
            btnCounter.Click += () => ShowOverview();
            Grid.SetColumn(btnCounter, 5); g.Children.Add(btnCounter);
            btnMenu = Btn.Icon("tune", 38, 40, 24, 20); btnMenu.ToolTip = "Menu";
            btnMenu.Click += () => ShowMenu();
            Grid.SetColumn(btnMenu, 6); g.Children.Add(btnMenu);
            toolbar.Child = g;
            root.Children.Add(toolbar);

            BuildSuggest();
            address.GotKeyboardFocus += (s, e) =>
            {
                omni.SetResourceReference(Border.BorderBrushProperty, "LINK");
                omni.SetResourceReference(Border.BackgroundProperty, "BAR");
                address.Text = active == null || active.Home ? "" : active.Url;
                Dispatcher.BeginInvoke(new Action(() => address.SelectAll()), DispatcherPriority.Input);
            };
            address.LostKeyboardFocus += (s, e) =>
            {
                omni.BorderBrush = Brushes.Transparent;
                omni.SetResourceReference(Border.BackgroundProperty, "FIELD");
                Dispatcher.BeginInvoke(new Action(() => { HideSuggest(); SyncChrome(); }), DispatcherPriority.Background);
            };
            address.TextChanged += (s, e) =>
            {
                addrHint.Visibility = address.Text.Length == 0 && !address.IsKeyboardFocused ? Visibility.Visible : Visibility.Collapsed;
                if (address.IsKeyboardFocused && !settingAddress) ShowSuggest(address.Text);
            };
            address.PreviewKeyDown += AddressKey;
        }

        bool settingAddress;

        void BuildBookmarkBar()
        {
            bmbar = new Border { Height = 38, LayoutTransform = Ui.Zoom() };
            bmbar.SetResourceReference(Border.BackgroundProperty, "BAR");
            Grid.SetRow(bmbar, 2);
            var sp = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(8, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center };
            groupBoxes = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 10, 0) };
            bmItems = new StackPanel { Orientation = Orientation.Horizontal };
            sp.Children.Add(groupBoxes); sp.Children.Add(bmItems);
            bmbar.Child = sp;
            bmbar.ClipToBounds = true;
            root.Children.Add(bmbar);
        }

        void BuildProgress()
        {
            progressTrack = new Border { Background = Brushes.Transparent };
            Grid.SetRow(progressTrack, 3);
            progressBar = new Border { HorizontalAlignment = HorizontalAlignment.Stretch, RenderTransform = progressScale, RenderTransformOrigin = new Point(0, 0.5), Opacity = 0 };
            progressBar.SetResourceReference(Border.BackgroundProperty, "ACCENT");
            progressTrack.Child = progressBar;
            root.Children.Add(progressTrack);
        }

        void Progress(bool on)
        {
            progressScale.BeginAnimation(ScaleTransform.ScaleXProperty, null);
            progressBar.BeginAnimation(UIElement.OpacityProperty, null);
            if (on)
            {
                progressBar.Opacity = 1;
                progressScale.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(0, 0.9, TimeSpan.FromMilliseconds(1600)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
            }
            else
            {
                progressScale.ScaleX = 1;
                progressBar.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(350)));
            }
        }

        // ---------- permission bar ----------
        readonly Queue<Action<bool>> permCallbacks = new Queue<Action<bool>>();
        readonly Queue<string> permTexts = new Queue<string>();
        TextBlock permText;

        void BuildPermBar()
        {
            permBar = new Border { Padding = new Thickness(16, 8, 16, 8), Visibility = Visibility.Collapsed };
            permBar.SetResourceReference(Border.BackgroundProperty, "SOFT");
            Grid.SetRow(permBar, 4);
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            permText = Ui.Txt("", 14); permText.TextWrapping = TextWrapping.Wrap; permText.TextTrimming = TextTrimming.None;
            g.Children.Add(permText);
            var block = PillBtn("Block", false); block.Margin = new Thickness(10, 0, 0, 0);
            var allow = PillBtn("Allow", true); allow.Margin = new Thickness(8, 0, 0, 0);
            Grid.SetColumn(block, 1); Grid.SetColumn(allow, 2);
            g.Children.Add(block); g.Children.Add(allow);
            block.Click += () => AnswerPerm(false);
            allow.Click += () => AnswerPerm(true);
            permBar.Child = g;
            root.Children.Add(permBar);
        }

        Btn PillBtn(string text, bool primary)
        {
            var b = new Btn(primary ? "ACCENT" : "SHADE", primary ? "ACCENT" : "LINE", 17) { Height = 34 };
            var t = Ui.Txt(text, 14, primary ? "WHITE" : "INK", true); t.Margin = new Thickness(18, 0, 18, 0);
            b.Child = t;
            return b;
        }

        public void AskPermission(string host, string key, Action<bool> cb)
        {
            string what = key == "loc" ? "your location" : key == "cam" ? "your camera" : key == "mic" ? "your microphone" : "to send notifications";
            permCallbacks.Enqueue(cb); permTexts.Enqueue(host + " wants to use " + what);
            ShowPerm();
        }

        void ShowPerm()
        {
            if (permTexts.Count == 0) { permBar.Visibility = Visibility.Collapsed; return; }
            permText.Text = permTexts.Peek();
            permBar.Visibility = Visibility.Visible;
        }

        void AnswerPerm(bool allow)
        {
            if (permCallbacks.Count == 0) return;
            var cb = permCallbacks.Dequeue(); permTexts.Dequeue();
            try { cb(allow); } catch { }
            ShowPerm();
        }

        // ---------- find bar ----------
        void BuildFindBar()
        {
            findBar = new Border { Padding = new Thickness(12, 6, 12, 6), Visibility = Visibility.Collapsed };
            findBar.SetResourceReference(Border.BackgroundProperty, "BAR");
            Grid.SetRow(findBar, 5);
            var g = new StackPanel { Orientation = Orientation.Horizontal };
            var fb = new Border { CornerRadius = new CornerRadius(16), Width = 280, Height = 32 };
            fb.SetResourceReference(Border.BackgroundProperty, "FIELD");
            findBox = new TextBox { BorderThickness = new Thickness(0), Background = Brushes.Transparent, VerticalContentAlignment = VerticalAlignment.Center, Padding = new Thickness(12, 0, 12, 0), FontSize = 14 };
            findBox.SetResourceReference(TextBox.ForegroundProperty, "INK");
            findBox.SetResourceReference(TextBox.CaretBrushProperty, "INK");
            fb.Child = findBox;
            g.Children.Add(fb);
            findCount = Ui.Txt("Enter = next, Shift+Enter = previous", 12, "MUTED"); findCount.Margin = new Thickness(12, 0, 8, 0);
            g.Children.Add(findCount);
            var prev = Btn.Icon("back", 32, 32, 18, 16); prev.RenderTransformOrigin = new Point(0.5, 0.5); prev.RenderTransform = new RotateTransform(90);
            var next = Btn.Icon("back", 32, 32, 18, 16); next.RenderTransformOrigin = new Point(0.5, 0.5); next.RenderTransform = new RotateTransform(-90);
            var close = Btn.Icon("close", 32, 32, 18, 16);
            prev.Click += () => DoFind(false); next.Click += () => DoFind(true); close.Click += () => CloseFind();
            g.Children.Add(prev); g.Children.Add(next); g.Children.Add(close);
            findBar.Child = g;
            root.Children.Add(findBar);
            findBox.PreviewKeyDown += (s, e) =>
            {
                if (e.Key == Key.Enter) { DoFind((Keyboard.Modifiers & ModifierKeys.Shift) == 0); e.Handled = true; }
                else if (e.Key == Key.Escape) { CloseFind(); e.Handled = true; }
            };
        }

        void OpenFind()
        {
            if (active == null || active.Home) return;
            findBar.Visibility = Visibility.Visible;
            findBox.Focus(); findBox.SelectAll();
        }

        void CloseFind()
        {
            if (findBar.Visibility != Visibility.Visible) return;
            findBar.Visibility = Visibility.Collapsed;
            if (active != null && active.Ready) { try { active.Wv.CoreWebView2.ExecuteScriptAsync("window.getSelection().removeAllRanges()"); active.Wv.Focus(); } catch { } }
        }

        void DoFind(bool forward)
        {
            if (active == null || !active.Ready || findBox.Text.Length == 0) return;
            var q = findBox.Text.Replace("\\", "\\\\").Replace("'", "\\'");
            active.Wv.CoreWebView2.ExecuteScriptAsync("window.find('" + q + "',false," + (forward ? "false" : "true") + ",true)");
        }

        // ---------- tabs ----------
        public void OnPageFocus() { CloseMenus(); HideSuggest(); }
        IEnumerable<Tab> Visible { get { return tabs.Where(t => t.Priv == priv); } }

        public Tab NewTab(string url, bool? isPriv = null, Tab after = null, bool activate = true, string group = "")
        {
            var t = new Tab(this, isPriv ?? priv) { GroupId = group ?? "" };
            if (!string.IsNullOrEmpty(url)) { t.Url = url; t.Home = false; }
            int at = after != null ? tabs.IndexOf(after) : -1;
            if (at >= 0) tabs.Insert(at + 1, t); else tabs.Add(t);
            if (activate) Activate(t);
            else { if (!t.Home) t.EnsureView(); RebuildStrip(); }
            return t;
        }

        public async void Activate(Tab t)
        {
            if (t == null) return;
            var prev = active;
            if (prev != null && prev != t) { try { await prev.CaptureThumb(); } catch { } }
            if (t.Priv != priv) SetMode(t.Priv, true);
            active = t;
            HideOverviewQuiet(); CloseSheetQuiet(); CloseMenus(); CloseFind();
            t.EnsureView();
            UpdateViews(); RebuildStrip(); SyncChrome(); QueueSave();
            if (t.Home) { RenderHome(); Dispatcher.BeginInvoke(new Action(() => { if (active == t && !overlayOpen) address.Focus(); }), DispatcherPriority.Input); }
            else if (t.Wv != null) { try { t.Wv.Focus(); } catch { } }
        }

        public void CloseTab(Tab t, bool silent = false)
        {
            int i = tabs.IndexOf(t);
            if (i < 0) return;
            if (!t.Priv && !t.Home) { closed.Insert(0, new ClosedTab { Url = t.Url, Title = t.Title, Group = t.GroupId }); if (closed.Count > 25) closed.RemoveAt(closed.Count - 1); }
            var vis = Visible.ToList(); int vi = vis.IndexOf(t);
            tabs.Remove(t);
            t.Dispose();
            if (t != active) { RebuildStrip(); RebuildGroupBoxes(); QueueSave(); return; }
            var rest = Visible.ToList();
            if (silent)
            {
                active = rest.Count > 0 ? rest[Math.Min(vi, rest.Count - 1)] : null;
                if (rest.Count == 0 && t.Priv) { SetMode(false, true); ClearPrivate(); }
                RebuildStrip(); RebuildGroupBoxes(); QueueSave();
                return;
            }
            if (rest.Count > 0) { Activate(rest[Math.Min(vi, rest.Count - 1)]); return; }
            if (t.Priv)
            {
                SetMode(false, true); ClearPrivate();
                var n = Visible.ToList();
                if (n.Count > 0) { Activate(n[n.Count - 1]); return; }
            }
            active = null;
            NewTab("");
        }

        async void ClearPrivate()
        {
            // The in-private profile is wiped when the last private tab closes.
            try
            {
                var t = tabs.FirstOrDefault(x => x.Ready);
                if (t != null) await t.Wv.CoreWebView2.Profile.ClearBrowsingDataAsync();
            }
            catch { }
        }

        void SetMode(bool p, bool quiet = false)
        {
            if (priv == p) return;
            priv = p;
            btnEye.SetIcon(p ? "eye_off" : "eye", 22, p ? "LINK" : "INK");
            btnEye.ToolTip = p ? "Leave InPrivate (Ctrl+Shift+N)" : "Go InPrivate (Ctrl+Shift+N)";
            if (quiet) { RebuildStrip(); RebuildGroupBoxes(); return; }
            var v = Visible.ToList();
            if (v.Count > 0) Activate(v[v.Count - 1]); else NewTab("", p);
            RebuildGroupBoxes();
        }

        public void Navigate(string url)
        {
            var t = active ?? NewTab("");
            t.Navigate(url);
            UpdateViews(); SyncChrome(); RebuildStrip();
            if (t.Wv != null) t.Wv.Focus();
        }

        void GoHome()
        {
            if (active == null) return;
            active.Home = true;
            UpdateViews(); SyncChrome(); RebuildStrip(); RenderHome();
            address.Focus();
        }

        bool overlayOpen { get { return overviewLayer.Visibility == Visibility.Visible || sheetLayer.Visibility == Visibility.Visible; } }

        public void UpdateViews()
        {
            bool ov = overlayOpen;
            foreach (var t in tabs)
            {
                if (t.Wv == null) continue;
                t.Wv.Visibility = (t == active && !t.Home && !ov && !langOpen) ? Visibility.Visible : Visibility.Collapsed;
            }
            homeView.Visibility = active != null && active.Home && !ov ? Visibility.Visible : Visibility.Collapsed;
        }

        public void TabChanged(Tab t)
        {
            RebuildStrip();
            if (t == active)
            {
                SyncChrome();
                if (t.Loading) Progress(true); else if (progressBar.Opacity > 0) Progress(false);
            }
            QueueSave();
            if (overviewLayer.Visibility == Visibility.Visible) RenderOverview();
        }

        public void BlockedChanged(Tab t)
        {
            if (t == active) SyncChrome();
        }

        public void OnNewWindow(Tab from, string url, bool userInitiated)
        {
            var cfg = Store.Site(from.PageHost);
            bool block = cfg.Pop == 2 || (cfg.Pop == 0 && Store.D.S.BlockPopups && !userInitiated);
            if (block) { Toast("Blocked a pop-up from " + (from.PageHost.Length > 0 ? from.PageHost : "this page")); return; }
            NewTab(url, from.Priv, from, true, from.GroupId);
        }

        // ---------- navigation chrome ----------
        public void SyncChrome()
        {
            var t = active;
            counterText.Text = Visible.Count().ToString();
            if (t == null) return;
            btnBack.Enabled = !t.Home && t.CanBack; btnFwd.Enabled = !t.Home && t.CanFwd;
            settingAddress = true;
            if (!address.IsKeyboardFocused) address.Text = t.Home ? "" : Ui.Pretty(t.Url);
            settingAddress = false;
            addrHint.Visibility = address.Text.Length == 0 && !address.IsKeyboardFocused ? Visibility.Visible : Visibility.Collapsed;
            bool saved = Store.D.Bookmarks.Any(b => b.Url == t.Url);
            btnStar.SetIcon(saved ? "bookmark_fill" : "bookmark", 20, saved ? "LINK" : "INK");
            btnStar.Opacity = t.Priv || t.Home || !Ui.IsWeb(t.Url) ? 0.35 : 1;
            btnZoom.Visibility = Math.Abs(t.Zoom - 1) > 0.001 ? Visibility.Visible : Visibility.Collapsed;
            btnZoom.ToolTip = "Zoom " + Math.Round(t.Zoom * 100) + "%";
            badge.Visibility = t.Blocked > 0 && !t.Home ? Visibility.Visible : Visibility.Collapsed;
            badgeText.Text = t.Blocked > 99 ? "99+" : t.Blocked.ToString();
            btnReload.SetIcon(t.Loading ? "stop" : "reload");
            btnReload.ToolTip = t.Loading ? "Stop" : "Reload (Ctrl+R)";
            Title = t.Home ? "Air" : t.Label + " - Air";
            btnGear.SetIcon("gear", 22, !t.Home && Ui.IsWeb(t.Url) && !t.Url.StartsWith("https://") ? "DANGER" : "INK");
        }

        void ToggleBookmark()
        {
            var t = active;
            if (t == null || t.Priv || t.Home || !Ui.IsWeb(t.Url)) { Toast("Open a page to bookmark"); return; }
            var b = Store.D.Bookmarks.FirstOrDefault(x => x.Url == t.Url);
            if (b != null) { Store.D.Bookmarks.Remove(b); Toast("Bookmark removed"); }
            else { Store.D.Bookmarks.Insert(0, new Bookmark { Url = t.Url, Title = string.IsNullOrEmpty(t.Title) ? Ui.HostOf(t.Url) : t.Title, Ts = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() }); Toast("Bookmarked"); }
            Store.Save(); SyncChrome(); RebuildBookmarkBar(); if (homeView.Visibility == Visibility.Visible) RenderHome();
        }

        public string Norm(string input)
        {
            var q = (input ?? "").Trim();
            if (q.Length == 0) return "";
            string lower = q.ToLowerInvariant();
            if (lower.StartsWith("http://") || lower.StartsWith("https://") || lower.StartsWith("file:") || lower.StartsWith("about:") || lower.StartsWith("view-source:")) return q;
            if (System.Text.RegularExpressions.Regex.IsMatch(q, @"^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?(/|$)", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) return "http://" + q;
            if (!q.Contains(" ") && System.Text.RegularExpressions.Regex.IsMatch(q, @"^[^\s/]+\.[a-zA-Z]{2,}(:\d+)?([/?#]|$)")) return (Store.D.S.Https ? "https://" : "http://") + q;
            return EngineUrl() + Uri.EscapeDataString(q) + (Store.D.S.Engine == "google" && Store.D.S.SafeSearch ? "&safe=active" : "");
        }

        public static readonly Dictionary<string, string[]> Engines = new Dictionary<string, string[]>
        {
            ["google"] = new[] { "Google", "https://www.google.com/search?q=" },
            ["brave"] = new[] { "Brave Search", "https://search.brave.com/search?q=" },
            ["duckduckgo"] = new[] { "DuckDuckGo", "https://duckduckgo.com/?q=" },
            ["bing"] = new[] { "Bing", "https://www.bing.com/search?q=" },
            ["startpage"] = new[] { "Startpage", "https://www.startpage.com/do/search?q=" },
            ["ecosia"] = new[] { "Ecosia", "https://www.ecosia.org/search?q=" },
            ["qwant"] = new[] { "Qwant", "https://www.qwant.com/?q=" },
            ["yahoo"] = new[] { "Yahoo", "https://search.yahoo.com/search?p=" },
            ["yandex"] = new[] { "Yandex", "https://yandex.com/search/?text=" },
            ["mojeek"] = new[] { "Mojeek", "https://www.mojeek.com/search?q=" },
            ["perplexity"] = new[] { "Perplexity", "https://www.perplexity.ai/search?q=" },
            ["wikipedia"] = new[] { "Wikipedia", "https://en.wikipedia.org/wiki/Special:Search?go=Go&search=" },
        };
        string EngineUrl() { string[] e; return Engines.TryGetValue(Store.D.S.Engine, out e) ? e[1] : Engines["brave"][1]; }

        // ---------- fullscreen ----------
        bool fullscreen; WindowState prevState; Rect prevBounds;
        public void SetFullscreen(bool on)
        {
            if (on == fullscreen) return;
            fullscreen = on;
            var vis = on ? Visibility.Collapsed : Visibility.Visible;
            strip.Visibility = vis; toolbar.Visibility = vis; bmbar.Visibility = on || !Store.D.S.BookmarkBar ? Visibility.Collapsed : Visibility.Visible; progressTrack.Visibility = vis;
            if (on)
            {
                prevState = WindowState; prevBounds = new Rect(Left, Top, Width, Height);
                root.Margin = new Thickness(0);
                WindowState = WindowState.Normal;
                Left = 0; Top = 0; Width = SystemParameters.PrimaryScreenWidth; Height = SystemParameters.PrimaryScreenHeight;
                Topmost = true;
            }
            else
            {
                Topmost = false;
                Left = prevBounds.Left; Top = prevBounds.Top; Width = prevBounds.Width; Height = prevBounds.Height;
                WindowState = prevState;
            }
        }

        // ---------- session ----------
        DispatcherTimer saveTimer;
        void QueueSave()
        {
            if (saveTimer == null) { saveTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(700) }; saveTimer.Tick += (s, e) => { saveTimer.Stop(); SaveSession(); }; }
            saveTimer.Stop(); saveTimer.Start();
        }

        void SaveSession()
        {
            if (!Store.D.S.Restore) return;
            var keep = tabs.Where(t => !t.Priv).ToList();
            var s = new SessionData();
            foreach (var t in keep) s.Tabs.Add(new SavedTab { Url = t.Home ? "" : t.Url, Title = t.Title, Group = t.GroupId });
            s.Active = Math.Max(0, keep.IndexOf(active));
            Store.D.Session = s;
            Store.Save();
        }

        void Start()
        {
            RebuildBookmarkBar(); RebuildGroupBoxes();
            ApplyBookmarkBar();
            if (string.IsNullOrEmpty(Store.D.S.Language)) { ShowLanguagePicker(() => { Store.D.S.Language = langChoice; Store.Save(); Begin(); }); return; }
            Begin();
            Demo();
        }

        // Screenshot driver for CI: AIR_DEMO=1 steps through screens every 6 seconds.
        void Demo()
        {
            if (Environment.GetEnvironmentVariable("AIR_DEMO") != "1") return;
            int step = 0;
            var tm = new DispatcherTimer { Interval = TimeSpan.FromSeconds(10) };
            tm.Tick += (s, e) =>
            {
                step++; tm.Interval = TimeSpan.FromSeconds(6);
                try
                {
                    switch (step)
                    {
                        case 1: ShowMenu(); break;
                        case 2: CloseMenus(); Navigate("https://example.com"); break;
                        case 3: ShowSitePanel(); break;
                        case 4: CloseMenus(); ShowOverview(); break;
                        case 5: HideOverview(); OpenSheet("settings"); break;
                        case 6: CloseSheet(); Store.D.S.Theme = "light"; Program.ApplyTheme(); RebuildStrip(); RenderHome(); GoHome(); break;
                        case 7: tm.Stop(); break;
                    }
                }
                catch { }
            };
            tm.Start();
        }

        void Begin()
        {
            var ses = Store.D.Session;
            Tab toActivate = null;
            if (Store.D.S.Restore && ses != null && ses.Tabs.Count > 0)
            {
                foreach (var x in ses.Tabs)
                {
                    var t = new Tab(this, false) { Url = x.Url ?? "", Title = x.Title ?? "", Home = string.IsNullOrEmpty(x.Url), GroupId = Store.D.Groups.Any(g => g.Id == x.Group) ? x.Group : "" };
                    tabs.Add(t);
                }
                toActivate = tabs[Math.Min(Math.Max(0, ses.Active), tabs.Count - 1)];
                Activate(toActivate);
            }
            if (!string.IsNullOrEmpty(firstUrl)) NewTab(firstUrl);
            else if (toActivate == null) NewTab("");
        }

        void ApplyBookmarkBar() { bmbar.Visibility = Store.D.S.BookmarkBar && !fullscreen ? Visibility.Visible : Visibility.Collapsed; }

        // ---------- keyboard ----------
        bool HandleKey(KeyEventArgs e)
        {
            var key = e.Key == Key.System ? e.SystemKey : e.Key;
            var m = Keyboard.Modifiers;
            bool ctrl = (m & ModifierKeys.Control) != 0, shift = (m & ModifierKeys.Shift) != 0, alt = (m & ModifierKeys.Alt) != 0;
            string n = null;
            if (key == Key.F5) n = "reload"; else if (key == Key.F11) n = "fullscreen"; else if (key == Key.F12) n = "devtools";
            else if (key == Key.Escape) n = "escape";
            else if (ctrl && !alt)
            {
                switch (key)
                {
                    case Key.T: n = shift ? "reopen" : "new-tab"; break;
                    case Key.W: n = "close-tab"; break;
                    case Key.N: if (shift) n = "private"; break;
                    case Key.L: n = "focus-address"; break;
                    case Key.R: n = "reload"; break;
                    case Key.F: if (!shift) n = "find"; break;
                    case Key.D: n = "bookmark"; break;
                    case Key.H: n = "history"; break;
                    case Key.J: n = "downloads"; break;
                    case Key.OemPlus: case Key.Add: n = "zoom-in"; break;
                    case Key.OemMinus: case Key.Subtract: n = "zoom-out"; break;
                    case Key.D0: case Key.NumPad0: n = "zoom-reset"; break;
                    case Key.P: n = "print"; break;
                    case Key.OemComma: n = "settings"; break;
                    case Key.Tab: n = shift ? "prev-tab" : "next-tab"; break;
                    default:
                        if (!shift && key >= Key.D1 && key <= Key.D9) n = "tab:" + (key - Key.D0);
                        break;
                }
            }
            else if (alt && !ctrl)
            {
                if (key == Key.Left) n = "back"; else if (key == Key.Right) n = "forward"; else if (key == Key.D) n = "focus-address";
            }
            if (n == null) return false;
            if (n == "escape") return RunShortcut(n);
            // Let text boxes keep Ctrl+F / Ctrl+D etc. only when they are not Air's own shortcuts.
            return RunShortcut(n);
        }

        public bool RunShortcut(string n)
        {
            var t = active;
            switch (n)
            {
                case "new-tab": NewTab(""); return true;
                case "close-tab": if (t != null) CloseTab(t); return true;
                case "reopen": ReopenClosed(); return true;
                case "private": SetMode(!priv); return true;
                case "focus-address": if (overlayOpen) return true; address.Focus(); address.SelectAll(); return true;
                case "reload": if (t != null && t.Ready && !t.Home) t.Wv.CoreWebView2.Reload(); return true;
                case "find": OpenFind(); return true;
                case "bookmark": ToggleBookmark(); return true;
                case "history": OpenSheet("history"); return true;
                case "downloads": OpenSheet("downloads"); return true;
                case "zoom-in": if (t != null) { StepZoom(t, 1); SyncChrome(); } return true;
                case "zoom-out": if (t != null) { StepZoom(t, -1); SyncChrome(); } return true;
                case "zoom-reset": if (t != null) { t.SetZoom(1); SyncChrome(); } return true;
                case "devtools": if (t != null && t.Ready) t.Wv.CoreWebView2.OpenDevToolsWindow(); return true;
                case "fullscreen": SetFullscreen(!fullscreen); return true;
                case "next-tab": case "prev-tab":
                    {
                        var v = Visible.ToList();
                        if (v.Count > 1) { int i = v.IndexOf(t); Activate(v[(i + (n == "next-tab" ? 1 : v.Count - 1)) % v.Count]); }
                        return true;
                    }
                case "back": if (t != null && t.Ready) t.Wv.CoreWebView2.GoBack(); return true;
                case "forward": if (t != null && t.Ready) t.Wv.CoreWebView2.GoForward(); return true;
                case "print": if (t != null && t.Ready) t.Wv.CoreWebView2.ShowPrintUI(); return true;
                case "settings": OpenSheet("settings"); return true;
                case "escape":
                    if (menuCard != null && menuCard.IsOpen || sugOpen || findBar.Visibility == Visibility.Visible || sheetLayer.Visibility == Visibility.Visible || overviewLayer.Visibility == Visibility.Visible || fullscreen)
                    {
                        if (menuCard != null && menuCard.IsOpen) menuCard.Close();
                        if (sugOpen) { HideSuggest(); Keyboard.ClearFocus(); }
                        else if (findBar.Visibility == Visibility.Visible) CloseFind();
                        else if (sheetLayer.Visibility == Visibility.Visible) CloseSheet();
                        else if (overviewLayer.Visibility == Visibility.Visible) HideOverview();
                        else if (fullscreen) SetFullscreen(false);
                        return true;
                    }
                    return false;
                default:
                    if (n.StartsWith("tab:"))
                    {
                        var v = Visible.ToList(); int i = int.Parse(n.Substring(4));
                        var x = i == 9 ? v.LastOrDefault() : (i - 1 < v.Count ? v[i - 1] : null);
                        if (x != null) Activate(x);
                        return true;
                    }
                    return false;
            }
        }

        static readonly double[] Zooms = { 0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5 };
        void StepZoom(Tab t, int d)
        {
            int i = Array.FindIndex(Zooms, z => z >= t.Zoom - 0.001);
            if (i < 0) i = Zooms.Length - 1;
            i = Math.Max(0, Math.Min(Zooms.Length - 1, i + d));
            t.SetZoom(Zooms[i]);
        }

        void ReopenClosed()
        {
            if (closed.Count == 0) return;
            var c = closed[0]; closed.RemoveAt(0);
            NewTab(c.Url, null, null, true, c.Group);
        }
    }
}
