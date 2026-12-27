// Tabs, history, bookmarks and everything that decides what a page may do (Browser.kt, Permissions.kt, MemoryManager.kt).
import webview from '@ohos.web.webview';
import hidebug from '@ohos.hidebug';
import i18n from '@ohos.i18n';
import componentSnapshot from '@ohos.arkui.componentSnapshot';
import image from '@ohos.multimedia.image';
import { BusinessError } from '@ohos.base';
import { suspiciousAddress } from '../core/Antivirus';
import { acceptLanguage, findLang } from '../core/Engines';
import { Saved } from '../core/Library';
import { escapeHtml } from '../core/Text';
import { applyLanguage, applySafeSearch, blockerOffFor, display, fragile, hostOf, isBareWord, isWeb, originOf, resolveInput, searchQuery, stripTracking,
  trimWww } from '../core/Urls';
import { Login } from '../core/Logins';
import { errorPage, Failure } from '../web/Kind';
import { fillCall, keepPrivate, parseTranslation, sameLanguage, translateCall } from '../web/PageScripts';
import { langName } from '../core/Engines';
import { Files } from '../native/Files';
import { Net } from '../native/Net';
import { Choice, SiteKind } from '../native/Prefs';
import { BackgroundPlay, Sys } from '../native/Sys';
import { Air } from './Air';
import { Tab, TabGroup } from './Tab';
import { Ask, Bar, MenuEntry, SiteAsk, Ui } from './Ui';

export const MEMORY_STEP: number = 128;
export const MEMORY_MIN: number = 512;
const DESKTOP_AGENT = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36';

class SavedList {
  list: Saved[] = [];
  private timer: number = -1;

  private path: string;
  private max: number;

  constructor(path: string, max: number) {
    this.path = path;
    this.max = max;
    const t = Files.read(path);
    if (t) {
      try {
        this.list = (JSON.parse(t) as Saved[]).filter((s: Saved) => typeof s.url === 'string');
      } catch (e) {
        Files.write(path + '.bad', t);
      }
    }
  }

  save(): void {
    if (this.list.length > this.max) {
      this.list = this.list.slice(0, this.max);
    }
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.flush(), 800);
  }

  flush(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
      Files.write(this.path, JSON.stringify(this.list));
    }
  }
}

interface SessionFile {
  urls: string[];
  active: number;
}

interface PageMessage {
  m: string;
  host?: string;
  user?: string;
  pass?: string;
  title?: string;
  body?: string;
  tag?: string;
  manifest?: string;
  lang?: string;
  id?: number;
  texts?: string[];
}

export class Browser {
  tabs: Tab[] = [];
  groups: TabGroup[] = [];
  closed: Saved[] = [];
  privateMode: boolean = false;
  activeId: number = -1;
  agent: string = '';
  private historyFile: SavedList = new SavedList(`${Files.root}/data/history.json`, 3000);
  private bookmarkFile: SavedList = new SavedList(`${Files.root}/data/bookmarks.json`, 5000);
  private nextId: number = 1;
  private nextGroup: number = 1;
  private lastActive: Map<boolean, number> = new Map<boolean, number>();
  private icons: Map<string, string> = new Map<string, string>();
  private refused: Map<string, number> = new Map<string, number>();
  private trusted: Set<string> = new Set<string>();
  private memoryTimer: number = -1;
  private lastCacheClear: number = 0;
  private exitFull: (() => void) | null = null;

  constructor() {
    Files.mkdir(`${Files.root}/icons`);
  }

  get history(): Saved[] { return this.historyFile.list; }
  get bookmarks(): Saved[] { return this.bookmarkFile.list; }

  // ---- starting and stopping

  begin(first: string): void {
    AppStorage.setOrCreate<number>('zoom', Air.prefs.zoom);
    this.applySettings();
    if (Air.prefs.clearOnExit) {
      this.clearSiteData(true, false);
    }
    if (first) {
      this.newTab(first);
    } else if (!Air.prefs.restoreTabs || !this.restoreSession()) {
      this.newTab();
    }
    clearInterval(this.memoryTimer);
    this.memoryTimer = setInterval(() => this.enforceMemory(), 4000);
  }

  saveSession(): void {
    if (!Air.prefs.restoreTabs) {
      Air.prefs.session = '';
      return;
    }
    const open = this.tabs.filter((t: Tab) => !t.isPrivate && !t.home && isWeb(t.url));
    // The most recent ones, in the order they stand.
    const keep = open.slice().sort((a: Tab, b: Tab) => b.lastUsed - a.lastUsed).slice(0, 5);
    const list = open.filter((t: Tab) => keep.indexOf(t) >= 0);
    const o: SessionFile = { urls: list.map((t: Tab) => t.url), active: list.findIndex((t: Tab) => t.id === this.activeId) };
    Air.prefs.session = list.length > 0 ? JSON.stringify(o) : '';
  }

  private restoreSession(): boolean {
    try {
      const o = JSON.parse(Air.prefs.session) as SessionFile;
      if (o.urls.length === 0) {
        return false;
      }
      const made = o.urls.slice(0, 5).map((u: string) => {
        const t = new Tab(this.nextId++, false);
        t.url = u;
        t.home = false;
        t.desktop = Air.prefs.desktop;
        t.icon = this.iconFor(hostOf(u));
        return t;
      });
      this.tabs = made;
      // Only the one on screen loads now; the others wait until you open them.
      this.select(made[o.active >= 0 && o.active < made.length ? o.active : 0]);
      return true;
    } catch (e) {
      return false;
    }
  }

  flush(): void {
    this.historyFile.flush();
    this.bookmarkFile.flush();
  }

  /** Settings that hold for the whole engine. */
  applySettings(): void {
    const p = Air.prefs;
    try {
      webview.WebviewController.setWebDebuggingAccess(false);
      webview.WebCookieManager.putAcceptCookieEnabled(p.cookieMode !== 3);
      // Telling trackers from other sites needs the engine's own list (HarmonyOS 5). Before that, all third parties are kept out.
      webview.WebCookieManager.putAcceptThirdPartyCookieEnabled(p.cookieMode === 0 || (p.cookieMode === 1 && Sys.api >= 12));
    } catch (e) {
      // The engine starts with the first web view.
    }
    this.tabs.forEach((t: Tab) => this.applyTo(t));
  }

