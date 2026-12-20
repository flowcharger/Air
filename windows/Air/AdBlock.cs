using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Text;

namespace Air
{
    // Air Block: the same host lists and the same never-touch list as Air for Android.
    public static class AdBlock
    {
        static readonly string[] Except =
        {
            "youtube.com","youtu.be","youtube-nocookie.com","googlevideo.com","ytimg.com","ggpht.com","gstatic.com","googleusercontent.com",
            "accounts.google.com","cloudflare.com","cloudflareinsights.com","hcaptcha.com","recaptcha.net","arkoselabs.com","funcaptcha.com",
            "turnstile.com","reddit.com","redd.it","redditmedia.com","redditstatic.com","vimeo.com","vimeocdn.com","twimg.com","fbcdn.net",
            "cdninstagram.com","imgur.com","ttvnw.net","twitch.tv","dmcdn.net","dailymotion.com","tiktokcdn.com","soundcloud.com","sndcdn.com"
        };
        public static int HostCount { get { return all.Count; } }
        static HashSet<string> all = new HashSet<string>(), third = new HashSet<string>(), exc = new HashSet<string>(Except);

        public static string Resource(string name)
        {
            var asm = Assembly.GetExecutingAssembly();
            using (var s = asm.GetManifestResourceStream(name))
            {
                if (s == null) return "";
                using (var r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd();
            }
        }

        static HashSet<string> Read(string name)
        {
            var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var line in Resource(name).Split('\n'))
            {
                var t = line.Trim();
                if (t.Length > 0) set.Add(t);
            }
            return set;
        }

        public static void Init() { all = Read("hosts.txt"); third = Read("hosts3p.txt"); }

        static bool In(HashSet<string> set, string host)
        {
            var h = host;
            while (!string.IsNullOrEmpty(h))
            {
                if (set.Contains(h)) return true;
                int i = h.IndexOf('.');
                if (i < 0) return false;
                h = h.Substring(i + 1);
            }
            return false;
        }

        // Cloudflare, captcha and bot checks are left completely alone.
        public static bool NeverBlock(string host)
        {
            return string.IsNullOrEmpty(host) || host.Contains("captcha") || host.Contains("challenge") || In(exc, host);
        }

        static string Base(string h) { var p = h.Split('.'); return p.Length <= 2 ? h : p[p.Length - 2] + "." + p[p.Length - 1]; }

        public static bool ShouldBlock(string host, string pageHost, int level, bool media)
        {
            if (NeverBlock(host) || NeverBlock(pageHost)) return false;
            if (In(all, host)) return true;
            if (!media && level >= 1 && !string.IsNullOrEmpty(pageHost) && Base(host) != Base(pageHost) && In(third, host)) return true;
            return false;
        }

        // The two page scripts from Air for Android's blocker, with a small shim standing in for its extension messaging.
        public static string PageScript(List<string> offHosts, int level)
        {
            var sb = new StringBuilder();
            sb.Append("(function(){var OFF=[");
            for (int i = 0; i < offHosts.Count; i++) { if (i > 0) sb.Append(','); sb.Append('"').Append(offHosts[i].Replace("\\", "").Replace("\"", "")).Append('"'); }
            sb.Append("];var h=location.hostname.replace(/^www\\./,'');var off=OFF.indexOf(h)>=0;");
            sb.Append("window.browser={runtime:{sendMessage:function(){return Promise.resolve({ads:!off,level:").Append(level).Append("});}}};})();\n");
            sb.Append("(function(){if(/(^|\\.)youtube(-nocookie)?\\.com$/.test(location.hostname)){if(!/(^|\\.)youtube\\.com$/.test(location.hostname))return;\n");
            sb.Append(Resource("yt-ads.js")).Append("\n}else if(/^https?:$/.test(location.protocol)){\n").Append(Resource("cosmetic.js")).Append("\n}})();");
            return sb.ToString();
        }
    }
}
