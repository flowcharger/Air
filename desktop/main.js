"use strict";
const { app, BrowserWindow, ipcMain, session, shell, nativeTheme, dialog, Menu, net, webContents } = require("electron");
const path = require("path");
const fs = require("fs");
const { pathToFileURL } = require("url");

// ---- one window, one data folder ------------------------------------------------------------
if (!app.requestSingleInstanceLock()) {
  app.quit();
  process.exit(0);
}
Menu.setApplicationMenu(null);

if (process.env.AIR_TEST) app.setPath("userData", fs.mkdtempSync(path.join(require("os").tmpdir(), "air-test-")));
const DATA = () => path.join(app.getPath("userData"), "air-data.json");
const DEFAULTS = {
  settings: {
    language: "", theme: "system", engine: "brave", adBlock: true, adLevel: 1, blockPopups: false,
    bookmarkBar: true, https: true, home: "", restore: true, autoTranslate: false,
    newsOn: true, newsSources: ["bbc", "aljazeera", "dw", "verge"], bg: "plain", bgImage: ""
  },
  bookmarks: [], history: [], groups: [], session: null, sites: {}
};
let store = JSON.parse(JSON.stringify(DEFAULTS));
function load() {
  try {
    const raw = JSON.parse(fs.readFileSync(DATA(), "utf8"));
    store = { ...store, ...raw, settings: { ...DEFAULTS.settings, ...(raw.settings || {}) } };
  } catch (e) { /* first start */ }
}
let saveTimer = null;
function save() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    try { fs.writeFileSync(DATA(), JSON.stringify(store)); } catch (e) { /* disk full or locked: next change tries again */ }
  }, 300);
}
function saveNow() {
  clearTimeout(saveTimer);
  try { fs.writeFileSync(DATA(), JSON.stringify(store)); } catch (e) { /* ignore */ }
}

// ---- language: asked for at the engine level before it starts -------------------------------------
function acceptLang(code) {
  const c = code || "en";
  return c === "en" ? "en-US,en;q=0.9" : `${c},en-US;q=0.8,en;q=0.7`;
}
app.on("ready", () => {});
load();
if (store.settings.language) app.commandLine.appendSwitch("lang", store.settings.language);
app.commandLine.appendSwitch("enable-features", "WebRTCPipeWireCapturer");

// ---- the blocker (same lists as Air for Android) ------------------------------------------------
const EXCEPT = [
  "youtube.com", "youtu.be", "youtube-nocookie.com", "googlevideo.com", "ytimg.com", "ggpht.com", "gstatic.com",
  "googleusercontent.com", "accounts.google.com", "cloudflare.com", "cloudflareinsights.com", "hcaptcha.com",
  "recaptcha.net", "arkoselabs.com", "funcaptcha.com", "turnstile.com", "reddit.com", "redd.it", "redditmedia.com",
  "redditstatic.com", "vimeo.com", "vimeocdn.com", "twimg.com", "fbcdn.net", "cdninstagram.com", "imgur.com",
  "ttvnw.net", "twitch.tv", "dmcdn.net", "dailymotion.com", "tiktokcdn.com", "soundcloud.com", "sndcdn.com"
];
let ALL = new Set(), THIRD = new Set();
function readList(name) {
  try {
    return new Set(fs.readFileSync(path.join(__dirname, "lists", name), "utf8").split("\n").map((s) => s.trim()).filter(Boolean));
  } catch (e) { return new Set(); }
}
ALL = readList("hosts.txt");
THIRD = readList("hosts3p.txt");
const EXC = new Set(EXCEPT);
function hostOf(u) { try { return new URL(u).hostname.replace(/^www\./, ""); } catch (e) { return ""; } }
function inSet(set, host) {
  let h = host;
  while (h) {
    if (set.has(h)) return true;
    const i = h.indexOf(".");
    if (i < 0) return false;
    h = h.slice(i + 1);
  }
  return false;
}
// Per-site choices, same keys as Air for Android: ads and js are true/false; the rest are 0 ask, 1 allow, 2 block.
function siteVal(host, key) { const s = store.sites[host]; return s ? s[key] : undefined; }
function siteSet(host, patch) {
  const cur = { ...(store.sites[host] || {}), ...patch };
  for (const k of Object.keys(cur)) if (cur[k] === undefined || cur[k] === 0 || (k === "ads" && cur[k] === true) || (k === "js" && cur[k] === true)) delete cur[k];
  if (Object.keys(cur).length) store.sites[host] = cur; else delete store.sites[host];
  save();
}
function neverBlock(host) {
  // Cloudflare, captcha and bot checks are left completely alone.
  return !host || host.includes("captcha") || host.includes("challenge") || inSet(EXC, host);
}
function baseDomain(h) { const p = h.split("."); return p.slice(-2).join("."); }