  /** Settings that belong to one web view. */
  applyTo(t: Tab): void {
    if (!t.attached) {
      return;
    }
    const p = Air.prefs;
    try {
      if (Sys.api >= 11) {
        t.controller.enableSafeBrowsing(p.safeBrowsing);
      }
      if (Sys.api >= 12) {
        t.controller.enableIntelligentTrackingPrevention(p.cookieMode >= 1 || (p.adBlock && p.adLevel >= 2));
      }
      t.controller.setCustomUserAgent(t.desktop || this.wantsDesktop(t.url) ? DESKTOP_AGENT : this.agent);
      t.controller.setAudioMuted(t.muted);
    } catch (e) {
      // Closed in the meantime.
    }
  }

  /** The Chrome Web Store shows its extensions to computers only, and video-call sites (Meet, Zoom, Teams...) work in full only on the desktop version. */
  private wantsDesktop(url: string): boolean {
    const h = hostOf(url);
    if (h === 'chromewebstore.google.com') {
      return true;
    }
    const calls = ['meet.google.com', 'zoom.us', 'zoom.com', 'teams.microsoft.com', 'teams.live.com', 'whereby.com', 'webex.com', 'meet.jit.si',
      'gotomeeting.com', 'bluejeans.com'];
    return calls.some((c: string) => h === c || h.endsWith(`.${c}`));
  }

  // ---- tabs

  modeTabs(): Tab[] {
    return this.tabs.filter((t: Tab) => t.isPrivate === this.privateMode);
  }

  active(): Tab | undefined {
    return this.tab(this.activeId);
  }

  tab(id: number): Tab | undefined {
    return this.tabs.find((t: Tab) => t.id === id);
  }

  newTab(input: string = '', isPrivate: boolean = this.privateMode, select: boolean = true): Tab {
    const t = new Tab(this.nextId++, isPrivate);
    t.desktop = Air.prefs.desktop;
    this.tabs = this.tabs.concat([t]);
    Air.ext.host.tabCreated(t.id);
    if (select) {
      this.select(t);
    }
    if (input) {
      this.load(t, input);
    }
    Ui.bump();
    return t;
  }

  /** A window a page opened. The engine fills it. */
  popup(from: Tab, url: string): Tab {
    const t = new Tab(this.nextId++, from.isPrivate);
    t.desktop = from.desktop;
    t.popup = true;
    t.home = false;
    t.live = true;
    t.url = url;
    const at = this.tabs.indexOf(from);
    this.tabs = this.tabs.slice(0, at + 1).concat([t], this.tabs.slice(at + 1));
    Air.ext.host.tabCreated(t.id);
    this.select(t);
    return t;
  }

  select(t: Tab): void {
    const now = Date.now();
    const old = this.active();
    if (old && old !== t) {
      old.lastUsed = now;
      this.snap(old);
      Ui.showBar(null);
      Ui.finding = false;
      if (old.attached) {
        try {
          old.controller.onInactive();
        } catch (e) {
          // Just closed.
        }
      }
    }
    this.activeId = t.id;
    t.lastUsed = now;
    this.lastActive.set(t.isPrivate, t.id);
    this.privateMode = t.isPrivate;
    this.wake(t);
    if (t.attached) {
      try {
        t.controller.onActive();
      } catch (e) {
        // Being made.
      }
    }
    Sys.privacy(t.isPrivate && Air.prefs.secureTabs);
    this.trim(2);
    Air.ext.host.tabActivated(t.id);
    Ui.bump();
  }

  close(t: Tab): void {
    const index = this.tabs.indexOf(t);
    if (index < 0) {
      return;
    }
    if (!t.isPrivate && !t.home && isWeb(t.url)) {
      this.closed = [{ title: t.label(), url: t.url, time: Date.now() } as Saved].concat(this.closed).slice(0, 20);
    }
    const wasActive = t.id === this.activeId;
    this.drop(t);
    if (wasActive) {
      const same = this.modeTabs();
      const next = same.find((x: Tab) => x.id === this.lastActive.get(this.privateMode)) ?? same[Math.min(index, same.length - 1)];
      if (next) {
        this.select(next);
      } else {
        this.activeId = -1;
        this.noTabs();
      }
    }
    Ui.bump();
  }

  private drop(t: Tab): void {
    t.live = false;
    t.attached = false;
    t.audible = false;
    t.held = false;
    t.thumb = null;
    this.tabs = this.tabs.filter((x: Tab) => x !== t);
    this.pruneGroups();
    Ui.dropSite(t.id);
    Air.ext.host.tabRemoved(t.id);
    this.sound();
    if (t.isPrivate && Sys.api >= 11 && !this.tabs.some((x: Tab) => x.isPrivate)) {
      // The last private tab is gone: nothing of it stays behind.
      try {
        webview.WebCookieManager.clearAllCookiesSync(true);
        webview.WebStorage.deleteAllData(true);
      } catch (e) {
        // There was nothing.
      }
    }
  }

  closeAllInMode(): void {
    this.modeTabs().forEach((t: Tab) => this.drop(t));
    this.activeId = -1;
    this.noTabs();
    Ui.bump();
  }

  /** The last tab was closed: the tab view opens, which offers a new one. */
  private noTabs(): void {
    Ui.closeLayers();
    Ui.overview = true;
  }

  reopenClosed(item: Saved | undefined = this.closed[0]): void {
    if (item) {
      this.closed = this.closed.filter((x: Saved) => x !== item);
      this.newTab(item.url, false);
    }
  }

  setMode(isPrivate: boolean): void {
    if (isPrivate === this.privateMode) {
      return;
    }
    this.privateMode = isPrivate;
    const same = this.modeTabs();
    const t = same.find((x: Tab) => x.id === this.lastActive.get(isPrivate)) ?? same[0];
    if (t) {
      this.select(t);
    } else {
      this.newTab('', isPrivate);
    }
  }

  move(t: Tab, to: number): void {
    const rest = this.tabs.filter((x: Tab) => x !== t);
    this.tabs = rest.slice(0, to).concat([t], rest.slice(to));
    Ui.bump();
  }

  // ---- groups

  groupOf(t: Tab): TabGroup | undefined {
    return t.group === 0 ? undefined : this.groups.find((g: TabGroup) => g.id === t.group);
  }

  newGroup(t: Tab): TabGroup {
    const g = new TabGroup(this.nextGroup++);
    this.groups = this.groups.concat([g]);
    this.putInGroup(t, g);
    return g;
  }

