using System;
using System.Collections.Generic;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;

namespace Air
{
    // One browser tab. Pages are drawn by Chromium (WebView2); everything about the tab that Air shows lives here.
    public class Tab
    {
        static int next = 1;
        public readonly int Id = next++;
        public string Url = "", Title = "", GroupId = "";
        public bool Priv, Home = true, Loading, CanBack, CanFwd, Audible, Err;
        public double Zoom = 1;
        public int Blocked;
        public ImageSource Fav, Thumb;
        public WebView2 Wv;
        public string PageHost = "";
        public string PendingUrl;
        readonly MainWindow win;
        string scriptId;

        public Tab(MainWindow w, bool priv) { win = w; Priv = priv; }

        public bool Ready { get { return Wv != null && Wv.CoreWebView2 != null; } }

        public string Label
        {
            get
            {
                if (Home) return "New tab";
                if (!string.IsNullOrEmpty(Title)) return Title;
                var h = Ui.HostOf(Url);
                if (h.Length > 0) return h;
                return Home ? "New tab" : "Loading";
            }
        }

        public void Navigate(string url)
        {
            Url = url; Title = ""; Home = false; Err = false;
            if (Wv == null) { CreateView(url); return; }
            if (Ready) { try { Wv.CoreWebView2.Navigate(url); } catch { } }
            else PendingUrl = url;
        }

        public void EnsureView()
        {
            if (Wv == null && !Home) CreateView(Url);
        }

        void CreateView(string url)
        {
            PendingUrl = url;
            var props = new CoreWebView2CreationProperties
            {
                UserDataFolder = Path.Combine(Store.Dir, "WebView"),
                IsInPrivateModeEnabled = Priv,
            };
            if (Priv) props.ProfileName = "AirPrivate";
            var lang = Store.D.S.Language;
            if (!string.IsNullOrEmpty(lang)) props.Language = lang;
            Wv = new WebView2 { CreationProperties = props, DefaultBackgroundColor = System.Drawing.Color.White, Visibility = Visibility.Collapsed };
            Wv.CoreWebView2InitializationCompleted += OnInit;
            Wv.GotFocus += (s, e) => win.OnPageFocus();
            win.PagesHost.Children.Add(Wv);
            Wv.EnsureCoreWebView2Async();
        }

        void OnInit(object sender, CoreWebView2InitializationCompletedEventArgs e)
        {
            if (!e.IsSuccess)
            {
                win.Toast("Couldn't start the web engine: " + (e.InitializationException != null ? e.InitializationException.Message : "unknown error"));
                return;
            }
            var c = Wv.CoreWebView2;
            c.Settings.IsStatusBarEnabled = false;
            c.Settings.AreDefaultContextMenusEnabled = true;
            c.Settings.IsZoomControlEnabled = true;
            c.Settings.IsPasswordAutosaveEnabled = true;
            c.Settings.IsGeneralAutofillEnabled = true;

            c.NavigationStarting += OnNavStart;
            c.SourceChanged += (s, a) => { OnSource(); };
            c.NavigationCompleted += OnNavDone;
            c.DocumentTitleChanged += (s, a) => { Title = c.DocumentTitle ?? ""; win.TabChanged(this); win.History.Retitle(Url, Title, Priv); };
            c.FaviconChanged += (s, a) => { LoadFavicon(); };
            c.NewWindowRequested += (s, a) => { a.Handled = true; win.OnNewWindow(this, a.Uri, a.IsUserInitiated); };
            c.PermissionRequested += OnPermission;
            c.DownloadStarting += (s, a) => { win.Downloads.Start(a); };
            c.ContainsFullScreenElementChanged += (s, a) => { win.SetFullscreen(c.ContainsFullScreenElement); };
            c.IsDocumentPlayingAudioChanged += (s, a) => { Audible = c.IsDocumentPlayingAudio; win.TabChanged(this); };
            c.WebMessageReceived += (s, a) =>
            {
                string m = null;
                try { m = a.TryGetWebMessageAsString(); } catch { }
                if (m != null && m.StartsWith("k:")) win.RunShortcut(m.Substring(2));
            };
            c.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
            c.WebResourceRequested += OnRes;
            c.AddScriptToExecuteOnDocumentCreatedAsync(KeyScript);
            RefreshScript();

            if (Zoom != 1) Wv.ZoomFactor = Zoom;
            win.UpdateViews();
            if (PendingUrl != null) { var u = PendingUrl; PendingUrl = null; try { c.Navigate(u); } catch { } }
        }