const blockedByContents = new Map(); // webContents id -> count
const pageHostByContents = new Map(); // webContents id -> top page host
let dirty = new Set();

const seenSessions = new WeakSet();
function prepareSession(ses) {
  if (seenSessions.has(ses)) return;
  seenSessions.add(ses);
  ses.webRequest.onBeforeRequest((d, cb) => {
    const s = store.settings;
    if (!s.adBlock || d.resourceType === "mainFrame") return cb({});
    const host = hostOf(d.url);
    const page = pageHostByContents.get(d.webContentsId) || hostOf(d.referrer || "");
    if (neverBlock(host) || neverBlock(page) || siteVal(page, "ads") === false) return cb({});
    const media = d.resourceType === "media";
    let hit = inSet(ALL, host);
    if (!hit && !media && s.adLevel >= 1 && page && baseDomain(host) !== baseDomain(page) && inSet(THIRD, host)) hit = true;
    if (hit) {
      blockedByContents.set(d.webContentsId, (blockedByContents.get(d.webContentsId) || 0) + 1);
      dirty.add(d.webContentsId);
      return cb({ cancel: true });
    }
    cb({});
  });
  ses.webRequest.onBeforeSendHeaders((d, cb) => {
    const h = { ...d.requestHeaders };
    h["Accept-Language"] = acceptLang(store.settings.language);
    cb({ requestHeaders: h });
  });
  ses.webRequest.onHeadersReceived((d, cb) => {
    if (d.resourceType === "mainFrame" || d.resourceType === "subFrame") {
      const page = d.resourceType === "mainFrame" ? hostOf(d.url) : pageHostByContents.get(d.webContentsId) || hostOf(d.url);
      if (siteVal(page, "js") === false) {
        const h = { ...d.responseHeaders };
        h["Content-Security-Policy"] = ["script-src 'none'"];
        return cb({ responseHeaders: h });
      }
    }
    cb({});
  });
  ses.setPermissionRequestHandler((wc, permission, cb, details) => {
    const host = hostOf(details.requestingUrl || wc.getURL());
    const ok = new Set(["fullscreen", "clipboard-sanitized-write", "pointerLock", "window-management"]);
    if (ok.has(permission)) return cb(true);
    let keys;
    if (permission === "media") keys = (details.mediaTypes || ["video", "audio"]).map((t) => (t === "video" ? "cam" : "mic"));
    else if (permission === "geolocation") keys = ["loc"];
    else if (permission === "notifications") keys = ["notif"];
    else keys = ["x:" + permission];
    const vals = keys.map((k) => siteVal(host, k) || 0);
    if (vals.includes(2)) return cb(false);
    if (vals.every((v) => v === 1)) return cb(true);
    if (!win) return cb(false);
    const id = Math.random().toString(36).slice(2);
    pendingPerms.set(id, { cb, host, keys });
    win.webContents.send("perm:ask", { id, host, keys, permission });
    setTimeout(() => { if (pendingPerms.has(id)) { pendingPerms.delete(id); try { cb(false); } catch (e) { /* gone */ } } }, 60000);
  });
  ses.on("will-download", (_e, item) => {
    const dir = app.getPath("downloads");
    let name = item.getFilename() || "download";
    let target = path.join(dir, name);
    let n = 1;
    const ext = path.extname(name), base = path.basename(name, ext);
    while (fs.existsSync(target)) target = path.join(dir, `${base} (${n++})${ext}`);
    item.setSavePath(target);
    const rec = { id: Date.now() + Math.random(), name: path.basename(target), path: target, url: item.getURL(), total: 0, got: 0, state: "going" };
    downloads.unshift(rec);
    const push = () => win && win.webContents.send("download", rec);
    item.on("updated", () => { rec.total = item.getTotalBytes(); rec.got = item.getReceivedBytes(); push(); });
    item.once("done", (_ev, state) => { rec.state = state; rec.got = rec.total || rec.got; push(); });
    push();
  });
}
const pendingPerms = new Map();
const downloads = [];