  putInGroup(t: Tab, g: TabGroup | null): void {
    t.group = g ? g.id : 0;
    if (g) {
      // Tabs of a group stand together.
      const rest = this.tabs.filter((x: Tab) => x !== t);
      let last = -1;
      rest.forEach((x: Tab, i: number) => {
        if (x.group === g.id) {
          last = i;
        }
      });
      if (last >= 0) {
        this.tabs = rest.slice(0, last + 1).concat([t], rest.slice(last + 1));
      }
    }
    this.pruneGroups();
    Ui.bump();
  }

  ungroup(g: TabGroup): void {
    this.tabs.filter((t: Tab) => t.group === g.id).forEach((t: Tab) => {
      t.group = 0;
    });
    this.pruneGroups();
    Ui.bump();
  }

  closeGroup(g: TabGroup): void {
    this.tabs.filter((t: Tab) => t.group === g.id).forEach((t: Tab) => this.close(t));
  }

  private pruneGroups(): void {
    this.groups = this.groups.filter((g: TabGroup) => this.tabs.some((t: Tab) => t.group === g.id));
  }

  // ---- going places

  load(t: Tab, input: string, typed: boolean = false): void {
    const p = Air.prefs;
    const url = resolveInput(input, p.safeSearch, p.searchEngine, p.customEngine, p.directSearch);
    if (!url) {
      return;
    }
    t.landedHost = '';
    t.lookingUp = false;
    if (typed && isWeb(url)) {
      const h = hostOf(url);
      if (isBareWord(input) && p.directSearch && h === 'duckduckgo.com') {
        t.lookingUp = true;
      } else if (!searchQuery(url) && h) {
        t.landedHost = h;
      }
    }
    this.go(t, url);
  }

  /** Opens an address after the checks every navigation gets. */
  go(t: Tab, url: string): void {
    const wanted = this.prepare(t, url, true);
    if (!wanted) {
      return;
    }
    t.home = false;
    t.parkedHome = false;
    t.url = wanted;
    t.title = '';
    t.failed = '';
    t.icon = this.iconFor(hostOf(wanted));
    t.js = Air.sites.js(hostOf(wanted));
    t.gesture = Air.sites.get(SiteKind.AUTOPLAY, hostOf(wanted)) === Choice.BLOCK;
    if (t.attached) {
      this.applyTo(t);
      this.open(t, wanted);
    } else {
      t.pending = wanted;
      t.live = true;
    }
    Ui.bump();
  }

  /** Called when the web view exists. */
  attachedTo(t: Tab): void {
    t.attached = true;
    if (!this.agent) {
      try {
        this.agent = t.controller.getUserAgent();
        Net.agent = this.agent;
      } catch (e) {
        // Asked again with the next tab.
      }
      this.applySettings();
    }
    this.applyTo(t);
    if (t.pending) {
      const u = t.pending;
      t.pending = '';
      this.open(t, u);
    }
  }

  private open(t: Tab, url: string): void {
    const heads: webview.WebHeader[] = [];
    if (Air.prefs.language) {
      heads.push({ headerKey: 'Accept-Language', headerValue: acceptLanguage(Air.prefs.language) });
    }
    if (Air.prefs.gpc) {
      heads.push({ headerKey: 'Sec-GPC', headerValue: '1' });
    }
    try {
      t.controller.loadUrl(url, heads);
    } catch (e) {
      console.error(`Air: loading failed: ${(e as BusinessError).code}`);
      this.fail(t, url, 'plain');
    }
  }

  /**
   * The checks for a page about to open: what the address should be instead, or '' to stay.
   * `direct` is true for something the person typed or tapped in Air itself.
   */
  prepare(t: Tab, url: string, direct: boolean, gesture: boolean = true, redirect: boolean = false): string {
    const p = Air.prefs;
    const low = url.toLowerCase();
    if (low.startsWith('javascript:') || low.startsWith('file:') || low.startsWith('resource:')) {
      return '';
    }
    if (low.startsWith('about:')) {
      if (low === 'about:blank') {
        return url;
      }
      Sys.toast('That page is not available.');
      return '';
    }
    if (low.startsWith('data:') || low.startsWith('blob:')) {
      return url;
    }
    if (!isWeb(url)) {
      if (p.blockExternal && !gesture) {
        Sys.toast('Blocked a page from opening another app.');
        return '';
      }
      this.external(url);
      return '';
    }
    if (Air.ext.host.resolve(url)) {
      return url;
    }
    const host = hostOf(url);
    if (redirect && !gesture && !direct && Air.sites.get(SiteKind.POPUPS, t.host) === Choice.BLOCK && host !== t.host) {
      Sys.toast('Blocked a redirect from ' + trimWww(t.host));
      return '';
    }
    if (p.antivirus && (gesture || direct) && !this.trusted.has(host)) {
      const why = suspiciousAddress(url);
      if (why) {
        Ui.confirm('Air Sentinel: this address looks fake', `${why}\n\nFake sites like this try to steal passwords and money.`, 'Open anyway', 'Go back', true)
          .then((yes: boolean) => {
            if (yes) {
              this.trusted.add(host);
              this.go(t, url);
            }
          });
        return '';
      }
    }
    let wanted = applyLanguage(applySafeSearch(url, p.safeSearch), p.language);
    if (p.stripTracking) {
      wanted = stripTracking(wanted);
    }
    if (p.httpsOnly && wanted.toLowerCase().startsWith('http://') && !/^http:\/\/(localhost|127\.|10\.|192\.168\.)/i.test(wanted)) {
      wanted = 'https' + wanted.substring(4);
      t.upgraded = wanted;
    }
    if (this.adsOn(wanted) && Air.ads.isAdPage(wanted)) {
      return '';
    }
    const o = Air.ext.host.request({ url: wanted, initiator: direct ? '' : t.url, type: 'main_frame', method: 'GET' }, t.id);
    if (o.kind === 'block') {
      Sys.toast('An extension blocked this page.');
      return '';
    }
    return (o.kind === 'redirect' || o.kind === 'upgrade') && o.url ? o.url : wanted;
  }

  /** Whether Air Block works on a page. */
  adsOn(url: string): boolean {
    return Air.prefs.adBlock && Air.sites.ads(hostOf(url)) && !blockerOffFor(url);
  }

  adLevel(url: string): number {
    return fragile(hostOf(url)) ? 0 : Air.prefs.adLevel;
  }

