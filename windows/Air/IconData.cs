// Generated from Air for Android's vector drawables (res/drawable/ic_*.xml). Do not edit by hand.
using System.Collections.Generic;

namespace Air
{
    public sealed class P
    {
        public string D, Fill, Stroke; public float W; public int Cap, Join; public bool EvenOdd;
        public P(string d, string fill, string stroke, float w, int cap, int join, bool eo) { D = d; Fill = fill; Stroke = stroke; W = w; Cap = cap; Join = join; EvenOdd = eo; }
    }
    public sealed class IconDef
    {
        public float View; public P[] Paths;
        public IconDef(float view, P[] paths) { View = view; Paths = paths; }
    }
    public static class IconData
    {
        public static readonly Dictionary<string, IconDef> All = new Dictionary<string, IconDef>
        {
        ["back"] = new IconDef(24f, new P[] { new P("M15,5.5 L8.5,12 L15,18.5","none","ink",1.9f,1,1,false) }),
        ["battery"] = new IconDef(24f, new P[] { new P("M3,8 h14 a2,2 0 0 1 2,2 v4 a2,2 0 0 1 -2,2 H3 a2,2 0 0 1 -2,-2 v-4 a2,2 0 0 1 2,-2Z","none","ink",1.9f,1,1,false), new P("M21,10.5 v3","none","ink",1.9f,1,1,false), new P("M7,12 h5","none","ink",1.9f,1,1,false) }),
        ["bell"] = new IconDef(24f, new P[] { new P("M6,17 L6,11 A6,6 0 0,1 18,11 L18,17 L20,19 L4,19 Z","none","ink",1.9f,1,1,false), new P("M10,21.5 L14,21.5","none","ink",1.9f,1,0,false) }),
        ["bookmark"] = new IconDef(24f, new P[] { new P("M6,3 h12 a2,2 0 0 1 2,2 v16 l-8,-4 -8,4 V5 a2,2 0 0 1 2,-2Z","none","ink",1.9f,1,1,false) }),
        ["bookmark_fill"] = new IconDef(24f, new P[] { new P("M6,3 h12 a2,2 0 0 1 2,2 v16 l-8,-4 -8,4 V5 a2,2 0 0 1 2,-2Z","ink","ink",1.2f,0,1,false) }),
        ["camera"] = new IconDef(24f, new P[] { new P("M4 8h3l1.5 -2.5h7L17 8h3a1 1 0 0 1 1 1v9a1 1 0 0 1 -1 1H4a1 1 0 0 1 -1 -1V9a1 1 0 0 1 1 -1z","none","ink",1.9f,1,1,false), new P("M12 10.5a3.3 3.3 0 1 0 0 6.6a3.3 3.3 0 1 0 0 -6.6z","none","ink",1.9f,1,1,false) }),
        ["check"] = new IconDef(24f, new P[] { new P("M5,12.5 l4.5,4.5 l9.5,-10","none","ink",1.9f,1,1,false) }),
        ["close"] = new IconDef(24f, new P[] { new P("M6,6 L18,18 M18,6 L6,18","none","ink",1.9f,1,1,false) }),
        ["code"] = new IconDef(24f, new P[] { new P("M8.5,7 L3.5,12 L8.5,17","none","ink",1.9f,1,1,false), new P("M15.5,7 L20.5,12 L15.5,17","none","ink",1.9f,1,1,false), new P("M13.2,5.5 L10.8,18.5","none","ink",1.9f,1,1,false) }),
        ["cookie"] = new IconDef(24f, new P[] { new P("M12,3 A9,9 0 1,0 21,12 A3.2,3.2 0 0,1 17.6,8.6 A3.2,3.2 0 0,1 14.4,5.2 A3.2,3.2 0 0,1 12,3 Z","none","ink",1.9f,1,1,false), new P("M8.5,10 L8.5,10.1","none","ink",1.9f,1,1,false), new P("M11.5,15.5 L11.5,15.6","none","ink",1.9f,1,1,false), new P("M15.7,14.3 L15.7,14.4","none","ink",1.9f,1,1,false) }),
        ["copy"] = new IconDef(24f, new P[] { new P("M9 9h10a1 1 0 0 1 1 1v10a1 1 0 0 1 -1 1H9a1 1 0 0 1 -1 -1V10a1 1 0 0 1 1 -1z","none","ink",1.9f,1,1,false), new P("M5 15H4a1 1 0 0 1 -1 -1V4a1 1 0 0 1 1 -1h10a1 1 0 0 1 1 1v1","none","ink",1.9f,1,1,false) }),
        ["desktop"] = new IconDef(24f, new P[] { new P("M5,4 h14 a2,2 0 0 1 2,2 v8 a2,2 0 0 1 -2,2 H5 a2,2 0 0 1 -2,-2 V6 a2,2 0 0 1 2,-2Z","none","ink",1.9f,1,1,false), new P("M8,20 h8 M12,16 v4","none","ink",1.9f,1,1,false) }),
        ["download"] = new IconDef(24f, new P[] { new P("M12,3 v12 M7,10 l5,5 5,-5","none","ink",1.9f,1,1,false), new P("M4,17 v3 h16 v-3","none","ink",1.9f,1,1,false) }),
        ["extension"] = new IconDef(24f, new P[] { new P("M20.5,11 H19 V7 c0,-1.1 -0.9,-2 -2,-2 h-4 V3.5 C13,2.12 11.88,1 10.5,1 S8,2.12 8,3.5 V5 H4 c-1.1,0 -2,0.9 -2,2 v3.8 H3.5 c1.49,0 2.7,1.21 2.7,2.7 s-1.21,2.7 -2.7,2.7 H2 V20 c0,1.1 0.9,2 2,2 h3.8 v-1.5 c0,-1.49 1.21,-2.7 2.7,-2.7 s2.7,1.21 2.7,2.7 V22 H17 c1.1,0 2,-0.9 2,-2 v-4 h1.5 c1.38,0 2.5,-1.12 2.5,-2.5 S21.88,11 20.5,11 z","none","ink",1.7f,0,1,false) }),
        ["eye"] = new IconDef(24f, new P[] { new P("M2,12 C4.6,7.4 8,5.2 12,5.2 C16,5.2 19.4,7.4 22,12 C19.4,16.6 16,18.8 12,18.8 C8,18.8 4.6,16.6 2,12 Z","none","ink",1.8f,0,1,false), new P("M15.2,12 A3.2,3.2 0 1,1 8.8,12 A3.2,3.2 0 1,1 15.2,12 Z","ink","none",1f,0,0,false) }),
        ["eye_off"] = new IconDef(24f, new P[] { new P("M2.8,12 C2.8,12 6.2,5.8 12,5.8 C17.8,5.8 21.2,12 21.2,12 C21.2,12 17.8,18.2 12,18.2 C6.2,18.2 2.8,12 2.8,12Z","none","ink",1.9f,1,1,false), new P("M9.1,12 a2.9,2.9 0 1,0 5.8,0 a2.9,2.9 0 1,0 -5.8,0","none","ink",1.9f,1,1,false), new P("M4.5,19.5 L19.5,4.5","none","ink",1.9f,1,1,false) }),
        ["file"] = new IconDef(24f, new P[] { new P("M7,3 h7 l5,5 v13 h-12 z","none","ink",1.9f,1,1,false), new P("M14,3 v5 h5","none","ink",1.9f,1,1,false) }),
        ["forward"] = new IconDef(24f, new P[] { new P("M9,5.5 L15.5,12 L9,18.5","none","ink",1.9f,1,1,false) }),
        ["gear"] = new IconDef(24f, new P[] { new P("M10.19,4.72 L10.54,2.21 L13.46,2.21 L13.81,4.72 A7.5,7.5 0 0,1 15.86,5.57 L17.89,4.04 L19.96,6.11 L18.43,8.14 A7.5,7.5 0 0,1 19.28,10.19 L21.79,10.54 L21.79,13.46 L19.28,13.81 A7.5,7.5 0 0,1 18.43,15.86 L19.96,17.89 L17.89,19.96 L15.86,18.43 A7.5,7.5 0 0,1 13.81,19.28 L13.46,21.79 L10.54,21.79 L10.19,19.28 A7.5,7.5 0 0,1 8.14,18.43 L6.11,19.96 L4.04,17.89 L5.57,15.86 A7.5,7.5 0 0,1 4.72,13.81 L2.21,13.46 L2.21,10.54 L4.72,10.19 A7.5,7.5 0 0,1 5.57,8.14 L4.04,6.11 L6.11,4.04 L8.14,5.57 A7.5,7.5 0 0,1 10.19,4.72 Z","none","ink",1.7f,1,1,false), new P("M15,12 A3,3 0 1,1 9,12 A3,3 0 1,1 15,12 Z","none","ink",1.7f,1,1,false) }),
        ["globe"] = new IconDef(24f, new P[] { new P("M12,3 A9,9 0 1,1 12,21 A9,9 0 1,1 12,3 z","none","ink",1.9f,1,1,false), new P("M3,12 h18","none","ink",1.9f,1,1,false), new P("M12,3 c-3.5,3 -3.5,15 0,18 c3.5,-3 3.5,-15 0,-18","none","ink",1.9f,1,1,false) }),
        ["group"] = new IconDef(24f, new P[] { new P("M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M14 14h6v6h-6z","none","ink",1.9f,0,1,false) }),
        ["history"] = new IconDef(24f, new P[] { new P("M3,11 a9,9 0 1 1 2,7","none","ink",1.9f,1,1,false), new P("M3,5 v6 h6 M12,7 v5 l3,2","none","ink",1.9f,1,1,false) }),
        ["home"] = new IconDef(24f, new P[] { new P("M3.8,11.4 L12,4 L20.2,11.4","none","ink",1.9f,1,1,false), new P("M6,10 v8.2 a1.6,1.6 0 0 0 1.6,1.6 h2.6 v-5 h3.6 v5 h2.6 a1.6,1.6 0 0 0 1.6,-1.6 V10","none","ink",1.9f,1,1,false) }),
        ["image"] = new IconDef(24f, new P[] { new P("M4,5 h16 v14 h-16 z","none","ink",1.9f,1,1,false), new P("M4,17 l5,-5 l4,4 l3,-3 l4,4","none","ink",1.9f,1,1,false), new P("M9,8.5 a1.2,1.2 0 1,0 0.01,0 z","none","ink",1.9f,1,1,false) }),
        ["info"] = new IconDef(24f, new P[] { new P("M3,12 a9,9 0 1,0 18,0 a9,9 0 1,0 -18,0","none","ink",1.9f,1,1,false), new P("M12,11 v5.5 M12,7.8 v0.4","none","ink",1.9f,1,1,false) }),
        ["install"] = new IconDef(24f, new P[] { new P("M5,4 h14 a1.5,1.5 0 0 1 1.5,1.5 v9 a1.5,1.5 0 0 1 -1.5,1.5 h-14 a1.5,1.5 0 0 1 -1.5,-1.5 v-9 a1.5,1.5 0 0 1 1.5,-1.5 z M9,20 h6 M12,16 v4","none","ink",1.8f,1,1,false), new P("M12,6.8 v5 M9.8,9.8 l2.2,2.2 l2.2,-2.2","none","ink",1.8f,1,1,false) }),
        ["key"] = new IconDef(24f, new P[] { new P("M8,10.5 a3.5,3.5 0 1,0 0.01,0 z","none","ink",1.9f,1,1,false), new P("M10.5,12 l9,-9 M16,6.5 l3,3 M13.5,9 l2,2","none","ink",1.9f,1,1,false) }),
        ["lock"] = new IconDef(24f, new P[] { new P("M7,11 V8 a5,5 0 0 1 10,0 v3","none","ink",1.9f,1,1,false), new P("M6.5,11 h11.0 a1.5,1.5 0 0 1 1.5,1.5 v6.0 a1.5,1.5 0 0 1 -1.5,1.5 h-11.0 a1.5,1.5 0 0 1 -1.5,-1.5 v-6.0 a1.5,1.5 0 0 1 1.5,-1.5Z","none","ink",1.9f,1,1,false) }),
        ["logo"] = new IconDef(100f, new P[] { new P("M50,4 L13,18 L13,50 C13,71 28,88 50,97 Z","#7F84FF","none",1f,0,0,false), new P("M50,4 L87,18 L87,50 C87,71 72,88 50,97 Z","#4C54D2","none",1f,0,0,false), new P("M50,25 L68,73 L58.5,73 L55,63 L45,63 L41.5,73 L32,73 Z M50,39 L47,54 L53,54 Z","#FFFFFF","none",1f,0,0,true), new P("M72,44 L82,44 M72,52 L79,52","none","#FFFFFF",3.2f,1,0,false) }),
        ["memory"] = new IconDef(24f, new P[] { new P("M7,7 L17,7 A1.5,1.5 0 0,1 18.5,8.5 L18.5,15.5 A1.5,1.5 0 0,1 17,17 L7,17 A1.5,1.5 0 0,1 5.5,15.5 L5.5,8.5 A1.5,1.5 0 0,1 7,7 Z","none","ink",1.9f,1,1,false), new P("M9.5,10.5 L14.5,10.5 L14.5,13.5 L9.5,13.5 Z","none","ink",1.5f,1,1,false), new P("M9,3.5 L9,7 M12,3.5 L12,7 M15,3.5 L15,7 M9,17 L9,20.5 M12,17 L12,20.5 M15,17 L15,20.5","none","ink",1.6f,1,1,false) }),
        ["mic"] = new IconDef(24f, new P[] { new P("M9.5,5 A2.5,2.5 0 0,1 14.5,5 L14.5,11 A2.5,2.5 0 0,1 9.5,11 Z","none","ink",1.9f,1,1,false), new P("M5.5,10.5 C5.5,14.4 8.2,16.8 12,16.8 C15.8,16.8 18.5,14.4 18.5,10.5","none","ink",1.9f,1,1,false), new P("M12,16.8 L12,21 M8.8,21 L15.2,21","none","ink",1.9f,1,1,false) }),
        ["more"] = new IconDef(24f, new P[] { new P("M12,3.9 a1.7,1.7 0 1,0 0.01,0 z","ink","none",1f,0,0,false), new P("M12,10.3 a1.7,1.7 0 1,0 0.01,0 z","ink","none",1f,0,0,false), new P("M12,16.7 a1.7,1.7 0 1,0 0.01,0 z","ink","none",1f,0,0,false) }),
        ["newtab"] = new IconDef(24f, new P[] { new P("M5,4 h14 a2,2 0 0 1 2,2 v12 a2,2 0 0 1 -2,2 H5 a2,2 0 0 1 -2,-2 V6 a2,2 0 0 1 2,-2Z","none","ink",1.9f,1,1,false), new P("M12,8 v8 M8,12 h8","none","ink",1.9f,1,1,false) }),
        ["palette"] = new IconDef(24f, new P[] { new P("M12,3 A9,9 0 1,1 12,21 A9,9 0 1,1 12,3 z","none","ink",1.9f,1,1,false), new P("M12,3 A9,9 0 0,0 12,21 z","ink","none",1f,0,0,false) }),
        ["pin"] = new IconDef(24f, new P[] { new P("M12,21.5 C12,21.5 5,14.6 5,9.6 A7,7 0 0,1 19,9.6 C19,14.6 12,21.5 12,21.5 Z","none","ink",1.9f,1,1,false), new P("M14.5,9.5 A2.5,2.5 0 1,1 9.5,9.5 A2.5,2.5 0 1,1 14.5,9.5 Z","none","ink",1.9f,1,1,false) }),
        ["plus"] = new IconDef(24f, new P[] { new P("M12,5 v14 M5,12 h14","none","ink",1.9f,1,1,false) }),
        ["recent"] = new IconDef(24f, new P[] { new P("M9,3 h9 a2,2 0 0 1 2,2 v12 a2,2 0 0 1 -2,2 H9 a2,2 0 0 1 -2,-2 V5 a2,2 0 0 1 2,-2Z","none","ink",1.9f,1,1,false), new P("M4,7 v13 a2,2 0 0 0 2,2 h11","none","ink",1.9f,1,1,false) }),
        ["reload"] = new IconDef(24f, new P[] { new P("M19.2,12 a7.2,7.2 0 1 1 -2.2,-5.2","none","ink",1.9f,1,1,false), new P("M19.4,4.6 v4.2 h-4.2","none","ink",1.9f,1,1,false) }),
        ["search"] = new IconDef(24f, new P[] { new P("M4.5,11 a6.5,6.5 0 1,0 13.0,0 a6.5,6.5 0 1,0 -13.0,0","none","ink",1.9f,1,1,false), new P("M20,20 L15.8,15.8","none","ink",1.9f,1,1,false) }),
        ["share"] = new IconDef(24f, new P[] { new P("M3.6,12 a2.4,2.4 0 1,0 4.8,0 a2.4,2.4 0 1,0 -4.8,0","none","ink",1.9f,1,1,false), new P("M15.1,6 a2.4,2.4 0 1,0 4.8,0 a2.4,2.4 0 1,0 -4.8,0","none","ink",1.9f,1,1,false), new P("M15.1,18 a2.4,2.4 0 1,0 4.8,0 a2.4,2.4 0 1,0 -4.8,0","none","ink",1.9f,1,1,false), new P("M8.1,10.9 L15.4,7.1 M8.1,13.1 L15.4,16.9","none","ink",1.9f,1,1,false) }),
        ["shield"] = new IconDef(24f, new P[] { new P("M12,3 l7,3 v5.5 c0,4.5 -3,8 -7,9.5 c-4,-1.5 -7,-5 -7,-9.5 v-5.5 z","none","ink",1.9f,1,1,false), new P("M9,12 l2.2,2.2 l3.8,-4.4","none","ink",1.9f,1,1,false) }),
        ["sparkle"] = new IconDef(24f, new P[] { new P("M11,3 C11.7,8.2 14.8,11.3 20,12 C14.8,12.7 11.7,15.8 11,21 C10.3,15.8 7.2,12.7 2,12 C7.2,11.3 10.3,8.2 11,3 Z","none","ink",1.8f,0,1,false), new P("M19,2.5 L19,7.5 M16.5,5 L21.5,5","none","ink",1.8f,1,0,false) }),
        ["star"] = new IconDef(24f, new P[] { new P("M12,3.5 l2.6,5.4 5.9,0.8 -4.3,4.1 1.1,5.8 -5.3,-2.8 -5.3,2.8 1.1,-5.8 -4.3,-4.1 5.9,-0.8Z","none","ink",1.9f,1,1,false) }),
        ["stop"] = new IconDef(24f, new P[] { new P("M6,6 L18,18 M18,6 L6,18","none","ink",1.9f,1,1,false) }),
        ["swap"] = new IconDef(24f, new P[] { new P("M8,20 v-14 M4,10 l4,-4 l4,4","none","ink",1.9f,1,1,false), new P("M16,4 v14 M12,14 l4,4 l4,-4","none","ink",1.9f,1,1,false) }),
        ["trash"] = new IconDef(24f, new P[] { new P("M4,7 h16 M10,11 v6 M14,11 v6 M6,7 l1,12 a2,2 0 0 0 2,2 h6 a2,2 0 0 0 2,-2 l1,-12 M9,7 V4 h6 v3","none","ink",1.9f,1,1,false) }),
        ["tune"] = new IconDef(24f, new P[] { new P("M4,7 h8 M17,7 h3","none","ink",1.9f,1,1,false), new P("M12.3,7 a2.2,2.2 0 1,0 4.4,0 a2.2,2.2 0 1,0 -4.4,0","none","ink",1.9f,1,1,false), new P("M4,12 h2 M11,12 h9","none","ink",1.9f,1,1,false), new P("M6.3,12 a2.2,2.2 0 1,0 4.4,0 a2.2,2.2 0 1,0 -4.4,0","none","ink",1.9f,1,1,false), new P("M4,17 h9 M18,17 h2","none","ink",1.9f,1,1,false), new P("M13.3,17 a2.2,2.2 0 1,0 4.4,0 a2.2,2.2 0 1,0 -4.4,0","none","ink",1.9f,1,1,false) }),
        ["volume"] = new IconDef(24f, new P[] { new P("M4,9.5 L8,9.5 L12.5,5.5 L12.5,18.5 L8,14.5 L4,14.5 Z","none","ink",1.9f,1,1,false), new P("M15.5,9 C16.8,10.3 16.8,13.7 15.5,15","none","ink",1.9f,1,1,false), new P("M18,6.5 C20.7,9.2 20.7,14.8 18,17.5","none","ink",1.9f,1,1,false) }),
        ["volume_off"] = new IconDef(24f, new P[] { new P("M4,9.5 L8,9.5 L12.5,5.5 L12.5,18.5 L8,14.5 L4,14.5 Z","none","ink",1.9f,1,1,false), new P("M16.5,9.5 L21,14.5 M21,9.5 L16.5,14.5","none","ink",1.9f,1,1,false) }),
        ["zoom"] = new IconDef(24f, new P[] { new P("M4,11 a7,7 0 1,0 14,0 a7,7 0 1,0 -14,0","none","ink",1.9f,1,1,false), new P("M20,20 L16,16 M8,11 h6 M11,8 v6","none","ink",1.9f,1,1,false) }),
        };
    }
}