// ---- the window ---------------------------------------------------------------------------------
let win = null;
const FIRST_URL = process.argv.find((a) => /^https?:\/\//i.test(a)) || "";

function createWindow() {
  nativeTheme.themeSource = store.settings.theme || "system";
  const dark = nativeTheme.shouldUseDarkColors;
  win = new BrowserWindow({
    width: 1360, height: 860, minWidth: 720, minHeight: 480,
    backgroundColor: dark ? "#161618" : "#ffffff",
    title: "Air",
    icon: path.join(__dirname, "build", "icon.png"),
    titleBarStyle: "hidden",
    titleBarOverlay: { color: dark ? "#2b2c30" : "#e8e9ed", symbolColor: dark ? "#f0f0f2" : "#1c1d21", height: 40 },
    show: false,
    webPreferences: {
      preload: path.join(__dirname, "preload.js"),
      contextIsolation: true, nodeIntegration: false, sandbox: true, webviewTag: true, spellcheck: true
    }
  });
  win.once("ready-to-show", () => win.show());
  win.loadFile(path.join(__dirname, "ui", "index.html"), { query: { first: FIRST_URL } });
  win.on("enter-full-screen", () => win.webContents.send("fullscreen", true));
  win.on("leave-full-screen", () => win.webContents.send("fullscreen", false));
  win.on("closed", () => { win = null; });
  win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: "deny" }; });
  win.webContents.on("will-navigate", (e) => e.preventDefault());
}

const SHORTCUTS = [
  [{ ctrl: true, key: "t" }, "new-tab"], [{ ctrl: true, key: "w" }, "close-tab"], [{ ctrl: true, shift: true, key: "t" }, "reopen"],
  [{ ctrl: true, shift: true, key: "n" }, "private"], [{ ctrl: true, key: "l" }, "focus-address"], [{ alt: true, key: "d" }, "focus-address"],
  [{ ctrl: true, key: "r" }, "reload"], [{ key: "F5" }, "reload"], [{ ctrl: true, key: "f" }, "find"], [{ ctrl: true, key: "d" }, "bookmark"],
  [{ ctrl: true, key: "h" }, "history"], [{ ctrl: true, key: "j" }, "downloads"], [{ ctrl: true, key: "=" }, "zoom-in"], [{ ctrl: true, key: "+" }, "zoom-in"],
  [{ ctrl: true, key: "-" }, "zoom-out"], [{ ctrl: true, key: "0" }, "zoom-reset"], [{ key: "F12" }, "devtools"], [{ key: "F11" }, "fullscreen"],
  [{ ctrl: true, key: "Tab" }, "next-tab"], [{ ctrl: true, shift: true, key: "Tab" }, "prev-tab"], [{ alt: true, key: "ArrowLeft" }, "back"],
  [{ alt: true, key: "ArrowRight" }, "forward"], [{ ctrl: true, key: "p" }, "print"], [{ key: "Escape" }, "escape"], [{ ctrl: true, key: "," }, "settings"]
];
function matchShortcut(input) {
  if (input.type !== "keyDown") return null;
  for (const [m, name] of SHORTCUTS) {
    if (!!m.ctrl !== !!(input.control || input.meta)) continue;
    if (!!m.shift !== !!input.shift) continue;
    if (!!m.alt !== !!input.alt) continue;
    if (m.key.toLowerCase() === String(input.key).toLowerCase()) return name;
  }
  if ((input.control || input.meta) && /^[1-9]$/.test(input.key)) return "tab:" + input.key;
  return null;
}