        // Keys pressed while a page has focus: the page never sees these, Air handles them.
        const string KeyScript = @"(function(){var T=function(e){var k=e.key,c=e.ctrlKey||e.metaKey,s=e.shiftKey,a=e.altKey,n=null;
if(k==='F5')n='reload';else if(k==='F11')n='fullscreen';else if(k==='F12')n='devtools';
else if(c&&!a){var l=k.toLowerCase();
if(l==='t')n=s?'reopen':'new-tab';else if(l==='w')n='close-tab';else if(l==='n'&&s)n='private';else if(l==='l')n='focus-address';
else if(l==='r')n='reload';else if(l==='f'&&!s)n='find';else if(l==='d')n='bookmark';else if(l==='h')n='history';else if(l==='j')n='downloads';
else if(l==='='||l==='+')n='zoom-in';else if(l==='-')n='zoom-out';else if(l==='0')n='zoom-reset';else if(l==='p')n='print';else if(l===',')n='settings';
else if(k==='Tab')n=s?'prev-tab':'next-tab';else if(/^[1-9]$/.test(k)&&!s)n='tab:'+k;}
else if(a&&!c){if(k==='ArrowLeft')n='back';else if(k==='ArrowRight')n='forward';else if(k.toLowerCase()==='d')n='focus-address';}
if(n){e.preventDefault();e.stopPropagation();try{window.chrome.webview.postMessage('k:'+n);}catch(x){}}};
window.addEventListener('keydown',T,true);})();";

        void OnNavStart(object s, CoreWebView2NavigationStartingEventArgs a)
        {
            var c = Wv.CoreWebView2;
            string host = Ui.HostOf(a.Uri);
            var cur = Store.Site(PageHost);
            // Redirects nobody asked for, to another site, are stopped when pop-ups and redirects are blocked.
            bool block = cur.Pop == 2 || (cur.Pop == 0 && Store.D.S.BlockPopups);
            if (block && a.IsRedirected && !a.IsUserInitiated && PageHost.Length > 0 && host.Length > 0 && host != PageHost && Ui.IsWeb(a.Uri))
            {
                a.Cancel = true;
                win.Toast("Blocked a redirect from " + PageHost);
                return;
            }
            if (Ui.IsWeb(a.Uri))
            {
                PageHost = host; Blocked = 0;
                c.Settings.IsScriptEnabled = Store.Site(host).Js != 2;
            }
            Loading = true; Err = false;
            win.TabChanged(this);
        }

        void OnSource()
        {
            var src = Wv.Source != null ? Wv.Source.ToString() : "";
            if (Err && src.StartsWith("data:")) return;
            Url = src;
            if (Ui.IsWeb(src)) PageHost = Ui.HostOf(src);
            Fav = null;
            if (!Priv && Ui.IsWeb(src)) win.History.Add(src, Title);
            win.TabChanged(this);
        }

        void OnNavDone(object s, CoreWebView2NavigationCompletedEventArgs a)
        {
            Loading = false;
            var c = Wv.CoreWebView2;
            CanBack = c.CanGoBack; CanFwd = c.CanGoForward;
            if (!a.IsSuccess && a.WebErrorStatus != CoreWebView2WebErrorStatus.OperationCanceled && a.WebErrorStatus != CoreWebView2WebErrorStatus.ConnectionAborted)
            {
                Err = true;
                var dark = C.Dark;
                string bg = dark ? "#101012" : "#fff", fg = dark ? "#f0f0f2" : "#1c1d21", mu = dark ? "#a0a1a8" : "#5e606b";
                var u = System.Net.WebUtility.HtmlEncode(Url);
                c.NavigateToString("<meta charset=utf-8><body style=\"font:15px Segoe UI,sans-serif;background:" + bg + ";color:" + fg + ";display:grid;place-items:center;height:100vh;margin:0\"><div style=\"max-width:520px;padding:24px\"><h1 style=\"font-size:26px;margin:0 0 8px\">This page can't be reached</h1><p style=\"color:" + mu + ";margin:0 0 6px\">" + System.Net.WebUtility.HtmlEncode(Ui.HostOf(Url)) + "</p><p style=\"color:" + mu + ";margin:0 0 20px\">" + a.WebErrorStatus + "</p><a href=\"" + u + "\" style=\"color:#6c71f5\">Try again</a></div></body>");
            }
            win.TabChanged(this);
        }

        async void LoadFavicon()
        {
            try
            {
                var c = Wv.CoreWebView2;
                if (string.IsNullOrEmpty(c.FaviconUri)) { Fav = null; win.TabChanged(this); return; }
                using (var st = await c.GetFaviconAsync(CoreWebView2FaviconImageFormat.Png))
                {
                    if (st == null) return;
                    var ms = new MemoryStream();
                    st.CopyTo(ms); ms.Position = 0;
                    var bi = new BitmapImage();
                    bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.StreamSource = ms; bi.EndInit(); bi.Freeze();
                    Fav = bi;
                }
                win.TabChanged(this);
            }
            catch { }
        }

        void OnPermission(object s, CoreWebView2PermissionRequestedEventArgs a)
        {
            string key = null;
            switch (a.PermissionKind)
            {
                case CoreWebView2PermissionKind.Geolocation: key = "loc"; break;
                case CoreWebView2PermissionKind.Camera: key = "cam"; break;
                case CoreWebView2PermissionKind.Microphone: key = "mic"; break;
                case CoreWebView2PermissionKind.Notifications: key = "notif"; break;
            }
            if (key == null) return;
            string host = Ui.HostOf(a.Uri);
            int v = Store.Site(host).Get(key);
            if (v == 1) { a.State = CoreWebView2PermissionState.Allow; return; }
            if (v == 2) { a.State = CoreWebView2PermissionState.Deny; return; }
            var d = a.GetDeferral();
            win.AskPermission(host, key, allow =>
            {
                Store.SetSite(host, key, allow ? 1 : 2);
                a.State = allow ? CoreWebView2PermissionState.Allow : CoreWebView2PermissionState.Deny;
                d.Complete();
            });
        }

        void OnRes(object s, CoreWebView2WebResourceRequestedEventArgs a)
        {
            var st = Store.D.S;
            if (!st.AdBlock || a.ResourceContext == CoreWebView2WebResourceContext.Document) return;
            string host;
            try { host = new Uri(a.Request.Uri).Host; } catch { return; }
            if (host.StartsWith("www.")) host = host.Substring(4);
            if (Store.Site(PageHost).Ads == 2) return;
            if (AdBlock.ShouldBlock(host, PageHost, st.AdLevel, a.ResourceContext == CoreWebView2WebResourceContext.Media))
            {
                a.Response = Wv.CoreWebView2.Environment.CreateWebResourceResponse(null, 200, "OK", "Content-Type: text/plain");
                Blocked++;
                win.BlockedChanged(this);
            }
        }

        public async void RefreshScript()
        {
            if (!Ready) return;
            var c = Wv.CoreWebView2;
            try
            {
                if (scriptId != null) { c.RemoveScriptToExecuteOnDocumentCreated(scriptId); scriptId = null; }
                if (!Store.D.S.AdBlock) return;
                var off = new List<string>();
                foreach (var kv in Store.D.Sites) if (kv.Value.Ads == 2) off.Add(kv.Key);
                scriptId = await c.AddScriptToExecuteOnDocumentCreatedAsync(AdBlock.PageScript(off, Store.D.S.AdLevel));
            }
            catch { }
        }

        public void SetDesktop(bool on)
        {
            if (!Ready) return;
            var ua = on ? "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36" : "";
            try { Wv.CoreWebView2.Settings.UserAgent = ua.Length == 0 ? Wv.CoreWebView2.Settings.UserAgent : ua; Wv.CoreWebView2.Reload(); } catch { }
        }

        public void SetZoom(double z)
        {
            Zoom = Math.Max(0.25, Math.Min(5, z));
            if (Wv != null) { try { Wv.ZoomFactor = Zoom; } catch { } }
        }

        public async Task CaptureThumb()
        {
            if (!Ready || Home || Wv.Visibility != Visibility.Visible) return;
            try
            {
                var ms = new MemoryStream();
                await Wv.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png, ms);
                ms.Position = 0;
                var bi = new BitmapImage();
                bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.DecodePixelWidth = 480; bi.StreamSource = ms; bi.EndInit(); bi.Freeze();
                Thumb = bi;
            }
            catch { }
        }

        public void Dispose()
        {
            if (Wv == null) return;
            win.PagesHost.Children.Remove(Wv);
            try { Wv.Dispose(); } catch { }
            Wv = null;
        }
    }
}
