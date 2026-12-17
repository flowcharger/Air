"use strict";
// Air for Windows: the window around the pages. Layout, icons, colours and behaviour follow Air for Android (MainActivity.kt).
const AIR = window.air;
const $ = (s, r = document) => r.querySelector(s);
const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const I = (n) => window.ICONS[n] || "";
for (const b of document.querySelectorAll("[data-i]")) b.innerHTML = I(b.dataset.i);

const ENGINES = {
  brave: ["Brave Search", "https://search.brave.com/search?q="], google: ["Google", "https://www.google.com/search?q="],
  duckduckgo: ["DuckDuckGo", "https://duckduckgo.com/?q="], bing: ["Bing", "https://www.bing.com/search?q="],
  ecosia: ["Ecosia", "https://www.ecosia.org/search?q="]
};
const NEWS = { bbc: "BBC News", aljazeera: "Al Jazeera", dw: "DW", guardian: "The Guardian", npr: "NPR", france24: "France 24", sky: "Sky News", cnn: "CNN", arabnews: "Arab News", verge: "The Verge", techcrunch: "TechCrunch", ars: "Ars Technica" };
const LANGS = [
  ["en", "English", "English"], ["ar", "العربية", "Arabic"], ["es", "Español", "Spanish"], ["fr", "Français", "French"],
  ["de", "Deutsch", "German"], ["pt-BR", "Português", "Portuguese"], ["ru", "Русский", "Russian"], ["tr", "Türkçe", "Turkish"],
  ["hi", "हिन्दी", "Hindi"], ["ur", "اردو", "Urdu"], ["fa", "فارسی", "Persian"], ["id", "Bahasa Indonesia", "Indonesian"],
  ["it", "Italiano", "Italian"], ["nl", "Nederlands", "Dutch"], ["ja", "日本語", "Japanese"], ["ko", "한국어", "Korean"],
  ["zh-CN", "简体中文", "Chinese"], ["bn", "বাংলা", "Bengali"], ["pl", "Polski", "Polish"], ["sw", "Kiswahili", "Swahili"]
];
const BGS = { plain: ["Plain", "", ""], gold: ["Gold", "#f6eed8", "#2a2518"], blush: ["Blush", "#f8e5ea", "#2a1d21"], sage: ["Sage", "#e3efe4", "#1b2520"], sky: ["Sky", "#e1e9fc", "#1a2033"] };
const GCOLORS = ["#5b8def", "#e5534b", "#3fb950", "#d29922", "#a371f7", "#db61a2", "#2bb3b3", "#8a8f98"];
const ZOOMS = [0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5];
const PERMS = [["loc", "Location", "pin", ["Ask", "Allow", "Block"]], ["cam", "Camera", "camera", ["Ask", "Allow", "Block"]], ["mic", "Microphone", "mic", ["Ask", "Allow", "Block"]], ["notif", "Notifications", "bell", ["Ask", "Allow", "Block"]], ["pop", "Pop-ups and redirects", "desktop", ["Default", "Allow", "Block"]]];
const PERMNAMES = { loc: "your location", cam: "your camera", mic: "your microphone", notif: "to send notifications" };

let S = {}, bookmarks = [], groups = [], history = [];
let tabs = [], activeId = 0, nextId = 1, priv = false;
const closed = [];
const permQueue = [];
let popReload = null, popCtx = {}, sugItems = [], sugSel = -1, saveT = 0, sheetKind = "", sheetPage = "";
let news = { items: [], at: 0, filter: "", loading: false };