app.on("web-contents-created", (_e, contents) => {
  prepareSession(contents.session);
  if (contents.getType() !== "webview") return;
  contents.setWindowOpenHandler((d) => {
    // Cloudflare and captcha windows are always allowed; other pages open as a new tab.
    if (win) win.webContents.send("open-url", { url: d.url, disposition: d.disposition, from: contents.id });
    return { action: "deny" };
  });
  contents.on("before-input-event", (e, input) => {
    const name = matchShortcut(input);
    if (name && win) { e.preventDefault(); win.webContents.send("shortcut", name); }
  });
  contents.on("did-start-navigation", (_ev, url, _inPlace, isMainFrame) => {
    if (isMainFrame) { pageHostByContents.set(contents.id, hostOf(url)); blockedByContents.set(contents.id, 0); dirty.add(contents.id); }
  });
  contents.on("destroyed", () => { blockedByContents.delete(contents.id); pageHostByContents.delete(contents.id); });
});

setInterval(() => {
  if (!win || !dirty.size) return;
  const out = {};
  for (const id of dirty) out[id] = blockedByContents.get(id) || 0;
  dirty = new Set();
  win.webContents.send("blocked", out);
}, 800);

// ---- what the window may ask for -----------------------------------------------------------------
ipcMain.on("app:newtab-url", (e) => { e.returnValue = pathToFileURL(path.join(__dirname, "ui", "newtab.html")).href; });
ipcMain.handle("store:get", (_e, key) => (key ? store[key] : store));
ipcMain.handle("store:set", (_e, key, value) => {
  if (key === "sites") return false;
  if (!(key in DEFAULTS)) return false;
  store[key] = value;
  if (key === "settings") {
    nativeTheme.themeSource = store.settings.theme || "system";
    if (win) {
      const dark = nativeTheme.shouldUseDarkColors;
      try { win.setTitleBarOverlay({ color: dark ? "#2b2c30" : "#e8e9ed", symbolColor: dark ? "#f0f0f2" : "#1c1d21", height: 40 }); } catch (e) { /* not supported */ }
    }
  }
  save();
  return true;
});
ipcMain.handle("history:add", (_e, item) => {
  store.history = [item, ...store.history.filter((h) => h.url !== item.url)].slice(0, 3000);
  save();
});
ipcMain.handle("history:clear", () => { store.history = []; save(); });
ipcMain.handle("downloads:list", () => downloads);
ipcMain.handle("downloads:open", (_e, p) => shell.openPath(p));
ipcMain.handle("downloads:show", (_e, p) => shell.showItemInFolder(p));
ipcMain.handle("downloads:clear", () => { downloads.length = 0; });
ipcMain.handle("blocked:get", (_e, id) => blockedByContents.get(id) || 0);
ipcMain.handle("site:shred", async (_e, origin, partition) => {
  const ses = partition ? session.fromPartition(partition) : session.defaultSession;
  await ses.clearStorageData({ origin });
  await ses.clearCache();
  return true;
});
ipcMain.handle("sites:get", (_e, host) => store.sites[host] || {});
ipcMain.handle("sites:set", (_e, host, patch) => { siteSet(host, patch || {}); return store.sites[host] || {}; });
ipcMain.handle("sites:reset", (_e, host) => { delete store.sites[host]; save(); });
ipcMain.handle("perm:answer", (_e, id, allow, remember) => {
  const p = pendingPerms.get(id);
  if (!p) return;
  pendingPerms.delete(id);
  if (remember) { const patch = {}; for (const k of p.keys) patch[k] = allow ? 1 : 2; siteSet(p.host, patch); }
  try { p.cb(!!allow); } catch (e) { /* page went away */ }
});
ipcMain.handle("app:info", () => ({ version: app.getVersion(), electron: process.versions.electron, chrome: process.versions.chrome, platform: process.platform }));
ipcMain.handle("win:fullscreen", (_e, on) => { if (win) win.setFullScreen(!!on); });
ipcMain.handle("settings:apply", () => true);
ipcMain.handle("private:clear", async () => {
  const ses = session.fromPartition("air-private");
  await ses.clearStorageData();
  await ses.clearCache();
  await ses.clearAuthCache();
});