  private external(url: string): void {
    let target = url;
    if (/^intent:/i.test(url)) {
      // Android's own kind of link: only its web address is of use here.
      const m = /S\.browser_fallback_url=([^;]+)/.exec(url);
      if (m) {
        this.newTab(decodeURIComponent(m[1]));
        return;
      }
      const s = /;scheme=([a-z0-9+.-]+)/i.exec(url);
      target = (s ? s[1] : 'https') + ':' + url.substring(7).split('#Intent')[0];
      if (/^(javascript|file|data):/i.test(target)) {
        return;
      }
    }
    Sys.openExternal(target).then((ok: boolean) => {
      if (!ok) {
        Sys.toast('No app can open this link.');
      }
    });
  }

  back(t: Tab): void {
    if (t.canBack && !t.home) {
      t.controller.backward();
    } else if (!t.home) {
      this.goHome(t);
    }
  }

  forward(t: Tab): void {
    if (t.home && t.parkedHome) {
      t.home = false;
      t.parkedHome = false;
      Ui.bump();
    } else if (t.canForward) {
      t.controller.forward();
    }
  }

  canGoBack(t: Tab): boolean {
    return !t.home;
  }

  canGoForward(t: Tab): boolean {
    return t.home ? t.parkedHome : t.canForward;
  }

  goHome(t: Tab): void {
    if (!t.home) {
      t.home = true;
      t.parkedHome = true;
      Ui.bump();
    }
  }

  reload(t: Tab): void {
    if (t.home || !t.attached) {
      return;
    }
    if (t.loading) {
      t.controller.stop();
      this.finished(t);
    } else if (t.failed) {
      this.go(t, t.failed);
    } else {
      t.controller.refresh();
    }
  }

  setDesktop(on: boolean): void {
    Air.prefs.desktop = on;
    this.tabs.forEach((t: Tab) => {
      t.desktop = on;
      this.applyTo(t);
    });
    const t = this.active();
    if (t && !t.home && t.attached) {
      t.controller.refresh();
    }
    Ui.bump();
  }

  mute(t: Tab, on: boolean): void {
    t.muted = on;
    this.applyTo(t);
    Ui.bump();
  }

  setZoom(percent: number): void {
    Air.prefs.zoom = percent;
    AppStorage.setOrCreate<number>('zoom', Air.prefs.zoom);
    Ui.bump();
  }

  /** The page layout size. Text size goes through the web view itself. */
  applyZoom(t: Tab): void {
    const fit = Air.prefs.pageFit;
    if (t.attached && !t.home) {
      this.run(t, `document.documentElement&&(document.documentElement.style.zoom=${fit === 100 ? '""' : JSON.stringify(fit + '%')})`);
    }
  }

  run(t: Tab, code: string): Promise<string> {
    if (!t.attached) {
      return Promise.resolve('');
    }
    try {
      return t.controller.runJavaScript(code).catch(() => '');
    } catch (e) {
      return Promise.resolve('');
    }
  }

  // ---- what the web view reports

  started(t: Tab, url: string): void {
    if (!url || url === 'about:blank') {
      return;
    }
    const newHost = hostOf(url);
    const hostChanged = newHost !== t.host;
    t.loading = true;
    t.progress = 5;
    t.blocked = 0;
    t.manifest = '';
    t.isApp = false;
    t.lang = '';
    t.translated = false;
    if (t.failed !== url) {
      t.failed = '';
    }
    Ui.dropSite(t.id);
    if (Ui.bar && Ui.bar.tab === t.id && Ui.bar.kind !== 'save') {
      Ui.showBar(null);
    }
    if (t.lookingUp && isWeb(url) && newHost !== 'duckduckgo.com' && newHost !== 'html.duckduckgo.com') {
      t.lookingUp = false;
      t.landedHost = newHost;
    }
    t.url = url;
    if (hostChanged) {
      t.icon = this.iconFor(newHost);
      this.fetchIcon(t);
    }
    Air.ext.host.tabUpdated(t.id, { 'status': 'loading', 'url': url } as Record<string, Object>);
    Air.ext.host.navigation('onCommitted', t.id, url);
    Ui.bump();
  }

  /** The address changed without a new page (or the history moved). */
  moved(t: Tab, url: string): void {
    this.syncSteps(t);
    if (!url || url === 'about:blank' || url === t.url) {
      return;
    }
    t.url = url;
    Air.ext.host.tabUpdated(t.id, { 'url': url } as Record<string, Object>);
    this.record(t);
    Ui.bump();
  }

  private syncSteps(t: Tab): void {
    try {
      t.canBack = t.controller.accessBackward();
      t.canForward = t.controller.accessForward();
    } catch (e) {
      t.canBack = false;
      t.canForward = false;
    }
  }

  finished(t: Tab): void {
    if (!t.loading) {
      return;
    }
    t.loading = false;
    t.progress = 100;
    this.syncSteps(t);
    if (!t.failed) {
      this.record(t);
    }
    if (Air.prefs.pageFit !== 100) {
      this.applyZoom(t);
    }
    Air.ext.host.tabUpdated(t.id, { 'status': 'complete' } as Record<string, Object>);
    Air.ext.host.navigation('onCompleted', t.id, t.url);
    this.offerTranslation(t);
    Ui.bump();
  }

  titled(t: Tab, title: string): void {
    if (t.failed || !title) {
      return;
    }
    t.title = title;
    this.record(t);
    Air.ext.host.tabUpdated(t.id, { 'title': title } as Record<string, Object>);
    this.sound();
    Ui.bump();
  }

  fail(t: Tab, url: string, why: Failure): void {
    const kind = why === 'plain' && t.upgraded === url ? 'https' : why;
    t.failed = url;
    t.url = url;
    t.title = '';
    try {
      t.controller.loadData(errorPage(url, kind, escapeHtml), 'text/html', 'UTF-8', url, url);
    } catch (e) {
      // Closed in the meantime.
    }
    t.loading = false;
    Ui.bump();
  }

  /** The page's process ended. The tab gets a new web view and loads again. */
  crashed(t: Tab): void {
    const mine = t.id === this.activeId;
    this.sleep(t);
    if (mine) {
      this.wake(t);
      Sys.toast('The page stopped and was opened again.');
    }
    Ui.bump();
  }

  private record(t: Tab): void {
    if (t.isPrivate || !isWeb(t.url) || Air.ext.host.resolve(t.url)) {
      return;
    }
    const title = t.title ? t.title : display(t.url);
    const top = this.history[0];
    if (top && top.url === t.url) {
      top.title = title;
    } else {
      this.history.unshift({ title: title, url: t.url, time: Date.now() });
    }
    this.historyFile.save();
  }