const el = { tabs: $("#tabs"), pages: $("#pages"), address: $("#address"), pop: $("#pop"), sheet: $("#sheet"), suggest: $("#suggest"), find: $("#find"), toast: $("#toast"), home: $("#home-view"), ov: $("#overview") };
const active = () => tabs.find((t) => t.id === activeId);
const visible = () => tabs.filter((t) => t.priv === priv);
const hostOf = (u) => { try { return new URL(u).hostname.replace(/^www\./, ""); } catch (e) { return ""; } };
const originOf = (u) => { try { const o = new URL(u); return /^https?:$/.test(o.protocol) ? o.origin : ""; } catch (e) { return ""; } };
const isWeb = (u) => /^https?:/i.test(u || "");
const gOf = (id) => groups.find((g) => g.id === id);
const dark = () => matchMedia("(prefers-color-scheme: dark)").matches;
const label = (t) => t.title || hostOf(t.url) || (t.home ? "New tab" : "Loading");
const pretty = (u) => (u || "").replace(/^https:\/\//, "").replace(/^([^/]+)\/$/, "$1");
const tileColor = (host) => { let h = 0; for (const c of host) h = (h * 31 + c.charCodeAt(0)) | 0; const hue = Math.abs(h) % 360; return `hsl(${hue} ${dark() ? 38 : 48}% ${dark() ? 42 : 60}%)`; };

let toastT = 0;
function toast(msg) { el.toast.textContent = msg; el.toast.hidden = false; clearTimeout(toastT); toastT = setTimeout(() => { el.toast.hidden = true; }, 2600); }
const saveSettings = () => AIR.invoke("store:set", "settings", S);
const saveGroups = () => AIR.invoke("store:set", "groups", groups);
const saveBookmarks = () => AIR.invoke("store:set", "bookmarks", bookmarks);

// ---- addresses ----------------------------------------------------------------------------------------------
const engineUrl = () => (ENGINES[S.engine] || ENGINES.brave)[1];
function norm(input) {
  const q = input.trim();
  if (!q) return "";
  if (/^(https?|file|about|view-source):/i.test(q)) return q;
  if (/^localhost(:\d+)?(\/|$)/i.test(q) || /^\d{1,3}(\.\d{1,3}){3}(:\d+)?(\/|$)/.test(q)) return "http://" + q;
  if (!/\s/.test(q) && /^[^\s/]+\.[a-z]{2,}(:\d+)?([/?#]|$)/i.test(q)) return (S.https === false ? "http://" : "https://") + q;
  return engineUrl() + encodeURIComponent(q);
}

// ---- tabs -----------------------------------------------------------------------------------------------------
function makeWebview(t, url) {
  const wv = document.createElement("webview");
  wv.setAttribute("allowpopups", "");
  if (t.priv) wv.setAttribute("partition", "air-private");
  wv.setAttribute("src", url);
  wv.className = "hidden";
  const on = (ev, fn) => wv.addEventListener(ev, fn);
  on("dom-ready", () => { t.ready = true; try { t.wc = wv.getWebContentsId(); if (t.zoom !== 1) wv.setZoomFactor(t.zoom); } catch (e) { /* closed */ } navState(t); });
  on("did-start-loading", () => { t.loading = true; renderTabs(); if (t.id === activeId) progress(true); });
  on("did-stop-loading", () => { t.loading = false; navState(t); renderTabs(); if (t.id === activeId) progress(false); });
  on("did-navigate", (e) => {
    if (e.url.startsWith("data:text/html") && t.err) return;
    t.err = false; t.url = e.url; t.blocked = 0; t.fav = ""; navState(t);
    if (!t.priv && isWeb(e.url)) { const h = { url: e.url, title: t.title || e.url, ts: Date.now() }; history = [h, ...history.filter((x) => x.url !== h.url)].slice(0, 3000); AIR.invoke("history:add", h); }
    if (t.id === activeId) syncChrome();
    queueSave();
  });
  on("did-navigate-in-page", (e) => { if (e.isMainFrame) { t.url = e.url; navState(t); if (t.id === activeId) syncChrome(); queueSave(); } });
  on("page-title-updated", (e) => {
    t.title = e.title; renderTabs();
    if (!t.priv && isWeb(t.url)) { const h = history.find((x) => x.url === t.url); if (h) { h.title = e.title; AIR.invoke("history:add", h); } }
    queueSave();
  });
  on("page-favicon-updated", (e) => { t.fav = (e.favicons || [])[0] || ""; renderTabs(); });
  on("audio-state-changed", (e) => { t.audible = e.audible; renderTabs(); });
  on("found-in-page", (e) => { if (t.id === activeId && e.result) $("#findcount").textContent = e.result.matches ? `${e.result.activeMatchOrdinal}/${e.result.matches}` : "0/0"; });
  on("did-fail-load", (e) => {
    if (!e.isMainFrame || e.errorCode === -3 || e.errorCode === -27) return;
    t.err = true; t.url = e.validatedURL || t.url;
    const bg = dark() ? "#101012" : "#fff", fg = dark() ? "#f0f0f2" : "#1c1d21", mu = dark() ? "#a0a1a8" : "#5e606b";
    const page = `<meta charset=utf-8><body style="font:15px Segoe UI,system-ui;background:${bg};color:${fg};display:grid;place-items:center;height:100vh;margin:0"><div style="max-width:520px;padding:24px"><h1 style="font-size:26px;margin:0 0 8px">This page can't be reached</h1><p style="color:${mu};margin:0 0 6px">${esc(hostOf(t.url) || t.url)}</p><p style="color:${mu};margin:0 0 20px">${esc(e.errorDescription || "")}</p><a href="${esc(t.url)}" style="color:#6c71f5">Try again</a></div></body>`;
    try { Promise.resolve(wv.loadURL("data:text/html;charset=utf-8," + encodeURIComponent(page))).catch(() => {}); } catch (er) { /* gone */ }
    if (t.id === activeId) syncChrome();
  });
  on("context-menu", (e) => pageMenu(t, wv, e.params));
  on("focus", () => closeOverlays());
  on("enter-html-full-screen", () => document.body.classList.add("fs"));
  on("leave-html-full-screen", () => document.body.classList.remove("fs"));
  el.pages.appendChild(wv);
  t.wv = wv; t.ready = false; t.home = false;
  return wv;
}
function navState(t) {
  if (!t.wv || !t.ready) return;
  try { t.back = t.wv.canGoBack(); t.fwd = t.wv.canGoForward(); } catch (e) { /* not attached */ }
  if (t.id === activeId) syncChrome();
}
function mk(o) { return { id: nextId++, url: "", title: "", fav: "", thumb: "", loading: false, priv: priv, group: null, zoom: 1, back: false, fwd: false, blocked: 0, audible: false, ready: false, wc: 0, wv: null, home: true, ...o }; }
function newTab(url, o = {}) {
  const t = mk({ priv: o.priv != null ? o.priv : priv, group: o.group || null, url: url || "", home: !url });
  const at = o.after ? tabs.indexOf(o.after) : -1;
  if (at >= 0) tabs.splice(at + 1, 0, t); else tabs.push(t);
  if (o.activate !== false) activate(t.id); else { if (url) makeWebview(t, url); renderTabs(); }
  return t;
}
async function thumbOf(t) {
  if (!t || !t.wv || !t.ready || !t.wc || t.home) return;
  try { const d = await Promise.race([AIR.invoke("page:thumb", t.wc), new Promise((r) => setTimeout(() => r(""), 350))]); if (d) t.thumb = d; } catch (e) { /* ignore */ }
}
async function activate(id) {
  const t = tabs.find((x) => x.id === id);
  if (!t) return;
  const prev = active();
  if (prev && prev !== t) await thumbOf(prev);
  if (t.priv !== priv) setMode(t.priv, true);
  activeId = id;
  if (!t.home && !t.wv) makeWebview(t, t.url);
  for (const x of tabs) if (x.wv) x.wv.classList.toggle("hidden", x !== t || t.home);
  closeFind(); closeOverlays(true); hideOverview(true);
  renderTabs(); syncChrome(); showHome(); queueSave();
  if (t.home) setTimeout(() => { if (activeId === t.id && el.sheet.hidden && el.ov.hidden) el.address.focus(); }, 40);
  else try { t.wv.focus(); } catch (e) { /* ignore */ }
}
function closeTab(id, silent) {
  const i = tabs.findIndex((x) => x.id === id);
  if (i < 0) return;
  const t = tabs[i];
  if (!t.priv && !t.home) closed.unshift({ url: t.url, title: t.title, group: t.group });
  if (closed.length > 25) closed.pop();
  const vi = visible().indexOf(t);
  tabs.splice(i, 1);
  if (t.wv) t.wv.remove();
  if (id !== activeId) { renderTabs(); renderGroupBoxes(); queueSave(); return; }
  const rest = visible();
  if (silent) { activeId = rest.length ? rest[Math.min(vi, rest.length - 1)].id : 0; if (!rest.length && t.priv) { setMode(false, true); AIR.invoke("private:clear"); } renderTabs(); renderGroupBoxes(); queueSave(); return; }
  if (rest.length) { activate((rest[Math.min(vi, rest.length - 1)]).id); return; }
  if (t.priv) { setMode(false, true); AIR.invoke("private:clear"); const n = visible(); if (n.length) { activate(n[n.length - 1].id); return; } }
  activeId = 0; renderTabs(); renderGroupBoxes();
  if (!silent) newTab("");
}
function setMode(p, quiet) {
  if (priv === p) return;
  priv = p;
  document.body.classList.toggle("priv", p);
  $("#eye").classList.toggle("on", p);
  $("#eye").innerHTML = I(p ? "eye_off" : "eye");
  $("#eye").title = p ? "Leave InPrivate (Ctrl+Shift+N)" : "Go InPrivate (Ctrl+Shift+N)";
  if (quiet) return;
  const v = visible();
  if (v.length) activate(v[v.length - 1].id); else newTab("", { priv: p });
}
function go(url) {
  let t = active();
  if (!t) t = newTab("");
  t.url = url; t.title = ""; t.home = false;
  if (t.wv && t.ready) { try { Promise.resolve(t.wv.loadURL(url)).catch(() => {}); } catch (e) { t.wv.setAttribute("src", url); } }
  else if (t.wv) t.wv.setAttribute("src", url);
  else makeWebview(t, url);
  t.wv.classList.remove("hidden");
  showHome(); syncChrome(); renderTabs();
}
function goHome(t) { t = t || active(); if (!t) return; t.home = true; if (t.wv) t.wv.classList.add("hidden"); showHome(); syncChrome(); renderTabs(); el.address.focus(); }
function queueSave() {
  clearTimeout(saveT);
  saveT = setTimeout(() => {
    if (!S.restore) return;
    const keep = tabs.filter((t) => !t.priv);
    const idx = keep.findIndex((t) => t.id === activeId);
    AIR.invoke("store:set", "session", { tabs: keep.map((t) => ({ url: t.home ? "" : t.url, title: t.title, group: t.group })), active: Math.max(0, idx) });
  }, 700);
}
function progress(on) {
  const p = $("#progress");
  if (on) { p.classList.remove("on", "done"); void p.offsetWidth; p.classList.add("on"); }
  else { p.classList.add("done"); setTimeout(() => { if (!(active() || {}).loading) p.classList.remove("on", "done"); }, 450); }
}

// ---- tab strip ----------------------------------------------------------------------------------------------
function renderTabs() {
  let h = "", prev = null;
  for (const t of visible()) {
    const g = t.group ? gOf(t.group) : null;
    if (g && prev !== g.id) h += `<div class="gchip" data-g="${g.id}" style="background:${g.color}" title="${esc(g.name)}">${esc(g.name)}</div>`;
    prev = g ? g.id : null;
    if (g && g.collapsed && t.id !== activeId) continue;
    const mark = t.priv ? "P" : t.fav ? `<img src="${esc(t.fav)}" alt="">` : I("logo");
    h += `<div class="tab${t.id === activeId ? " active" : ""}${g ? " grouped" : ""}${t.loading ? " loading" : ""}" data-id="${t.id}" draggable="true"${g ? ` style="--g:${g.color}"` : ""}><span class="mark">${mark}</span><span class="title">${esc(label(t))}</span>${t.audible ? `<span class="snd">${I("volume")}</span>` : ""}<button class="x" title="Close tab">${I("close")}</button></div>`;
  }
  el.tabs.innerHTML = h;
  $("#counter").textContent = visible().length;
}
el.tabs.addEventListener("click", (e) => {
  const chip = e.target.closest(".gchip");
  if (chip) { const g = gOf(chip.dataset.g); if (g) { g.collapsed = !g.collapsed; saveGroups(); renderTabs(); } return; }
  const tab = e.target.closest(".tab");
  if (!tab) return;
  if (e.target.closest(".x")) closeTab(+tab.dataset.id); else activate(+tab.dataset.id);
});
el.tabs.addEventListener("auxclick", (e) => { const tab = e.target.closest(".tab"); if (tab && e.button === 1) { e.preventDefault(); closeTab(+tab.dataset.id); } });
el.tabs.addEventListener("contextmenu", (e) => {
  e.preventDefault();
  const chip = e.target.closest(".gchip"), tab = e.target.closest(".tab");
  if (chip) return groupEditor(chip.dataset.g, e.clientX, e.clientY);
  if (tab) tabMenu(+tab.dataset.id, e.clientX, e.clientY);
});
let dragId = 0;
el.tabs.addEventListener("dragstart", (e) => { const tab = e.target.closest(".tab"); if (tab) { dragId = +tab.dataset.id; e.dataTransfer.effectAllowed = "move"; } });
el.tabs.addEventListener("dragover", (e) => { if (dragId && e.target.closest(".tab")) e.preventDefault(); });
el.tabs.addEventListener("drop", (e) => {
  const over = e.target.closest(".tab");
  if (!over || !dragId) return;
  e.preventDefault();
  const a = tabs.find((t) => t.id === dragId), b = tabs.find((t) => t.id === +over.dataset.id);
  dragId = 0;
  if (!a || !b || a === b || a.priv !== b.priv) return;
  tabs.splice(tabs.indexOf(a), 1); tabs.splice(tabs.indexOf(b), 0, a);
  a.group = b.group;
  renderTabs(); renderGroupBoxes(); queueSave();
});
$("#plus").onclick = () => newTab("");
$("#eye").onclick = () => setMode(!priv);
$("#counter").onclick = () => showOverview();

// ---- tab groups ----------------------------------------------------------------------------------------------------
function newGroup(tabId) {
  if (groups.length >= 8) return toast("That's a lot of groups. Delete one first.");
  const used = new Set(groups.map((g) => g.color));
  const g = { id: "g" + Date.now().toString(36), name: "Group " + (groups.length + 1), color: GCOLORS.find((c) => !used.has(c)) || GCOLORS[0], collapsed: false };
  groups.push(g); saveGroups();
  if (tabId) assign(tabId, g.id);
  renderGroupBoxes(); renderTabs();
  return g;
}
function assign(tabId, gid) {
  const t = tabs.find((x) => x.id === tabId);
  if (!t || t.priv) return;
  t.group = gid || null;
  if (gid) {
    tabs.splice(tabs.indexOf(t), 1);
    let last = -1;
    tabs.forEach((x, i) => { if (x.group === gid) last = i; });
    tabs.splice(last >= 0 ? last + 1 : tabs.length, 0, t);
  }
  renderTabs(); renderGroupBoxes(); queueSave();
}
function pruneGroups() { const used = new Set(tabs.map((t) => t.group)); const n = groups.length; groups = groups.filter((g) => used.has(g.id)); if (groups.length !== n) saveGroups(); }
function renderGroupBoxes() {
  // Four small boxes, one per tab group in this mode; an empty box starts a new group from the open tab.
  const shown = groups.filter((g) => visible().some((t) => t.group === g.id)).slice(0, 4);
  let h = "";
  for (let i = 0; i < 4; i++) {
    const g = shown[i];
    if (g) { const n = visible().filter((t) => t.group === g.id).length; h += `<div class="gbox" data-g="${g.id}" style="background:${g.color}" title="${esc(g.name)} · ${n} tab${n === 1 ? "" : "s"}. Right-click to edit">${esc((g.name.trim()[0] || "G").toUpperCase())}</div>`; }
    else h += '<div class="gbox blank" data-new="1" title="New group from this tab">+</div>';
  }
  $("#groupboxes").innerHTML = h;
}
$("#groupboxes").addEventListener("click", (e) => {
  const b = e.target.closest(".gbox");
  if (!b) return;
  if (b.dataset.new) { const t = active(); if (!t || t.priv) return toast("Open a normal tab to start a group"); newGroup(t.id); return; }
  const first = tabs.find((t) => t.group === b.dataset.g && t.priv === priv);
  if (first) activate(first.id);
});
$("#groupboxes").addEventListener("contextmenu", (e) => { e.preventDefault(); const b = e.target.closest(".gbox"); if (b && b.dataset.g) groupEditor(b.dataset.g, e.clientX, e.clientY); });
function groupEditor(gid, x, y) {
  const g = gOf(gid);
  if (!g) return;
  const sw = GCOLORS.map((c) => `<div data-act="g-color" data-c="${c}" style="width:24px;height:24px;border-radius:50%;background:${c};cursor:pointer;${c === g.color ? "outline:2px solid var(--ink);outline-offset:2px" : ""}"></div>`).join("");
  showPop(`<div style="padding:8px"><input id="gname" value="${esc(g.name)}" maxlength="24" style="width:100%;height:38px;border-radius:19px;border:1px solid var(--line);background:var(--field);padding:0 14px;outline:0"><div style="display:flex;gap:10px;margin:14px 4px;flex-wrap:wrap">${sw}</div></div>
    ${item("g-ungroup", "close", "Ungroup tabs")}${item("g-closetabs", "trash", "Close group tabs")}${item("g-delete", "trash", "Delete group")}`, x, y, { gid });
  const inp = $("#gname");
  inp.oninput = () => { g.name = inp.value.trim() || "Group"; saveGroups(); renderTabs(); renderGroupBoxes(); };
  inp.onkeydown = (e) => { if (e.key === "Enter") closePop(); };
}

// ---- toolbar -----------------------------------------------------------------------------------------------------------
function syncChrome() {
  const t = active();
  if (!t) return;
  $("#back").disabled = t.home ? true : !t.back; $("#fwd").disabled = t.home ? true : !t.fwd;
  if (document.activeElement !== el.address) el.address.value = t.home ? "" : pretty(t.url);
  const saved = bookmarks.some((b) => b.url === t.url);
  const star = $("#star");
  star.classList.toggle("on", saved); star.classList.toggle("off", t.priv || t.home || !isWeb(t.url));
  star.innerHTML = I(saved ? "bookmark_fill" : "bookmark");
  const zb = $("#zoombtn"); zb.hidden = t.zoom === 1; zb.title = "Zoom " + Math.round(t.zoom * 100) + "%";
  const bc = $("#blockcount"); bc.textContent = t.blocked > 99 ? "99+" : t.blocked; bc.classList.toggle("on", !!t.blocked && !t.home);
  $("#site").style.color = !t.home && isWeb(t.url) && !/^https:/i.test(t.url) ? "var(--danger)" : "";
  $("#reload").innerHTML = I(t.loading ? "stop" : "reload"); $("#reload").title = t.loading ? "Stop" : "Reload (Ctrl+R)";
  $("#counter").textContent = visible().length;
  document.title = t.home ? "Air" : label(t) + " - Air";
}
AIR.on("blocked", (m) => { for (const t of tabs) if (t.wc && m[t.wc] != null) t.blocked = m[t.wc]; const a = active(); if (a) { const bc = $("#blockcount"); bc.textContent = a.blocked > 99 ? "99+" : a.blocked; bc.classList.toggle("on", !!a.blocked && !a.home); } });
$("#back").onclick = () => { const t = active(); if (t && t.wv) t.wv.goBack(); };
$("#fwd").onclick = () => { const t = active(); if (t && t.wv) t.wv.goForward(); };
$("#reload").onclick = () => { const t = active(); if (!t || !t.wv || t.home) return; if (t.loading) t.wv.stop(); else t.wv.reload(); };
$("#home").onclick = () => goHome();
$("#zoombtn").onclick = () => { const t = active(); if (t) { setZoom(t, 1); toast("Zoom reset"); } };
$("#star").onclick = () => toggleBookmark();
function toggleBookmark() {
  const t = active();
  if (!t || t.priv || t.home || !isWeb(t.url)) return toast("Open a page to bookmark");
  const i = bookmarks.findIndex((b) => b.url === t.url);
  if (i >= 0) { bookmarks.splice(i, 1); toast("Bookmark removed"); } else { bookmarks.unshift({ url: t.url, title: t.title || hostOf(t.url), ts: Date.now() }); toast("Bookmarked"); }
  saveBookmarks(); syncChrome(); renderBookmarks(); if (!el.home.hidden) renderHome();
}
function setZoom(t, z) { z = Math.max(0.25, Math.min(5, z)); t.zoom = z; if (t.wv && t.ready) { try { t.wv.setZoomFactor(z); } catch (e) { /* ignore */ } } syncChrome(); }
function stepZoom(t, d) { let i = ZOOMS.findIndex((z) => z >= t.zoom - 0.001); if (i < 0) i = ZOOMS.length - 1; setZoom(t, ZOOMS[Math.max(0, Math.min(ZOOMS.length - 1, i + d))]); }

// ---- bookmarks bar ----------------------------------------------------------------------------------------------------
function renderBookmarks() {
  const box = $("#bms");
  if (!bookmarks.length) { box.innerHTML = '<span class="hint">Pages you bookmark show up here</span>'; return; }
  box.innerHTML = bookmarks.map((b, i) => `<div class="bm" data-i="${i}" title="${esc(b.url)}"><span class="fav" style="background:${tileColor(hostOf(b.url))}">${esc((hostOf(b.url)[0] || "·").toUpperCase())}</span><span class="t">${esc(b.title)}</span></div>`).join("");
}
$("#bms").addEventListener("click", (e) => { const b = e.target.closest(".bm"); if (b) go(bookmarks[+b.dataset.i].url); });
$("#bms").addEventListener("auxclick", (e) => { const b = e.target.closest(".bm"); if (b && e.button === 1) newTab(bookmarks[+b.dataset.i].url, { activate: false }); });
$("#bms").addEventListener("contextmenu", (e) => {
  e.preventDefault();
  const b = e.target.closest(".bm");
  if (b) showPop(`${item("bm-open", "newtab", "Open in new tab", "", ` data-i="${b.dataset.i}"`)}${item("bm-del", "trash", "Remove bookmark", "", ` data-i="${b.dataset.i}"`)}`, e.clientX, e.clientY);
});

// ---- address bar and suggestions ----------------------------------------------------------------------------------------------
el.address.addEventListener("focus", () => { const t = active(); if (t) el.address.value = t.home ? "" : t.url; setTimeout(() => el.address.select(), 0); });
el.address.addEventListener("blur", () => { setTimeout(() => { hideSuggest(); syncChrome(); }, 120); });
el.address.addEventListener("input", () => showSuggest(el.address.value));
el.address.addEventListener("keydown", (e) => {
  if (e.key === "ArrowDown" || e.key === "ArrowUp") { if (!sugItems.length) return; e.preventDefault(); sugSel = (sugSel + (e.key === "ArrowDown" ? 1 : -1) + sugItems.length) % sugItems.length; paintSuggest(); }
  else if (e.key === "Enter") { e.preventDefault(); chooseSuggest(sugSel >= 0 ? sugItems[sugSel] : null, el.address.value); }
  else if (e.key === "Escape") { hideSuggest(); el.address.blur(); }
});
function chooseSuggest(s, typed) {
  hideSuggest();
  if (s && s.tab) return activate(s.tab);
  const url = s && s.url ? s.url : norm(typed);
  el.address.blur();
  if (url) go(url);
}
function showSuggest(q) {
  q = q.trim();
  if (!q) return hideSuggest();
  const lq = q.toLowerCase();
  const items = [{ k: /^[^\s/]+\.[a-z]{2,}/i.test(q) || /^https?:/i.test(q) ? "Go" : "Search", t: q, url: norm(q) }];
  const seen = new Set();
  for (const t of visible()) if (!t.home && ((t.title || "").toLowerCase().includes(lq) || t.url.toLowerCase().includes(lq)) && items.length < 8) { items.push({ k: "Tab", t: t.title || t.url, u: pretty(t.url), tab: t.id }); seen.add(t.url); }
  for (const b of bookmarks) if (items.length < 8 && !seen.has(b.url) && (b.title.toLowerCase().includes(lq) || b.url.toLowerCase().includes(lq))) { items.push({ k: "Bookmark", t: b.title, u: pretty(b.url), url: b.url }); seen.add(b.url); }
  if (!priv) for (const h of history) { if (items.length >= 8) break; if (!seen.has(h.url) && ((h.title || "").toLowerCase().includes(lq) || h.url.toLowerCase().includes(lq))) { items.push({ k: "History", t: h.title || h.url, u: pretty(h.url), url: h.url }); seen.add(h.url); } }
  sugItems = items; sugSel = 0; paintSuggest();
}
function paintSuggest() {
  const r = $("#omni").getBoundingClientRect(), s = el.suggest;
  s.style.left = r.left + "px"; s.style.top = r.bottom + 6 + "px"; s.style.width = r.width + "px";
  s.innerHTML = sugItems.map((x, i) => `<div class="sg${i === sugSel ? " sel" : ""}" data-i="${i}"><span class="k">${x.k === "Tab" ? "Switch to" : x.k}</span><span class="t">${esc(x.t)}</span>${x.u ? `<span class="u">${esc(x.u)}</span>` : ""}</div>`).join("");
  s.hidden = false;
}
function hideSuggest() { el.suggest.hidden = true; sugItems = []; sugSel = -1; }
el.suggest.addEventListener("mousedown", (e) => { e.preventDefault(); const r = e.target.closest(".sg"); if (r) chooseSuggest(sugItems[+r.dataset.i], el.address.value); });

// ---- popovers --------------------------------------------------------------------------------------------------------------------------
function item(act, icon, text, sc, extra) { return `<button class="item" data-act="${act}"${extra || ""}>${I(icon)}<span>${esc(text)}</span></button>`; }
function showPop(html, x, y, ctx, wide) {
  closePop(true);
  popCtx = ctx || {};
  const p = el.pop;
  p.className = wide ? "wide" : "";
  p.innerHTML = html; p.hidden = false;
  p.style.left = "0px"; p.style.top = "0px";
  const w = p.offsetWidth, h = p.offsetHeight;
  p.style.left = Math.max(8, Math.min(x, innerWidth - w - 8)) + "px";
  p.style.top = Math.max(8, Math.min(y, innerHeight - h - 8)) + "px";
}
function closePop(quiet) {
  if (el.pop.hidden) return;
  el.pop.hidden = true; el.pop.innerHTML = "";
  if (!quiet && popReload) { const t = popReload; popReload = null; if (t.wv && !t.home) t.wv.reload(); }
}
function closeOverlays(keepFind) { closePop(); hideSuggest(); if (!keepFind) closeFind(); }
document.addEventListener("mousedown", (e) => { if (!el.pop.hidden && !el.pop.contains(e.target) && !e.target.closest("#menu,#site")) closePop(); });
window.addEventListener("blur", () => closePop());
el.pop.addEventListener("click", (e) => {
  const b = e.target.closest("[data-act]");
  if (!b) return;
  const f = ACT[b.dataset.act];
  if (!f) return;
  if (f(b.dataset, b) !== true) closePop();
});
function anchorRight(btn, html, ctx, wide) {
  const r = btn.getBoundingClientRect();
  showPop(html, r.right - (wide ? 360 : 330), r.bottom + 8, ctx, wide);
}
function menuHtml() {
  const t = active(), here = t && !t.home && isWeb(t.url);
  const saved = t && bookmarks.some((b) => b.url === t.url);
  return `<div class="tiles"><button class="tile" data-act="newtab">${I("newtab")}New tab</button><button class="tile" data-act="private">${I("eye_off")}Private</button><button class="tile" data-act="bookmarks">${I("bookmark")}Bookmarks</button><button class="tile" data-act="history">${I("history")}History</button></div>
    ${item("grp", "group", t && t.group ? "Tab group..." : "Add tab to group...")}${item("t-dup2", "copy", "Duplicate tab")}${item("t-others2", "close", "Close other tabs")}
    <div class="sep"></div>${item("downloads", "download", "Downloads")}${item("recent", "recent", "Recent tabs")}${item("cleardata", "trash", "Clear browsing data")}${closed.length ? item("reopen", "newtab", "Reopen closed tab") : ""}
    <div class="sep"></div>${item("bm", saved ? "bookmark_fill" : "bookmark", saved ? "Remove bookmark" : "Bookmark page")}${item("shot", "camera", "Save screenshot")}${item("pdf", "file", "Save as PDF")}${here ? item("translate", "globe", "Translate page") : ""}${item("find", "search", "Find in page")}${item("copylink", "copy", "Copy link")}${item("devtools", "code", "Developer tools")}${item("fullscreen", "desktop", "Full screen")}
    <div class="zoomrow">${I("zoom")}<span class="lbl">Zoom</span><button data-act="zoomout">−</button><span class="pct" id="zpct">${Math.round((t ? t.zoom : 1) * 100)}%</span><button data-act="zoomin">+</button></div>
    <div class="sep"></div>${item("settings", "tune", "Settings")}`;
}
$("#menu").onclick = () => { if (!el.pop.hidden && popCtx.menu) return closePop(); anchorRight($("#menu"), menuHtml(), { menu: 1 }); };

// ---- the gear panel: site settings, like Air for Android -----------------------------------------------------------------------------
const sp = { view: "main", host: "", origin: "", cfg: {}, tab: null };
$("#site").onclick = async () => {
  if (!el.pop.hidden && popCtx.site) return closePop();
  const t = active();
  if (!t) return;
  sp.tab = t; sp.view = "main"; sp.host = t.home ? "" : hostOf(t.url); sp.origin = originOf(t.url);
  sp.cfg = sp.host ? await AIR.invoke("sites:get", sp.host) : {};
  anchorRight($("#site"), spHtml(), { site: 1 }, true);
};
const permWord = (k, v) => (PERMS.find((p) => p[0] === k)[3][v || 0]);
function spHtml() {
  const t = sp.tab, host = sp.host, c = sp.cfg;
  if (!host || !isWeb(t.url)) return `<div class="sphead"><div class="badge">A</div><div class="tt"><div class="host">Air</div><div class="st">${I("lock")}Start page</div></div></div><div class="note">Open a web page to see its settings and permissions here.</div>`;
  if (sp.view === "perms") {
    return `<div class="sphead"><button class="ib" data-act="sp-main">${I("back")}</button><div class="tt"><div class="host">Permissions</div></div></div>
      ${PERMS.map(([k, name, icon]) => `<div class="prow" data-act="sp-perm" data-k="${k}">${I(icon)}<div class="l"><b>${name}</b><span>${permWord(k, c[k])}${!c[k] ? " (default)" : ""}</span></div><div class="go">${I("back")}</div></div>`).join("")}
      <div class="note">Your choice is remembered for this site only. The page reloads when you close this panel so a change takes effect.</div>`;
  }
  if (sp.view.startsWith("perm:")) {
    const k = sp.view.slice(5), p = PERMS.find((x) => x[0] === k), cur = c[k] || 0;
    const names = k === "pop" ? ["Follow my Settings", "Allow", "Block"] : ["Ask every time", "Allow", "Block"];
    return `<div class="sphead"><button class="ib" data-act="sp-perms">${I("back")}</button><div class="tt"><div class="host">${p[1]}</div></div></div>
      ${names.map((n, i) => `<div class="opt" data-act="sp-set" data-k="${k}" data-v="${i}">${n}${cur === i ? `<span class="ck">${I("check")}</span>` : ""}</div>`).join("")}
      <div class="note">${k === "pop" ? "Block stops this site opening new windows and redirecting you to other sites." : "Ask means the site has to ask you each time."}</div>`;
  }
  const on = c.ads !== false && S.adBlock, secure = /^https:/i.test(t.url);
  const summary = PERMS.filter(([k]) => c[k]).map(([k, n]) => n.split(" ")[0] + " " + permWord(k, c[k]).toLowerCase()).join("  ·  ") || "Location, camera, microphone, notifications and more";
  return `<div class="sphead"><div class="badge">${esc((host[0] || "A").toUpperCase())}</div><div class="tt"><div class="host">${esc(host)}</div><div class="st" style="color:${secure ? "" : "var(--danger)"}">${I("lock")}${secure ? "Secure connection" : "Not secure"}</div></div><button class="ib" data-act="close">${I("close")}</button></div>
    <div class="prow card" data-act="sp-ads">${I("shield")}<div class="l"><b>Air Block</b><span>${on ? (t.blocked || 0) + " ads and trackers blocked on this page" : "Off for this site"}</span></div><div class="sw${on ? " on" : ""}"></div></div>
    <div class="sep"></div><div class="prow" data-act="sp-js">${I("code")}<div class="l"><b>JavaScript</b><span>${c.js === false ? "Blocked on this site" : "Allowed"}</span></div><div class="sw${c.js === false ? "" : " on"}"></div></div>
    <div class="sep"></div><div class="prow" data-act="sp-perms">${I("tune")}<div class="l"><b>Permissions</b><span>${esc(summary)}</span></div><div class="go">${I("back")}</div></div>
    <div class="sep"></div><div class="prow" data-act="shred">${I("trash")}<div class="l"><b>Shred site data</b><span>Cookies, storage and cache for this site</span></div></div>
    <div class="sep"></div><div class="foot">${Object.keys(c).length ? '<span class="lnk" data-act="sp-reset">Reset for this site</span>' : ""}<span class="lnk" data-act="sp-privacy">Privacy settings</span></div>`;
}
function spRedraw() { const r = el.pop.getBoundingClientRect(); const keep = popCtx; el.pop.innerHTML = spHtml(); popCtx = keep; const w = el.pop.offsetWidth; el.pop.style.left = Math.max(8, Math.min(r.left, innerWidth - w - 8)) + "px"; }
async function spSet(patch) { sp.cfg = await AIR.invoke("sites:set", sp.host, patch); popReload = sp.tab; }

// ---- page context menu ---------------------------------------------------------------------------------------------------------------------
function pageMenu(t, wv, p) {
  const r = wv.getBoundingClientRect();
  let h = "";
  if (p.linkURL) h += item("c-link", "newtab", "Open link in new tab", "", ` data-u="${esc(p.linkURL)}"`) + item("c-copy", "copy", "Copy link address", "", ` data-u="${esc(p.linkURL)}"`);
  if (p.mediaType === "image" && p.srcURL) h += item("c-link", "image", "Open image in new tab", "", ` data-u="${esc(p.srcURL)}"`) + item("c-copy", "copy", "Copy image address", "", ` data-u="${esc(p.srcURL)}"`);
  if (p.selectionText) h += item("c-copysel", "copy", "Copy") + item("c-search", "search", `Search for “${p.selectionText.trim().slice(0, 22)}”`, "", ` data-u="${esc(p.selectionText.trim())}"`);
  if (p.isEditable) h += item("c-paste", "file", "Paste");
  if (!h) h = item("c-back", "back", "Back") + item("c-reload", "reload", "Reload") + item("find", "search", "Find in page") + item("bm", "bookmark", "Bookmark page");
  h += `<div class="sep"></div>` + item("c-inspect", "code", "Inspect", "", ` data-x="${p.x}" data-y="${p.y}"`);
  showPop(h, r.left + p.x, r.top + p.y, { ctx: 1 });
}

// ---- actions ----------------------------------------------------------------------------------------------------------------------------------
const cur = () => active();
const ACT = {
  close: () => {}, newtab: () => newTab(""), private: () => { setMode(true); if (!visible().length) newTab("", { priv: true }); },
  bookmarks: () => openSheet("bookmarks"), history: () => openSheet("history"), downloads: () => openSheet("downloads"), recent: () => openSheet("recent"),
  settings: () => openSheet("settings"), cleardata: () => openSheet("settings", "privacy"), reopen: () => reopen(),
  grp: () => { const t = cur(); if (t) setTimeout(() => tabMenu(t.id, innerWidth - 350, 70, true), 0); },
  "t-dup2": () => { const t = cur(); if (t && !t.home && isWeb(t.url)) newTab(t.url, { after: t, group: t.group, priv: t.priv }); else toast("Open a page first"); },
  "t-others2": () => { const keep = activeId, o = visible().filter((x) => x.id !== keep); for (const t of o) closeTab(t.id); toast(o.length ? "Closed " + o.length + " tabs" : "No other tabs"); },
  bm: () => toggleBookmark(),
  shot: async () => { const t = cur(); if (t && t.wc) { const p = await AIR.invoke("page:png", t.wc); if (p) toast("Saved screenshot"); } else toast("Open a page first"); },
  pdf: async () => { const t = cur(); if (t && t.wc) { const p = await AIR.invoke("page:pdf", t.wc); if (p) toast("Saved PDF"); } else toast("Open a page first"); },
  translate: () => { const t = cur(); if (!t || !isWeb(t.url)) return toast("Open a web page first"); go(`https://translate.google.com/translate?sl=auto&tl=${(S.language || "en").split("-")[0]}&u=${encodeURIComponent(t.url)}`); },
  find: () => openFind(), copylink: () => { const t = cur(); if (t && isWeb(t.url)) { navigator.clipboard.writeText(t.url).catch(() => {}); toast("Link copied"); } else toast("Open a page first"); },
  devtools: () => { const t = cur(); if (t && t.wv) t.wv.openDevTools(); }, print: () => { const t = cur(); if (t && t.wv) t.wv.print(); },
  fullscreen: () => AIR.invoke("win:fullscreen", !document.body.classList.contains("fs")),
  zoomin: () => { const t = cur(); if (t) { stepZoom(t, 1); const z = $("#zpct"); if (z) z.textContent = Math.round(t.zoom * 100) + "%"; } return true; },
  zoomout: () => { const t = cur(); if (t) { stepZoom(t, -1); const z = $("#zpct"); if (z) z.textContent = Math.round(t.zoom * 100) + "%"; } return true; },
  "sp-main": () => { sp.view = "main"; spRedraw(); return true; }, "sp-perms": () => { sp.view = "perms"; spRedraw(); return true; },
  "sp-perm": (d) => { sp.view = "perm:" + d.k; spRedraw(); return true; },
  "sp-set": async (d) => { await spSet({ [d.k]: +d.v }); spRedraw(); return true; },
  "sp-ads": async () => { const on = sp.cfg.ads !== false; if (!on && !S.adBlock) { S.adBlock = true; saveSettings(); } await spSet({ ads: on ? false : true }); spRedraw(); return true; },
  "sp-js": async () => { await spSet({ js: sp.cfg.js === false ? true : false }); spRedraw(); return true; },
  "sp-reset": async () => { await AIR.invoke("sites:reset", sp.host); sp.cfg = {}; popReload = sp.tab; spRedraw(); return true; },
  "sp-privacy": () => openSheet("settings", "privacy"),
  shred: async () => { await AIR.invoke("site:shred", sp.origin, sp.tab && sp.tab.priv ? "air-private" : ""); toast("Shredded this site's data"); if (sp.tab && sp.tab.wv) sp.tab.wv.reload(); },
  "bm-open": (d) => newTab(bookmarks[+d.i].url), "bm-del": (d) => { bookmarks.splice(+d.i, 1); saveBookmarks(); renderBookmarks(); syncChrome(); },
  "c-link": (d) => newTab(d.u, { after: cur(), activate: false }), "c-copy": (d) => { navigator.clipboard.writeText(d.u).catch(() => {}); toast("Copied"); },
  "c-copysel": () => { const t = cur(); if (t && t.wv) t.wv.copy(); }, "c-paste": () => { const t = cur(); if (t && t.wv) t.wv.paste(); },
  "c-search": (d) => newTab(engineUrl() + encodeURIComponent(d.u)), "c-back": () => { const t = cur(); if (t && t.wv) t.wv.goBack(); },
  "c-reload": () => { const t = cur(); if (t && t.wv) t.wv.reload(); }, "c-inspect": (d) => { const t = cur(); if (t && t.wv) t.wv.inspectElement(+d.x, +d.y); },
  "t-dup": () => { const t = tabs.find((x) => x.id === popCtx.tab); if (t) newTab(t.url, { after: t, group: t.group, priv: t.priv }); },
  "t-close": () => closeTab(popCtx.tab), "t-others": () => { for (const t of visible().filter((x) => x.id !== popCtx.tab)) closeTab(t.id); },
  "t-right": () => { const v = visible(), i = v.findIndex((x) => x.id === popCtx.tab); for (const t of v.slice(i + 1)) closeTab(t.id); },
  "t-reload": () => { const t = tabs.find((x) => x.id === popCtx.tab); if (t && t.wv) t.wv.reload(); },
  "t-gadd": (d) => assign(popCtx.tab, d.g), "t-gnew": () => newGroup(popCtx.tab), "t-gnone": () => assign(popCtx.tab, null),
  "g-color": (d) => { const g = gOf(popCtx.gid); if (g) { g.color = d.c; saveGroups(); renderTabs(); renderGroupBoxes(); const r = el.pop.getBoundingClientRect(), gid = popCtx.gid; groupEditor(gid, r.left, r.top); } return true; },
  "g-ungroup": () => { for (const t of tabs) if (t.group === popCtx.gid) t.group = null; pruneGroups(); renderTabs(); renderGroupBoxes(); queueSave(); if (ovOpen()) renderOverview(); },
  "g-closetabs": () => { for (const t of tabs.filter((x) => x.group === popCtx.gid)) closeTab(t.id); pruneGroups(); if (ovOpen()) renderOverview(); },
  "g-delete": () => { for (const t of tabs) if (t.group === popCtx.gid) t.group = null; groups = groups.filter((g) => g.id !== popCtx.gid); saveGroups(); renderTabs(); renderGroupBoxes(); queueSave(); if (ovOpen()) renderOverview(); }
};
function reopen() { const c = closed.shift(); if (c) newTab(c.url, { group: c.group }); }
function tabMenu(id, x, y, groupOnly) {
  const t = tabs.find((v) => v.id === id);
  if (!t) return;
  let g = "";
  if (!t.priv) {
    g = groups.map((gr) => `<button class="item" data-act="t-gadd" data-g="${gr.id}"><span style="width:16px;height:16px;border-radius:50%;background:${gr.color};flex:none;margin:0 3px"></span><span>${t.group === gr.id ? "✓ " : "Add to "}${esc(gr.name)}</span></button>`).join("");
    g += item("t-gnew", "plus", "New group with this tab");
    if (t.group) g += item("t-gnone", "close", "Remove from group");
  }
  showPop(groupOnly ? g : `${item("t-reload", "reload", "Reload")}${item("t-dup", "copy", "Duplicate")}<div class="sep"></div>${g}<div class="sep"></div>${item("t-close", "close", "Close tab")}${item("t-others", "close", "Close other tabs")}${item("t-right", "close", "Close tabs to the right")}`, x, y, { tab: id });
}

// ---- find ------------------------------------------------------------------------------------------------------------------------------------------
function openFind() { el.find.hidden = false; const i = $("#findinput"); i.focus(); i.select(); }
function closeFind() { if (el.find.hidden) return; el.find.hidden = true; const t = active(); if (t && t.wv) { try { t.wv.stopFindInPage("clearSelection"); } catch (e) { /* ignore */ } } }
function doFind(forward, next) { const t = active(), q = $("#findinput").value; if (!t || !t.wv) return; if (!q) { t.wv.stopFindInPage("clearSelection"); $("#findcount").textContent = ""; return; } t.wv.findInPage(q, { forward, findNext: !!next }); }
$("#findinput").addEventListener("input", () => doFind(true, false));
$("#findinput").addEventListener("keydown", (e) => { if (e.key === "Enter") { e.preventDefault(); doFind(!e.shiftKey, true); } else if (e.key === "Escape") closeFind(); });
$("#findnext").onclick = () => doFind(true, true);
$("#findprev").onclick = () => doFind(false, true);
$("#findclose").onclick = closeFind;

// ---- permission bar, downloads, new windows ------------------------------------------------------------------------------------------------------------------
AIR.on("perm:ask", (p) => { permQueue.push(p); showPerm(); });
function showPerm() {
  const bar = $("#permbar"), p = permQueue[0];
  if (!p) { bar.hidden = true; return; }
  const what = p.keys.map((k) => PERMNAMES[k] || k.replace("x:", "")).join(" and ");
  bar.innerHTML = `<span class="msg"><b>${esc(p.host)}</b> wants to use ${esc(what)}</span><button class="btn" data-a="0">Block</button><button class="btn primary" data-a="1">Allow</button>`;
  bar.hidden = false;
}
$("#permbar").addEventListener("click", (e) => { const b = e.target.closest("button"); if (!b) return; const p = permQueue.shift(); if (p) AIR.invoke("perm:answer", p.id, b.dataset.a === "1", true); showPerm(); });
AIR.on("download", (rec) => { if (rec.state === "completed") toast("Downloaded " + rec.name); else if (rec.state === "going" && rec.got === 0) toast("Downloading " + rec.name); if (sheetKind === "downloads") renderDownloads(); });
AIR.on("open-url", async (d) => {
  const from = tabs.find((t) => t.wc === d.from);
  const host = from ? hostOf(from.url) : "";
  const cfg = host ? await AIR.invoke("sites:get", host) : {};
  const userTab = d.disposition === "foreground-tab" || d.disposition === "background-tab";
  // The site's own choice wins; otherwise the setting decides (off by default).
  const block = cfg.pop === 2 || (cfg.pop !== 1 && S.blockPopups && !userTab);
  if (block && from) return toast("Blocked a pop-up from " + (host || "this page"));
  newTab(d.url, { priv: from ? from.priv : priv, after: from, activate: d.disposition !== "background-tab" });
});
AIR.on("fullscreen", (on) => document.body.classList.toggle("fs", !!on));

// ---- start page --------------------------------------------------------------------------------------------------------------------------------------------
function showHome() {
  const t = active();
  const on = !!t && t.home;
  el.home.hidden = !on;
  if (on) renderHome();
}
function applyBackground() {
  const h = el.home;
  const b = BGS[S.bg] || BGS.plain;
  h.style.backgroundImage = S.bg === "picture" && S.bgImage ? `url("${S.bgImage}")` : "none";
  h.style.backgroundColor = S.bg === "picture" || !b[1] ? "" : dark() ? b[2] : b[1];
}
function renderHome() {
  applyBackground();
  const t = active();
  const list = bookmarks;
  const cols = 5, room = cols * 2;
  const shown = list.length >= room ? list.slice(0, room - 1) : list;
  let tiles = shown.map((b, i) => { const host = hostOf(b.url); return `<div class="tilecell" data-i="${i}" title="${esc(b.url)}"><div class="tilebox" style="background:${tileColor(host)}">${esc((host[0] || "·").toUpperCase())}</div><div class="nm">${esc(b.title || host)}</div></div>`; }).join("");
  if (list.length) tiles += `<div class="tilecell" data-all="1"><div class="tilebox" style="background:#6c71f5">${I("bookmark")}</div><div class="nm">All bookmarks</div></div>`;
  const showNews = S.newsOn && !(t && t.priv);
  el.home.innerHTML = `<div class="first"><div class="gap"></div><div class="logo-big">${I("logo")}</div>
    ${t && t.priv ? `<div class="hintline"><b>Private tab.</b> Nothing here is saved to history, and its cookies are cleared when you close the last private tab.</div>` : list.length ? `<div class="tiles5">${tiles}</div>` : '<div class="hintline">Bookmarks you save show up here</div>'}</div>
    ${showNews ? '<div id="news"></div>' : ""}`;
  if (showNews) { drawNews(); loadNews(false); }
}
el.home.addEventListener("click", (e) => {
  const c = e.target.closest(".tilecell");
  if (c) { if (c.dataset.all) openSheet("bookmarks"); else go(bookmarks[+c.dataset.i].url); return; }
  const s = e.target.closest(".story");
  if (s) return go(s.dataset.u);
  const ch = e.target.closest(".chip");
  if (ch) { news.filter = ch.dataset.f || ""; drawNews(); }
  if (e.target.closest("#loadnew")) { loadNews(true); $("#loadnew").remove(); }
});
el.home.addEventListener("contextmenu", (e) => {
  const c = e.target.closest(".tilecell");
  if (c && c.dataset.i) { e.preventDefault(); showPop(`${item("bm-open", "newtab", "Open in new tab", "", ` data-i="${c.dataset.i}"`)}${item("bm-del", "trash", "Remove bookmark", "", ` data-i="${c.dataset.i}"`)}`, e.clientX, e.clientY); }
});
el.home.addEventListener("scroll", () => {
  const stale = news.items.length && Date.now() - news.at > 3 * 60 * 1000;
  const show = stale && el.home.scrollTop > el.home.clientHeight * 0.6;
  const have = $("#loadnew");
  if (show && !have) { const b = document.createElement("button"); b.id = "loadnew"; b.textContent = "Load new content"; el.pages.appendChild(b); b.onclick = () => { b.remove(); loadNews(true); }; }
  else if (!show && have) have.remove();
});
const ago = (ts) => { if (!ts) return ""; const m = Math.max(1, Math.round((Date.now() - ts) / 60000)); return m < 60 ? m + " min ago" : m < 1440 ? Math.round(m / 60) + " h ago" : Math.round(m / 1440) + " d ago"; };
function drawNews() {
  const box = $("#news");
  if (!box) return;
  const srcs = [...new Set(news.items.map((x) => x.source))];
  const items = news.items.filter((x) => !news.filter || x.source === news.filter);
  box.innerHTML = `<div class="nhead"><i></i><b>NEWS</b></div>` +
    (srcs.length > 1 ? `<div class="chips"><button class="chip${news.filter ? "" : " on"}" data-f="">All</button>${srcs.map((s) => `<button class="chip${news.filter === s ? " on" : ""}" data-f="${esc(s)}">${esc(s)}</button>`).join("")}</div>` : "") +
    (items.length ? items.map((x) => `<a class="story" data-u="${esc(x.link)}">${x.image ? `<div class="pic" style="background-image:url('${esc(x.image)}')"></div>` : ""}<div class="body"><div class="hl">${esc(x.title)}</div><div class="meta">${esc(ago(x.time))}${x.time ? " · " : ""}${esc(x.source)}</div></div></a>`).join("") : `<div class="status">${news.loading ? "Loading news..." : S.newsSources && S.newsSources.length ? "Couldn't load news right now." : "No news channels chosen. Pick some in Settings > General."}</div>`);
}
async function loadNews(force) {
  if (!S.newsSources || !S.newsSources.length) { news.items = []; return drawNews(); }
  if (!force && news.items.length && Date.now() - news.at < 10 * 60 * 1000) return;
  if (news.loading) return;
  news.loading = true; if (!news.items.length) drawNews();
  try { const r = await AIR.invoke("news:fetch", S.newsSources, !!force); if (r && r.length) { news.items = r; news.at = Date.now(); } } catch (e) { /* offline */ }
  news.loading = false; drawNews();
}

// ---- tab overview ----------------------------------------------------------------------------------------------------------------------------------------------------
const ovOpen = () => !el.ov.hidden;
async function showOverview() {
  closeOverlays(); await thumbOf(active());
  el.ov.hidden = false; renderOverview();
}
function hideOverview(quiet) { if (el.ov.hidden) return; el.ov.hidden = true; el.ov.innerHTML = ""; if (!quiet && !active()) newTab(""); }
function renderOverview() {
  const list = visible();
  const card = (t) => `<div class="tcard${t.id === activeId ? " act" : ""}" data-id="${t.id}"><div class="top"><span class="fv">${t.priv ? "P" : t.fav ? `<img src="${esc(t.fav)}" alt="">` : esc((label(t)[0] || "A").toUpperCase())}</span><span class="tt">${esc(label(t))}</span><button class="x" data-x="${t.id}">${I("close")}</button></div><div class="pic"${t.thumb ? ` style="background-image:url('${t.thumb}')"` : ""}></div></div>`;
  let body = "";
  if (!list.length) body = `<div class="emptyov"><div style="width:130px;height:130px;margin:0 auto">${I("logo")}</div><h2>No tabs open</h2><p>Open a tab to start browsing</p><button class="bigbtn" id="ovnew">New tab</button></div>`;
  else {
    pruneGroups();
    for (const g of groups) {
      const m = list.filter((t) => t.group === g.id);
      if (!m.length) continue;
      body += `<div class="gsec" style="background:${g.color}26"><div class="gh"><span class="dot" style="background:${g.color}"></span><b>${esc(g.name)}</b><span>· ${m.length} tab${m.length === 1 ? "" : "s"}</span><button class="ib" data-ged="${g.id}">${I("tune")}</button></div><div class="grid3">${m.map(card).join("")}</div></div>`;
    }
    const loose = list.filter((t) => !t.group || !gOf(t.group));
    if (loose.length) body += `<div class="grid3">${loose.map(card).join("")}</div>`;
  }
  el.ov.innerHTML = `<div class="head"><button class="tonal" id="ovadd" title="New tab">${I("plus")}</button><div class="sp"></div>
    <div class="track${priv ? " p" : ""}"><i></i><button id="ovn" title="Tabs">${I("globe")}</button><button id="ovp" title="Private tabs">${I("eye_off")}</button></div><div class="sp"></div>
    <button class="ib" id="ovtrash" title="Close all tabs" style="width:46px;height:46px">${I("trash")}</button><button class="ib" id="ovx" title="Close" style="width:46px;height:46px">${I("close")}</button></div><div class="scroll">${body}</div>`;
}
el.ov.addEventListener("click", (e) => {
  const t = e.target;
  if (t.closest("#ovadd")) { hideOverview(true); return newTab(""); }
  if (t.closest("#ovnew")) { hideOverview(true); return newTab(""); }
  if (t.closest("#ovx")) return hideOverview();
  if (t.closest("#ovn")) { setMode(false, true); const v = visible(); if (v.length) { activate(v[v.length - 1].id); showOverview(); } else { renderOverview(); newTab("", { activate: true }); showOverview(); } return; }
  if (t.closest("#ovp")) { setMode(true, true); const v = visible(); if (v.length) { activate(v[v.length - 1].id); showOverview(); } else { newTab("", { priv: true }); showOverview(); } return; }
  if (t.closest("#ovtrash")) { for (const x of visible()) closeTab(x.id, true); activeId = 0; renderTabs(); renderOverview(); return; }
  const ged = t.closest("[data-ged]");
  if (ged) { const r = ged.getBoundingClientRect(); return groupEditor(ged.dataset.ged, r.left - 200, r.bottom + 6); }
  const x = t.closest("[data-x]");
  if (x) { closeTab(+x.dataset.x, true); if (!visible().length) activeId = 0; renderOverview(); return; }
  const c = t.closest(".tcard");
  if (c) activate(+c.dataset.id);
});
el.ov.addEventListener("contextmenu", (e) => { const c = e.target.closest(".tcard"); if (c) { e.preventDefault(); tabMenu(+c.dataset.id, e.clientX, e.clientY, true); } });
const _renderTabs = renderTabs;
renderTabs = function () { _renderTabs(); if (ovOpen()) renderOverview(); };

// ---- full-page tools: history, bookmarks, downloads, recent tabs, settings ----------------------------------------------------------------------------
// A favicon that fails to load goes back to Air's own mark.
document.addEventListener("error", (e) => {
  const im = e.target;
  if (!im || im.tagName !== "IMG" || !im.closest("#tabs, #overview")) return;
  const row = im.closest("[data-id]");
  const t = row && tabs.find((x) => x.id === +row.dataset.id);
  if (t && t.fav) { t.fav = ""; renderTabs(); }
}, true);
const SECTIONS = { history: "History", bookmarks: "Bookmarks", downloads: "Downloads", recent: "Recent tabs", settings: "Settings" };
function openSheet(kind, page) {
  closeOverlays(); hideOverview(true);
  sheetKind = kind; sheetPage = page || "";
  renderSheet();
  el.sheet.hidden = false;
}
function closeSheet() { el.sheet.hidden = true; sheetKind = ""; el.sheet.innerHTML = ""; if (!active()) newTab(""); }
const SET_TITLES = { general: "General", privacy: "Privacy and security", bookmarks: "Bookmarks", about: "About Air" };
function renderSheet() {
  const sub = sheetKind === "settings" && sheetPage;
  const title = sub ? SET_TITLES[sheetPage] : SECTIONS[sheetKind];
  const extra = sheetKind === "history" ? `<button class="ib" id="shclear" title="Clear history">${I("trash")}</button>` : sheetKind === "downloads" ? `<button class="ib" id="shclear" title="Clear list">${I("trash")}</button>` : "";
  el.sheet.innerHTML = `<header><button class="ib" id="shback" title="Back">${I("back")}</button><h2>${esc(title)}</h2>${extra}<button class="ib" id="shx" title="Close">${I("close")}</button></header><div class="body"><div class="col" id="shbody"></div></div>`;
  $("#shback").onclick = () => { if (sub) { sheetPage = ""; renderSheet(); } else closeSheet(); };
  $("#shx").onclick = closeSheet;
  const c = $("#shclear");
  if (c) c.onclick = async () => { if (sheetKind === "history") { history = []; await AIR.invoke("history:clear"); renderHistory(""); } else { await AIR.invoke("downloads:clear"); renderDownloads(); } };
  ({ history: () => renderHistory(""), bookmarks: renderBookmarkSheet, downloads: renderDownloads, recent: renderRecent, settings: renderSettings })[sheetKind]();
}
const dayLabel = (ts) => { const d = new Date(ts), n = new Date(), s = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime(); const diff = Math.round((s(n) - s(d)) / 864e5); return diff === 0 ? "Today" : diff === 1 ? "Yesterday" : d.toLocaleDateString(undefined, { weekday: "long", month: "short", day: "numeric" }); };
function renderHistory(q) {
  const body = $("#shbody"), lq = q.toLowerCase();
  const list = history.filter((h) => !lq || (h.title || "").toLowerCase().includes(lq) || h.url.toLowerCase().includes(lq)).slice(0, 400);
  let h = `<input class="search" id="hq" placeholder="Search history" value="${esc(q)}">`, last = "";
  for (const x of list) { const d = dayLabel(x.ts); if (d !== last) { h += `<div class="h3">${esc(d)}</div>`; last = d; } h += `<div class="li" data-u="${esc(x.url)}"><div class="t"><b>${esc(x.title || x.url)}</b><span>${esc(pretty(x.url))}</span></div></div>`; }
  if (!list.length) h += '<div class="nothing">Nothing here yet</div>';
  body.innerHTML = h;
  const hq = $("#hq");
  hq.oninput = () => { renderHistory(hq.value); const n = $("#hq"); n.focus(); n.setSelectionRange(n.value.length, n.value.length); };
  body.onclick = (e) => { const r = e.target.closest(".li"); if (r) { const u = r.dataset.u; closeSheet(); go(u); } };
}
function renderBookmarkSheet() {
  const body = $("#shbody");
  body.innerHTML = bookmarks.length ? bookmarks.map((b, i) => `<div class="li" data-i="${i}"><span class="tilebox" style="width:38px;height:38px;border-radius:13px;font-size:16px;background:${tileColor(hostOf(b.url))};flex:none">${esc((hostOf(b.url)[0] || "·").toUpperCase())}</span><div class="t"><b>${esc(b.title)}</b><span>${esc(pretty(b.url))}</span></div><button class="del" data-del="${i}" title="Remove">${I("close")}</button></div>`).join("") : '<div class="nothing">No bookmarks yet.<br>Press the bookmark button in the address bar.</div>';
  body.onclick = (e) => {
    const d = e.target.closest("[data-del]");
    if (d) { bookmarks.splice(+d.dataset.del, 1); saveBookmarks(); renderBookmarks(); syncChrome(); return renderBookmarkSheet(); }
    const r = e.target.closest(".li");
    if (r) { const u = bookmarks[+r.dataset.i].url; closeSheet(); go(u); }
  };
}
function renderRecent() {
  const body = $("#shbody");
  body.innerHTML = closed.length ? closed.map((c, i) => `<div class="li" data-i="${i}"><div class="t"><b>${esc(c.title || c.url)}</b><span>${esc(pretty(c.url))}</span></div></div>`).join("") : '<div class="nothing">Tabs you close show up here</div>';
  body.onclick = (e) => { const r = e.target.closest(".li"); if (r) { const c = closed.splice(+r.dataset.i, 1)[0]; closeSheet(); newTab(c.url, { group: c.group }); } };
}
async function renderDownloads() {
  const body = $("#shbody");
  if (!body || sheetKind !== "downloads") return;
  const list = await AIR.invoke("downloads:list");
  const mb = (n) => (n > 1048576 ? (n / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(n / 1024)) + " KB");
  body.innerHTML = list.length ? list.map((d, i) => `<div class="li" data-i="${i}"><div class="t"><b>${esc(d.name)}</b><span>${d.state === "going" ? (d.total ? mb(d.got) + " of " + mb(d.total) : mb(d.got)) : d.state === "completed" ? "Done · " + mb(d.total || d.got) : "Didn't finish"}</span>${d.state === "going" && d.total ? `<div class="bar"><i style="width:${Math.min(100, (d.got / d.total) * 100)}%"></i></div>` : ""}</div><button class="del" data-show="${i}" title="Show in folder">${I("file")}</button></div>`).join("") : '<div class="nothing">No downloads yet</div>';
  body.onclick = (e) => {
    const s = e.target.closest("[data-show]");
    if (s) return AIR.invoke("downloads:show", list[+s.dataset.show].path);
    const r = e.target.closest(".li");
    if (r && list[+r.dataset.i].state === "completed") AIR.invoke("downloads:open", list[+r.dataset.i].path);
  };
}
function renderSettings() {
  const body = $("#shbody");
  const opts = (map, c) => map.map(([v, n]) => `<option value="${esc(v)}"${String(v) === String(c) ? " selected" : ""}>${esc(n)}</option>`).join("");
  const sw = (k, icon, name, sub) => `<div class="srow" data-sw="${k}">${icon ? I(icon) : ""}<div class="l"><b>${name}</b>${sub ? `<span>${sub}</span>` : ""}</div><div class="sw${S[k] ? " on" : ""}"></div></div>`;
  const sel = (k, icon, name, sub, map) => `<div class="srow nolink">${icon ? I(icon) : ""}<div class="l"><b>${name}</b>${sub ? `<span>${sub}</span>` : ""}</div><select data-sel="${k}">${opts(map, S[k])}</select></div>`;
  const link = (page, icon, name, sub) => `<div class="srow" data-page="${page}">${I(icon)}<div class="l"><b>${name}</b><span>${sub}</span></div></div>`;
  const P = sheetPage;
  let h = "";
  if (!P) {
    h = `<div class="h3">Settings</div><div class="scard">${link("general", "tune", "General", "Start page, news, search, language, theme")}${link("privacy", "shield", "Privacy and security", "Air Block, pop-ups, history")}${link("bookmarks", "bookmark", "Bookmarks", "Import and export")}${link("about", "info", "About Air", "Version and engine")}</div>`;
  } else if (P === "general") {
    h = `<div class="h3">Start page</div><div class="scard">${sw("newsOn", "globe", "News on the start page", "Headlines from the channels you pick, straight from their own feeds")}
      <div class="srow nolink">${I("palette")}<div class="l"><b>Background</b><span>Behind the start page</span></div></div><div class="themes">${Object.entries(BGS).map(([k, v]) => `<div class="theme${S.bg === k ? " on" : ""}" data-bg="${k}"><i style="background:${v[1] ? (dark() ? v[2] : v[1]) : "var(--bg)"}"></i>${v[0]}</div>`).join("")}<div class="theme${S.bg === "picture" ? " on" : ""}" data-bg="picture"><i style="background:var(--shade) ${S.bgImage ? `url('${S.bgImage}') center/cover` : ""};display:grid;place-items:center">${S.bgImage ? "" : I("image")}</i>Picture</div></div></div>
      <div class="h3">News channels</div><div class="scard">${Object.entries(NEWS).map(([k, n]) => `<div class="srow" data-news="${k}"><div class="l"><b>${n}</b></div><div class="sw${(S.newsSources || []).includes(k) ? " on" : ""}"></div></div>`).join("")}</div>
      <div class="h3">Search</div><div class="scard">${sel("engine", "search", "Search engine", "", Object.entries(ENGINES).map(([k, v]) => [k, v[0]]))}${sw("https", "lock", "Use HTTPS when you type an address")}</div>
      <div class="h3">Language and translation</div><div class="scard">${sel("language", "globe", "Browser language", "Sites see this language instead of guessing from your region. The whole browser switches after a restart.", LANGS.map((l) => [l[0], `${l[1]} · ${l[2]}`]))}</div>
      <div class="h3">Theme</div><div class="scard">${sel("theme", "palette", "Colour mode", "", [["system", "System"], ["dark", "Dark"], ["light", "Light"]])}${sw("bookmarkBar", "bookmark", "Show bookmarks bar")}${sw("restore", "recent", "Continue where I left off")}</div>`;
  } else if (P === "privacy") {
    h = `<div class="h3">Air Block</div><div class="scard">${sw("adBlock", "shield", "Air Block", "Blocks ads and trackers. Cloudflare and captcha checks are never touched.")}${sel("adLevel", "", "Blocking strength", "Higher also blocks third-party trackers", [["0", "Ads only"], ["1", "Standard"], ["2", "Strict"], ["3", "Maximum"]])}</div>
      <div class="h3">Pop-ups</div><div class="scard">${sw("blockPopups", "desktop", "Block pop-ups and redirects", "Off by default. You can also set it per site from the gear in the address bar, and that choice wins.")}</div>
      <div class="h3">Data</div><div class="scard"><div class="srow" data-do="clearhist">${I("trash")}<div class="l"><b>Clear history</b><span>Pages you visited in normal tabs</span></div></div></div>`;
  } else if (P === "bookmarks") {
    h = `<div class="h3">Bookmarks</div><div class="scard"><div class="srow" data-do="export">${I("file")}<div class="l"><b>Export bookmarks</b><span>Save them as an .html file that Chrome, Brave, Edge, Firefox and Air for Android can read</span></div></div><div class="srow" data-do="import">${I("download")}<div class="l"><b>Import bookmarks</b><span>From an .html file exported by any browser</span></div></div></div>`;
  } else if (P === "about") {
    h = `<div style="text-align:center;padding:40px 10px"><div style="width:84px;height:84px;margin:0 auto">${I("logo")}</div><h2 style="margin:14px 0 4px">Air</h2><div id="ver" style="color:var(--muted)"></div><p style="color:var(--muted);line-height:1.5">Same Air Block lists as Air for Android.</p></div>`;
  }
  body.innerHTML = h;
  if (P === "about") AIR.invoke("app:info").then((i) => { const v = $("#ver"); if (v) v.textContent = `Version ${i.version} · Chromium ${i.chrome} · Electron ${i.electron}`; });
  body.onclick = async (e) => {
    const pg = e.target.closest("[data-page]");
    if (pg) { sheetPage = pg.dataset.page; return renderSheet(); }
    const r = e.target.closest("[data-sw]");
    if (r) { const k = r.dataset.sw; S[k] = !S[k]; r.querySelector(".sw").classList.toggle("on", S[k]); return applySettings(k); }
    const n = e.target.closest("[data-news]");
    if (n) { const k = n.dataset.news, cur = new Set(S.newsSources || []); cur.has(k) ? cur.delete(k) : cur.add(k); S.newsSources = [...cur]; n.querySelector(".sw").classList.toggle("on", cur.has(k)); news.items = []; news.at = 0; return saveSettings(); }
    const bg = e.target.closest("[data-bg]");
    if (bg) {
      if (bg.dataset.bg === "picture") { const d = await AIR.invoke("bg:pick"); if (!d) return; S.bgImage = d; }
      S.bg = bg.dataset.bg; await saveSettings(); return renderSheet();
    }
    const d = e.target.closest("[data-do]");
    if (!d) return;
    if (d.dataset.do === "clearhist") { history = []; AIR.invoke("history:clear"); toast("History cleared"); }
    if (d.dataset.do === "export") { const p = await AIR.invoke("bm:export", bookmarks); if (p) toast("Saved " + bookmarks.length + " bookmarks"); }
    if (d.dataset.do === "import") {
      const list = await AIR.invoke("bm:import");
      if (list) { const seen = new Set(bookmarks.map((b) => b.url)); let n = 0; for (const b of list) if (!seen.has(b.url)) { bookmarks.push(b); n++; } saveBookmarks(); renderBookmarks(); toast("Added " + n + " bookmarks"); }
    }
  };
  body.onchange = (e) => { const s = e.target.closest("[data-sel]"); if (!s) return; const k = s.dataset.sel; S[k] = k === "adLevel" ? +s.value : s.value; applySettings(k); };
}
function applySettings(k) {
  saveSettings();
  if (k === "bookmarkBar") document.body.classList.toggle("nobm", !S.bookmarkBar);
  if (k === "language") toast("Language saved. Sites see it now; restart Air to switch the whole browser.");
  if (k === "restore" && !S.restore) AIR.invoke("store:set", "session", null);
  if (k === "restore" && S.restore) queueSave();
  if (k === "newsOn") { news.items = []; news.at = 0; }
}

// ---- first run: language ----------------------------------------------------------------------------------------------------------------------------------------
function languagePicker() {
  return new Promise((resolve) => {
    const guess = (navigator.language || "en").split("-")[0];
    let sel = (LANGS.find((l) => l[0] === guess) || LANGS[0])[0];
    const box = $("#lang");
    const draw = () => { box.innerHTML = `<div class="in"><div style="width:72px;height:72px;margin:0 auto">${I("logo")}</div><h1>Choose your language</h1><p>Websites will use it instead of guessing from where you are.</p><div class="grid">${LANGS.map((l) => `<button class="lc${l[0] === sel ? " sel" : ""}" data-l="${l[0]}"><div><b>${esc(l[1])}</b><span>${esc(l[2])}</span></div><i>✓</i></button>`).join("")}</div><button class="go" id="langgo">Continue</button></div>`; };
    draw(); box.hidden = false;
    box.onclick = (e) => { const b = e.target.closest(".lc"); if (b) { sel = b.dataset.l; draw(); return; } if (e.target.closest("#langgo")) { box.hidden = true; resolve(sel); } };
  });
}

// ---- keyboard --------------------------------------------------------------------------------------------------------------------------------------------------------------
const KEYS = [
  ["t", "c", "new-tab"], ["w", "c", "close-tab"], ["t", "cs", "reopen"], ["n", "cs", "private"], ["l", "c", "focus-address"], ["d", "a", "focus-address"],
  ["r", "c", "reload"], ["f5", "", "reload"], ["f", "c", "find"], ["d", "c", "bookmark"], ["h", "c", "history"], ["j", "c", "downloads"],
  ["=", "c", "zoom-in"], ["+", "c", "zoom-in"], ["-", "c", "zoom-out"], ["0", "c", "zoom-reset"], ["f12", "", "devtools"], ["f11", "", "fullscreen"],
  ["tab", "c", "next-tab"], ["tab", "cs", "prev-tab"], ["arrowleft", "a", "back"], ["arrowright", "a", "forward"], ["p", "c", "print"], ["escape", "", "escape"], [",", "c", "settings"]
];
function matchKey(e) {
  const m = (e.ctrlKey || e.metaKey ? "c" : "") + (e.shiftKey ? "s" : "") + (e.altKey ? "a" : "");
  const k = e.key.toLowerCase();
  for (const [key, mod, name] of KEYS) if (key === k && mod === m) return name;
  if ((e.ctrlKey || e.metaKey) && !e.shiftKey && /^[1-9]$/.test(e.key)) return "tab:" + e.key;
  return null;
}
document.addEventListener("keydown", (e) => { const n = matchKey(e); if (n && run(n)) e.preventDefault(); });
AIR.on("shortcut", (n) => run(n));
function run(n) {
  const t = active();
  switch (n) {
    case "new-tab": newTab(""); return true;
    case "close-tab": if (t) closeTab(t.id); return true;
    case "reopen": reopen(); return true;
    case "private": setMode(!priv); return true;
    case "focus-address": el.address.focus(); return true;
    case "reload": ACT["c-reload"](); return true;
    case "find": openFind(); return true;
    case "bookmark": toggleBookmark(); return true;
    case "history": openSheet("history"); return true;
    case "downloads": openSheet("downloads"); return true;
    case "zoom-in": if (t) stepZoom(t, 1); return true;
    case "zoom-out": if (t) stepZoom(t, -1); return true;
    case "zoom-reset": if (t) setZoom(t, 1); return true;
    case "devtools": ACT.devtools(); return true;
    case "fullscreen": ACT.fullscreen(); return true;
    case "next-tab": case "prev-tab": { const v = visible(); if (v.length > 1) { const i = v.indexOf(t); activate(v[(i + (n === "next-tab" ? 1 : v.length - 1)) % v.length].id); } return true; }
    case "back": ACT["c-back"](); return true;
    case "forward": if (t && t.wv) t.wv.goForward(); return true;
    case "print": ACT.print(); return true;
    case "settings": openSheet("settings"); return true;
    case "escape":
      if (!el.pop.hidden || !el.suggest.hidden || !el.find.hidden) { closeOverlays(); return true; }
      if (!el.sheet.hidden) { closeSheet(); return true; }
      if (ovOpen()) { hideOverview(); return true; }
      return false;
    default:
      if (n.startsWith("tab:")) { const v = visible(), i = +n.slice(4); const x = i === 9 ? v[v.length - 1] : v[i - 1]; if (x) activate(x.id); return true; }
  }
  return false;
}

// ---- start ------------------------------------------------------------------------------------------------------------------------------------------------------------------
matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => { if (!el.home.hidden) renderHome(); });
(async function start() {
  const all = await AIR.invoke("store:get");
  S = all.settings; bookmarks = all.bookmarks || []; groups = all.groups || []; history = all.history || [];
  document.body.classList.toggle("nobm", S.bookmarkBar === false);
  renderBookmarks(); renderGroupBoxes();
  const first = new URLSearchParams(location.search).get("first") || "";
  if (!S.language) { S.language = await languagePicker(); await saveSettings(); }
  let made = false;
  const ses = all.session;
  if (S.restore && ses && ses.tabs && ses.tabs.length) {
    for (const x of ses.tabs) tabs.push(mk({ url: x.url || "", title: x.title || "", priv: false, group: gOf(x.group) ? x.group : null, home: !x.url }));
    made = true;
    await activate(tabs[Math.min(ses.active || 0, tabs.length - 1)].id);
  }
  if (first) newTab(first); else if (!made) newTab("");
  renderGroupBoxes();
})();