// ---- news: the same channels' own public feeds as Air for Android ---------------------------------------
const FEEDS = {
  bbc: ["BBC News", "https://feeds.bbci.co.uk/news/rss.xml"], aljazeera: ["Al Jazeera", "https://www.aljazeera.com/xml/rss/all.xml"],
  dw: ["DW", "https://rss.dw.com/rdf/rss-en-all"], guardian: ["The Guardian", "https://www.theguardian.com/world/rss"],
  npr: ["NPR", "https://feeds.npr.org/1001/rss.xml"], france24: ["France 24", "https://www.france24.com/en/rss"],
  sky: ["Sky News", "https://feeds.skynews.com/feeds/rss/world.xml"], cnn: ["CNN", "http://rss.cnn.com/rss/edition.rss"],
  arabnews: ["Arab News", "https://www.arabnews.com/rss.xml"], verge: ["The Verge", "https://www.theverge.com/rss/index.xml"],
  techcrunch: ["TechCrunch", "https://techcrunch.com/feed/"], ars: ["Ars Technica", "https://feeds.arstechnica.com/arstechnica/index"]
};
function unxml(t) {
  return String(t || "").replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1").replace(/<[^>]*>/g, "").replace(/&#x([0-9a-f]+);/gi, (_m, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_m, d) => String.fromCodePoint(+d)).replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&").replace(/\s+/g, " ").trim();
}
function parseFeed(xml, id) {
  const out = [];
  const blocks = xml.match(/<(item|entry)[\s>][\s\S]*?<\/\1>/gi) || [];
  for (const b of blocks) {
    const title = unxml((b.match(/<title[^>]*>([\s\S]*?)<\/title>/i) || [])[1]);
    let link = unxml((b.match(/<link[^>]*>([^<]+)<\/link>/i) || [])[1]);
    if (!link) link = (b.match(/<link[^>]*href=["']([^"']+)["']/i) || [])[1] || "";
    const date = Date.parse(unxml((b.match(/<(pubDate|updated|published|dc:date)[^>]*>([\s\S]*?)<\//i) || [])[2])) || 0;
    let image = (b.match(/<media:(?:content|thumbnail)[^>]*url=["']([^"']+)["']/i) || [])[1]
      || (b.match(/<enclosure[^>]*url=["']([^"']+)["'][^>]*type=["']image/i) || [])[1]
      || (b.match(/<img[^>]*src=["']([^"']+)["']/i) || [])[1] || "";
    if (image && (/pixel|1x1/i.test(image) || !/^https?:/i.test(image))) image = "";
    link = link.replace(/^http:/, "https:"); image = image.replace(/^http:/, "https:");
    if (title && /^https:/.test(link)) out.push({ title, link, time: date, image, source: FEEDS[id][0] });
  }
  return out;
}
let newsCache = { key: "", at: 0, items: [] };
ipcMain.handle("news:fetch", async (_e, ids, force) => {
  ids = (ids || []).filter((i) => FEEDS[i]);
  const key = ids.join(",");
  if (!force && newsCache.key === key && Date.now() - newsCache.at < 10 * 60 * 1000) return newsCache.items;
  const lists = await Promise.all(ids.map(async (id) => {
    try {
      const r = await net.fetch(FEEDS[id][1], { headers: { "User-Agent": "Air/1.0 (desktop news)" } });
      return parseFeed(await r.text(), id).slice(0, 8);
    } catch (e) { return []; }
  }));
  const merged = [];
  for (let i = 0; merged.length < 48 && lists.some((l) => i < l.length); i++) for (const l of lists) if (i < l.length) merged.push(l[i]);
  if (merged.length) newsCache = { key, at: Date.now(), items: merged };
  return merged.length ? merged : newsCache.items;
});
const esc = (t) => String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
ipcMain.handle("bm:export", async (_e, list) => {
  const r = await dialog.showSaveDialog(win, { defaultPath: path.join(app.getPath("documents"), "Air-bookmarks.html"), filters: [{ name: "Bookmarks", extensions: ["html"] }] });
  if (r.canceled || !r.filePath) return "";
  const now = Math.floor(Date.now() / 1000);
  const rows = list.map((b) => `        <DT><A HREF="${esc(b.url)}" ADD_DATE="${Math.floor((b.ts || Date.now()) / 1000)}">${esc(b.title || b.url)}</A>`).join("\n");
  fs.writeFileSync(r.filePath, `<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">\n<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n    <DT><H3 ADD_DATE="${now}" LAST_MODIFIED="${now}" PERSONAL_TOOLBAR_FOLDER="true">Air</H3>\n    <DL><p>\n${rows}\n    </DL><p>\n</DL><p>\n`);
  return r.filePath;
});
ipcMain.handle("bm:import", async () => {
  const r = await dialog.showOpenDialog(win, { properties: ["openFile"], filters: [{ name: "Bookmarks", extensions: ["html", "htm", "json"] }] });
  if (r.canceled || !r.filePaths[0]) return null;
  const text = fs.readFileSync(r.filePaths[0], "utf8");
  const out = [], seen = new Set();
  const re = /<a\s([^>]*)>([\s\S]*?)<\/a>/gi;
  let m;
  while ((m = re.exec(text))) {
    const h = /href\s*=\s*(?:"([^"]*)"|'([^']*)')/i.exec(m[1]);
    if (!h) continue;
    const url = unxml(h[1] || h[2]);
    if (!/^https?:\/\//i.test(url) || seen.has(url)) continue;
    seen.add(url);
    const secs = +((/add_date\s*=\s*"?(\d+)/i.exec(m[1]) || [])[1] || 0);
    out.push({ url, title: unxml(m[2]) || url, ts: secs ? secs * 1000 : Date.now() });
  }
  return out;
});
ipcMain.handle("page:pdf", async (_e, wcId) => {
  const wc = webContents.fromId(wcId);
  if (!wc) return "";
  const r = await dialog.showSaveDialog(win, { defaultPath: path.join(app.getPath("documents"), "page.pdf"), filters: [{ name: "PDF", extensions: ["pdf"] }] });
  if (r.canceled || !r.filePath) return "";
  fs.writeFileSync(r.filePath, await wc.printToPDF({ printBackground: true }));
  return r.filePath;
});
ipcMain.handle("page:png", async (_e, wcId) => {
  const wc = webContents.fromId(wcId);
  if (!wc) return "";
  const img = await wc.capturePage();
  const r = await dialog.showSaveDialog(win, { defaultPath: path.join(app.getPath("pictures"), "page.png"), filters: [{ name: "Image", extensions: ["png"] }] });
  if (r.canceled || !r.filePath) return "";
  fs.writeFileSync(r.filePath, img.toPNG());
  return r.filePath;
});
ipcMain.handle("page:thumb", async (_e, wcId) => {
  const wc = webContents.fromId(wcId);
  if (!wc) return "";
  try { const img = await wc.capturePage(); return img.resize({ width: 420 }).toDataURL(); } catch (e) { return ""; }
});
ipcMain.handle("bg:pick", async () => {
  const r = await dialog.showOpenDialog(win, { properties: ["openFile"], filters: [{ name: "Pictures", extensions: ["jpg", "jpeg", "png", "webp"] }] });
  if (r.canceled || !r.filePaths[0]) return "";
  const { nativeImage } = require("electron");
  const img = nativeImage.createFromPath(r.filePaths[0]);
  if (img.isEmpty()) return "";
  const s = img.getSize();
  return (s.width > 1920 ? img.resize({ width: 1920 }) : img).toJPEG(85) ? "data:image/jpeg;base64," + (s.width > 1920 ? img.resize({ width: 1920 }) : img).toJPEG(85).toString("base64") : "";
});

app.on("second-instance", (_e, argv) => {
  if (win) { if (win.isMinimized()) win.restore(); win.focus(); }
  const url = argv.find((a) => /^https?:\/\//i.test(a));
  if (url && win) win.webContents.send("open-url", { url, disposition: "foreground-tab" });
});
app.whenReady().then(() => {
  prepareSession(session.defaultSession);
  createWindow();
  if (process.env.AIR_TEST) require("./selftest.js")(() => win, app);
});
app.on("before-quit", saveNow);
app.on("window-all-closed", () => app.quit());