  clearHistory(since: number): void {
    this.historyFile.list = since <= 0 ? [] : this.history.filter((s: Saved) => s.time < since);
    this.historyFile.save();
    this.historyFile.flush();
    Ui.bump();
  }

  removeHistory(url: string, from: number = 0, to: number = Number.MAX_SAFE_INTEGER): void {
    this.historyFile.list = this.history.filter((s: Saved) => (url && s.url !== url) || s.time < from || s.time > to);
    this.historyFile.save();
    Ui.bump();
  }

  addHistory(list: Saved[]): number {
    const have = new Set<string>(this.history.map((s: Saved) => s.url + s.time));
    const fresh = list.filter((s: Saved) => !have.has(s.url + s.time));
    this.historyFile.list = this.history.concat(fresh).sort((a: Saved, b: Saved) => b.time - a.time);
    this.historyFile.save();
    return Math.min(fresh.length, 3000);
  }

  // ---- bookmarks

  isBookmarked(url: string): boolean {
    return this.bookmarks.some((b: Saved) => b.url === url);
  }

  addBookmarks(list: Saved[]): number {
    const have = new Set<string>(this.bookmarks.map((b: Saved) => b.url));
    const fresh = list.filter((b: Saved) => {
      const isNew = !have.has(b.url);
      have.add(b.url);
      return isNew;
    });
    this.bookmarkFile.list = this.bookmarks.concat(fresh);
    this.saveBookmarks();
    return fresh.length;
  }

  toggleBookmark(t: Tab): void {
    if (t.home || !isWeb(t.url)) {
      return;
    }
    if (this.isBookmarked(t.url)) {
      this.removeBookmark(t.url);
      Sys.toast('Bookmark removed');
    } else {
      this.bookmarkFile.list = [{ title: t.title ? t.title : display(t.url), url: t.url, time: Date.now() } as Saved].concat(this.bookmarks);
      this.saveBookmarks();
      Sys.toast('Bookmark added');
    }
  }

  removeBookmark(url: string): void {
    this.bookmarkFile.list = this.bookmarks.filter((b: Saved) => b.url !== url);
    this.saveBookmarks();
  }

  saveBookmarks(): void {
    this.bookmarkFile.save();
    Air.ext.widget();
    Ui.bump();
  }

  // ---- favicons

  iconFor(host: string): string {
    const h = trimWww(host);
    const known = this.icons.get(h);
    if (known !== undefined) {
      return known;
    }
    const path = `${Files.root}/icons/${h.replace(/[^a-z0-9.-]/gi, '_')}.png`;
    const uri = h && Files.exists(path) ? 'file://' + path : '';
    this.icons.set(h, uri);
    return uri;
  }

  private setIcon(host: string, uri: string): void {
    this.icons.set(trimWww(host), uri);
    this.tabs.forEach((t: Tab) => {
      if (trimWww(t.host) === trimWww(host) && !t.isPrivate) {
        t.icon = uri;
      }
    });
    Ui.bump();
  }

  /** What the page itself gave as its icon. */
  async gotIcon(t: Tab, map: image.PixelMap): Promise<void> {
    if (t.isPrivate || !isWeb(t.url)) {
      return;
    }
    const host = t.host;
    try {
      const packer = image.createImagePacker();
      const data = await packer.packing(map, { format: 'image/png', quality: 100 });
      packer.release();
      const path = `${Files.root}/icons/${trimWww(host).replace(/[^a-z0-9.-]/gi, '_')}.png`;
      if (Files.write(path, data)) {
        this.setIcon(host, 'file://' + path);
      }
    } catch (e) {
      // The next visit tries again.
    }
  }

  private async fetchIcon(t: Tab): Promise<void> {
    if (t.isPrivate || !isWeb(t.url) || this.iconFor(t.host) || Air.ext.host.resolve(t.url)) {
      return;
    }
    const host = t.host;
    for (const src of [`${originOf(t.url)}/favicon.ico`, `https://icons.duckduckgo.com/ip3/${host}.ico`]) {
      try {
        const r = await Net.send(src, 'GET', {}, null, 5000);
        if (this.iconFor(host)) {
          return;
        }
        if (r.status === 200 && r.body.length > 60) {
          const source = image.createImageSource(r.body.slice().buffer as ArrayBuffer);
          const map = await source.createPixelMap({ desiredSize: { width: 48, height: 48 } });
          source.release();
          const probe = new Tab(0, false);
          probe.url = `https://${host}/`;
          await this.gotIcon(probe, map);
          map.release();
          return;
        }
      } catch (e) {
        // On to the next place.
      }
    }
  }

  // ---- memory

  /** A small picture for the tab view. */
  async snap(t: Tab): Promise<void> {
    if (t.home || !t.attached || (t.isPrivate && Air.prefs.secureTabs)) {
      return;
    }
    try {
      const map = await componentSnapshot.get('web' + t.id);
      const info = await map.getImageInfo();
      const scale = 360 / Math.max(1, info.size.width);
      if (scale < 1) {
        await map.scale(scale, scale);
      }
      const old = t.thumb;
      t.thumb = map;
      if (old) {
        setTimeout(() => old.release(), 1000);
      }
      Ui.bump();
    } catch (e) {
      // Shown without a picture.
    }
  }

  sleep(t: Tab): void {
    t.live = false;
    t.attached = false;
    t.audible = false;
    t.held = false;
    t.loading = false;
    t.popup = false;
    t.canBack = false;
    t.canForward = false;
    t.pending = '';
    Ui.dropSite(t.id);
    Air.ext.host.webGone(t.id);
  }

  wake(t: Tab): void {
    if (t.live || t.home || !t.url) {
      return;
    }
    t.controller = new webview.WebviewController();
    t.generation++;
    t.pending = t.failed ? t.failed : t.url;
    t.js = Air.sites.js(t.host);
    t.live = true;
  }

  private sleepers(): Tab[] {
    return this.tabs.filter((t: Tab) => t.id !== this.activeId && !t.home && t.live && !t.loading && !t.audible && !t.held)
      .sort((a: Tab, b: Tab) => a.lastUsed - b.lastUsed);
  }

  /** Only a couple of pages in the background stay loaded. */
  trim(keep: number): void {
    const l = this.sleepers();
    l.slice(0, Math.max(0, l.length - keep)).forEach((t: Tab) => this.sleep(t));
    Ui.bump();
  }

  liveTabs(): number {
    return this.tabs.filter((t: Tab) => !t.home && t.live).length;
  }

  private totalMb: number = -1;

  /** The phone's memory, or 0 when the system does not say. */
  deviceMb(): number {
    if (this.totalMb < 0) {
      this.totalMb = 0;
      try {
        const m = Sys.api >= 12 ? null : /MemTotal:\s*(\d+)/.exec(Files.read('/proc/meminfo'));
        this.totalMb = Sys.api >= 12 ? Math.round(Number(hidebug.getSystemMemInfo().totalMem) / 1024) : m ? Math.round(Number(m[1]) / 1024) : 0;
      } catch (e) {
        this.totalMb = 0;
      }
    }
    return this.totalMb;
  }

  maxLimitMb(): number {
    return Math.max(MEMORY_MIN + MEMORY_STEP, Math.floor((this.deviceMb() ? this.deviceMb() : 4096) * 0.6 / MEMORY_STEP) * MEMORY_STEP);
  }

  limitMb(): number {
    return Math.max(MEMORY_MIN, Math.min(this.maxLimitMb(), Math.floor(Air.prefs.ramLimitMb / MEMORY_STEP) * MEMORY_STEP));
  }

  usedMb(): number {
    try {
      return Math.round(Number(hidebug.getPss()) / 1024);
    } catch (e) {
      return 0;
    }
  }

  enforceMemory(): void {
    if (!Air.prefs.ramLimitOn || this.usedMb() <= this.limitMb()) {
      return;
    }
    const l = this.sleepers();
    if (l.length > 0) {
      this.sleep(l[0]);
      Ui.bump();
    } else if (Date.now() - this.lastCacheClear > 60000) {
      this.lastCacheClear = Date.now();
      this.clearSiteData(false, true);
    }
  }

  freeMemory(): void {
    this.trim(0);
    this.clearSiteData(false, true);
  }

  // ---- clearing

  clearSiteData(cookies: boolean, cache: boolean): void {
    try {
      if (cookies) {
        if (Sys.api >= 11) {
          webview.WebCookieManager.clearAllCookiesSync();
        } else {
          webview.WebCookieManager.deleteEntireCookie();
        }
        webview.WebStorage.deleteAllData();
        webview.GeolocationPermissions.deleteAllGeolocation();
        webview.WebDataBase.deleteHttpAuthCredentials();
      }
      const t = this.tabs.find((x: Tab) => x.attached);
      if (cache && t) {
        t.controller.removeCache(true);
      }
    } catch (e) {
      console.error(`Air: clearing: ${(e as BusinessError).code}`);
    }
  }

  /** Everything one site keeps here. */
  async shred(t: Tab): Promise<void> {
    const host = t.host;
    const url = t.url;
    await this.run(t, 'try{localStorage.clear();sessionStorage.clear();if(window.caches)caches.keys().then(function(k){k.forEach(function(n){caches.delete(n)})});' +
      'if(indexedDB.databases)indexedDB.databases().then(function(l){l.forEach(function(d){indexedDB.deleteDatabase(d.name)})});' +
      'if(navigator.serviceWorker)navigator.serviceWorker.getRegistrations().then(function(l){l.forEach(function(r){r.unregister()})})}catch(e){}');
    const names = this.cookies(url).split(';').map((c: string) => c.split('=')[0].trim()).filter((n: string) => n.length > 0);
    const parts = host.split('.');
    for (const n of names) {
      const gone = `${n}=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT`;
      this.setCookie(url, gone);
      for (let i = 0; i < parts.length - 1; i++) {
        this.setCookie(url, `${gone}; Domain=${parts.slice(i).join('.')}`);
      }
    }
    try {
      webview.WebStorage.deleteOrigin(originOf(url));
    } catch (e) {
      // It kept nothing there.
    }
    Air.sites.reset(host);
    if (t.attached) {
      t.controller.removeCache(true);
      t.controller.refresh();
    }
    Sys.toast('Shredded data for ' + trimWww(host));
  }

  cookies(url: string): string {
    try {
      return Sys.api >= 11 ? webview.WebCookieManager.fetchCookieSync(url) : webview.WebCookieManager.getCookie(url);
    } catch (e) {
      return '';
    }
  }

  setCookie(url: string, value: string): void {
    try {
      if (Sys.api >= 11) {
        webview.WebCookieManager.configCookieSync(url, value);
      } else {
        webview.WebCookieManager.setCookie(url, value);
      }
    } catch (e) {
      // Not a cookie the engine takes.
    }
  }

  // ---- sound in the background

  /** The island wants to know when something starts or stops playing. */
  heard: () => void = () => {};

  sound(): void {
    this.heard();
    const t = this.tabs.find((x: Tab) => x.audible && !x.muted) ?? this.tabs.find((x: Tab) => x.held);
    const on = Air.prefs.bgPlay && t !== undefined;
    BackgroundPlay.update(on, t ? (t.isPrivate ? 'Private tab' : t.label()) : '', t && !t.isPrivate ? trimWww(t.host) : '', t ? t.audible : false,
      (play: boolean) => this.playSound(play));
  }

  /** Play and pause from outside the page: the lock screen, the island. */
  playSound(play: boolean): void {
    const now = this.tabs.find((x: Tab) => x.audible && !x.muted) ?? this.tabs.find((x: Tab) => x.held);
    if (now) {
      this.playTab(now, play);
    }
  }

  playTab(now: Tab, play: boolean): void {
    now.held = !play;
    this.run(now, `(function(){var l=document.querySelectorAll('video,audio');for(var i=0;i<l.length;i++){${play ?
      'if(l[i].__airHeld){l[i].__airHeld=false;l[i].play();}' : 'if(!l[i].paused){l[i].__airHeld=true;l[i].pause();}'}}})()`);
    this.sound();
  }

  // ---- full screen

  enterFull(t: Tab, exit: () => void, video: boolean): void {
    if (t.id !== this.activeId) {
      exit();
      return;
    }
    this.exitFull = exit;
    Ui.full = true;
    Ui.closeLayers();
    Sys.bars(false);
    if (video) {
      Sys.rotateFor(true);
    }
    Ui.bump();
  }

  leaveFull(ask: boolean): void {
    if (!Ui.full) {
      return;
    }
    const f = this.exitFull;
    this.exitFull = null;
    Ui.full = false;
    Sys.bars(true);
    Sys.rotateFor(false);
    if (ask && f) {
      f();
    }
    Ui.bump();
  }

  // ---- permissions

  private guarded(host: string, what: string, allowed: boolean): boolean {
    if (!Air.prefs.antivirus) {
      return false;
    }
    if (suspiciousAddress('https://' + host)) {
      return true;
    }
    return !allowed && (this.refused.get(host + '|' + what) ?? 0) >= 3;
  }

  private askSite(t: Tab, host: string, what: string, icon: Resource, answer: (allow: boolean, remember: boolean) => void): void {
    Ui.askSite(new SiteAsk(t.id, host, what, icon, (allow: boolean, remember: boolean) => {
      if (!allow && !remember) {
        const k = host + '|' + what;
        this.refused.set(k, (this.refused.get(k) ?? 0) + 1);
      }
      answer(allow, remember);
    }));
  }

  askLocation(t: Tab, origin: string, answer: (ok: boolean) => void): void {
    const host = hostOf(origin);
    const what = 'Use your location';
    const v = Air.sites.get(SiteKind.LOCATION, host);
    const grant = async (): Promise<void> => {
      answer(await Sys.allow(['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION']));
    };
    if (v === Choice.BLOCK || (v === Choice.ASK && !Air.prefs.askLocation) || this.guarded(host, what, v === Choice.ALLOW)) {
      answer(false);
    } else if (v === Choice.ALLOW) {
      grant();
    } else {
      this.askSite(t, host, what, $r('app.media.ic_pin'), (allow: boolean, remember: boolean) => {
        if (remember && this.tab(t.id) && t.host === host) {
          Air.sites.set(SiteKind.LOCATION, host, allow ? Choice.ALLOW : Choice.BLOCK);
        }
        if (allow) {
          grant();
        } else {
          answer(false);
        }
      });
    }
  }

  askMedia(t: Tab, origin: string, video: boolean, audio: boolean, answer: (ok: boolean) => void): void {
    const host = hostOf(origin);
    const cam = Air.sites.get(SiteKind.CAMERA, host);
    const mic = Air.sites.get(SiteKind.MIC, host);
    const allowed = (!video || cam === Choice.ALLOW) && (!audio || mic === Choice.ALLOW);
    const thing = video && audio ? 'camera and microphone' : video ? 'camera' : 'microphone';
    const what = 'Use your ' + thing;
    const grant = async (): Promise<void> => {
      let ok = true;
      if (video) {
        ok = await Sys.allow(['ohos.permission.CAMERA']);
      }
      if (ok && audio) {
        ok = await Sys.allow(['ohos.permission.MICROPHONE']);
      }
      if (!ok && await Ui.confirm(`Air can\'t use the ${thing}`, `HarmonyOS has turned it off for Air. You can allow it in the system\'s settings.`, 'Open settings')) {
        Sys.openAppSettings();
      }
      answer(ok);
    };
    if ((video && cam === Choice.BLOCK) || (audio && mic === Choice.BLOCK) || (!allowed && !Air.prefs.askMedia) || this.guarded(host, what, allowed)) {
      answer(false);
    } else if (allowed) {
      grant();
    } else {
      this.askSite(t, host, what, video ? $r('app.media.ic_camera') : $r('app.media.ic_mic'), (allow: boolean, remember: boolean) => {
        if (remember) {
          const v = allow ? Choice.ALLOW : Choice.BLOCK;
          if (video) {
            Air.sites.set(SiteKind.CAMERA, host, v);
          }
          if (audio) {
            Air.sites.set(SiteKind.MIC, host, v);
          }
        }
        if (allow) {
          grant();
        } else {
          answer(false);
        }
      });
    }
  }

  askDrm(t: Tab, origin: string, answer: (ok: boolean) => void): void {
    const host = hostOf(origin);
    const v = Air.sites.get(SiteKind.DRM, host);
    if (v !== Choice.ASK) {
      answer(v === Choice.ALLOW);
      return;
    }
    this.askSite(t, host, 'Play protected content', $r('app.media.ic_lock'), (allow: boolean, remember: boolean) => {
      if (remember) {
        Air.sites.set(SiteKind.DRM, host, allow ? Choice.ALLOW : Choice.BLOCK);
      }
      answer(allow);
    });
  }

  private noteState(host: string): number {
    const v = Air.sites.get(SiteKind.NOTIFY, host);
    return !Air.prefs.siteNotifications ? Choice.BLOCK : v;
  }

  private askNotify(t: Tab): void {
    const host = t.host;
    const what = 'Show notifications';
    const tell = (v: number) => {
      this.sessionNotes.set(host, v);
      this.run(t, 'window.dispatchEvent(new Event("airnotify"))');
    };
    if (!Air.prefs.siteNotifications || this.guarded(host, what, false)) {
      tell(Choice.BLOCK);
      return;
    }
    this.askSite(t, host, what, $r('app.media.ic_bell'), async (allow: boolean, remember: boolean) => {
      const ok = allow && await Sys.mayNotify();
      if (remember) {
        Air.sites.set(SiteKind.NOTIFY, host, ok ? Choice.ALLOW : Choice.BLOCK);
      }
      tell(ok ? Choice.ALLOW : Choice.BLOCK);
    });
  }

  private sessionNotes: Map<string, number> = new Map<string, number>();

  // ---- messages from Air's own page script

  /** `frame` is where the call came from, when the engine can say. */
  message(t: Tab, json: string, frame: string): string {
    let q: PageMessage;
    try {
      q = JSON.parse(json) as PageMessage;
    } catch (e) {
      return '';
    }
    const p = Air.prefs;
    const inTop = !frame || originOf(frame) === originOf(t.url);
    const host = t.host;
    if (q.m === 'cfg') {
      const site = q.host ? q.host : host;
      const url = `https://${site}/`;
      const o: Record<string, string | number | boolean> = {
        'ads': this.adsOn(q.host ? url : t.url), 'level': this.adLevel(url), 'bg': p.bgPlay, 'gpc': p.gpc,
        'fp': p.fingerprint || (p.adBlock && p.adLevel >= 3), 'logins': p.savePasswords, 'notify': this.noteState(site)
      };
      return JSON.stringify(o);
    }
    if (!inTop) {
      return '';
    }
    switch (q.m) {
      case 'login':
        this.offerSave(t, q.user ? q.user : '', q.pass ? q.pass : '');
        break;
      case 'field':
        this.offerFill(t);
        break;
      case 'askNotify':
        this.askNotify(t);
        break;
      case 'notifyState': {
        const v = this.sessionNotes.get(host);
        return String(v !== undefined ? v : this.noteState(host));
      }
      case 'notify':
        if (!t.isPrivate && (this.noteState(host) === Choice.ALLOW || this.sessionNotes.get(host) === Choice.ALLOW)) {
          Sys.notify(3000 + this.hash(host + (q.tag ? q.tag : String(Date.now()))), String(q.title), `${String(q.body)}\n${trimWww(host)}`, t.url);
        }
        break;
      case 'page':
        t.manifest = q.manifest ? q.manifest : '';
        t.lang = q.lang ? q.lang : '';
        Ui.bump();
        break;
      case 'app':
        t.isApp = true;
        Ui.bump();
        break;
      case 'translate':
        if (t.translated && q.texts && q.id !== undefined) {
          this.translateBatch(t, q.id, q.texts);
        }
        break;
      default:
        break;
    }
    return '';
  }

  private hash(s: string): number {
    let h = 0;
    for (let i = 0; i < s.length; i++) {
      h = (h * 31 + s.charCodeAt(i)) % 60000;
    }
    return h;
  }

  // ---- passwords

  private offerSave(t: Tab, user: string, pass: string): void {
    const p = Air.prefs;
    const origin = originOf(t.url);
    const host = trimWww(t.host);
    if (!p.savePasswords || t.isPrivate || !pass || !Air.vault.ready || p.neverSave.indexOf(host) >= 0) {
      return;
    }
    const old = Air.vault.logins.find(origin, user);
    if (old && old.password === pass) {
      return;
    }
    const a = new Ask(old ? 'Update password?' : 'Save password?');
    a.message = user ? `${user} on ${host}` : host;
    a.ok = old ? 'Update' : 'Save';
    a.cancel = 'Not now';
    a.extra = 'Never';
    a.done = (v: number) => {
      if (v === 2) {
        p.neverSave = p.neverSave.concat([host]);
      } else if (v === 1) {
        Air.vault.logins.save(origin, user, pass);
        Air.vault.save();
        Sys.toast('Password saved');
      }
    };
    Ui.ask(a);
  }

  /** The page a saved sign-in was last offered on, so the list doesn't come straight back. */
  private filled: string = '';
  private filledAt: number = 0;

  private offerFill(t: Tab): void {
    if (t.id !== this.activeId || !t.url.startsWith('https://') || !Air.vault.ready || Ui.sheet ||
      (this.filled === t.url && Date.now() - this.filledAt < 10000)) {
      return;
    }
    const list = Air.vault.logins.forHost(t.host);
    if (list.length === 0) {
      return;
    }
    this.filled = t.url;
    this.filledAt = Date.now();
    const origin = originOf(t.url);
    Ui.show('Use a saved password', list.map((l: Login) => new MenuEntry(l.username ? l.username : '(no username)', () => {
      Sys.unlock('Fill in your password').then((ok: boolean) => {
        if (ok && originOf(t.url) === origin) {
          this.run(t, fillCall(l.username, l.password));
        }
      });
    }, '', trimWww(hostOf(l.origin)))));
  }

  // ---- translation

  /** The phone's own language if websites can be asked for it. */
  systemLanguage(): string {
    const l: string = i18n.System.getSystemLanguage().split('-')[0].toLowerCase();
    return findLang(l) ? l : 'en';
  }

  private mine(): string {
    return Air.prefs.language ? Air.prefs.language : 'en';
  }

  private offerTranslation(t: Tab): void {
    const p = Air.prefs;
    if (!p.autoTranslate || !p.language || t.home || t.failed || t.id !== this.activeId || !t.lang || sameLanguage(t.lang, this.mine()) ||
      t.offered === t.host || t.isPrivate || keepPrivate(t.host)) {
      return;
    }
    if (p.translateOk) {
      this.translate(t);
      return;
    }
    const b = new Bar(t.id, 'translate', `This page is in ${langName(t.lang.split('-')[0])}. Translate it? Its text is sent to Google Translate.`,
      $r('app.media.ic_globe'));
    b.actions = [
      new MenuEntry('No', () => {
        t.offered = t.host;
        Ui.showBar(null);
      }),
      new MenuEntry('Always', () => {
        p.translateOk = true;
        this.translate(t);
      }),
      new MenuEntry('Translate', () => {
        t.from = '';
        t.into = '';
        this.translate(t);
      })
    ];
    Ui.showBar(b);
  }

  async translate(t: Tab): Promise<void> {
    if (t.home || !t.attached || t.translated) {
      return;
    }
    t.translated = true;
    t.offered = t.host;
    if (!t.into) {
      t.into = this.mine();
    }
    Ui.showBar(null);
    await this.run(t, translateCall(Air.translateScript, 'start', 0, null));
  }

  untranslate(t: Tab): void {
    t.translated = false;
    this.run(t, translateCall(Air.translateScript, 'undo', 0, null));
    Ui.showBar(null);
  }

  private async translateBatch(t: Tab, id: number, texts: string[]): Promise<void> {
    const url = t.url;
    let out: string[] | null = null;
    const to = t.into === 'zh' ? 'zh-CN' : t.into;
    try {
      const body = texts.map((x: string) => 'q=' + encodeURIComponent(x)).join('&');
      const head: Record<string, string> = { 'content-type': 'application/x-www-form-urlencoded;charset=UTF-8' };
      const r = await Net.send(`https://translate.googleapis.com/translate_a/t?client=gtx&sl=${t.from === 'zh' ? 'zh-CN' : t.from ? t.from : 'auto'}&tl=${to}`, 'POST', head, Files.encode(body));
      out = r.status === 200 ? parseTranslation(Files.decode(r.body), texts.length) : null;
    } catch (e) {
      out = null;
    }
    if (!t.translated || t.url !== url) {
      return;
    }
    if (!out && t.translated) {
      t.translated = false;
      Sys.toast('This page can\'t be translated right now.');
      Ui.bump();
    } else if (out && id === 1) {
      Sys.toast(`Translated to ${langName(t.into)}`);
    }
    await this.run(t, translateCall(Air.translateScript, 'result', id, out));
    if (!out) {
      // What was already translated goes back, so the page isn't half and half.
      this.run(t, translateCall(Air.translateScript, 'undo', 0, null));
    }
  }
}
