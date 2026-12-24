// Air's own extension system: the app side of ext/shim.js. It keeps track of every place an extension is running
// (background page, pop-up, content scripts), routes messages between them and answers their chrome.* calls.
import { fullHost, normalize, parse } from '../core/Urls';
import { Saved } from '../core/Library';
import { Ability, abilities, ContentScript, Manifest, parseJson, parseManifest, parseMessages } from './Manifest';
import { globSource, Matcher, matchesAny, patternSource } from './Match';
import { decide, NetRequest, Outcome, RuleSet } from './Dnr';
import { DownloadInfo, ExtPlatform, MenuItem, MenuTarget, NetCall, PageScript, TabInfo } from './ExtTypes';

type Json = Record<string, unknown>;

export const EXT_DOMAIN = '.airext.local';
const WAIT_FOR_BACKGROUND = 15000;

interface Ctx {
  id: number;
  ext: Ext;
  web: number;
  /** Tab id, or -1 for the background page and pop-ups. */
  tab: number;
  kind: string;
  frame: number;
  url: string;
  po: string;
  top: boolean;
  subs: Map<string, Json>;
  queue: Json[];
}

interface Port {
  id: number;
  ext: Ext;
  a: Ctx;
  b: Ctx[];
}

interface Pending {
  left: Set<number>;
  done: (v: unknown) => void;
  fail: (e: string) => void;
}

interface Menu {
  id: string;
  title: string;
  contexts: string[];
  parent: string;
  type: string;
  checked: boolean;
  enabled: boolean;
  visible: boolean;
  docs: string[];
  targets: string[];
}

interface Dynamic {
  raw: Json;
  script: ContentScript;
}

/** What is kept for an extension besides its files. All fields are JSON text. */
export interface ExtRecord {
  id: string;
  manifest: string;
  messages: string;
  enabled: boolean;
  /** Areas: "local", "sync" and "state". */
  local: string;
  sync: string;
  state: string;
}

export class Ext {
  id: string = '';
  manifest: Manifest = new Manifest();
  messages: Json = {};
  enabled: boolean = false;
  /** Lets a page prove it is this extension; new on every start. */
  pageToken: string = '';
  contentToken: string = '';
  base: string = '';

  granted: string[] = [];
  hosts: string[] = [];
  hostMatcher: Matcher = new Matcher([]);
  areas: Map<string, Json> = new Map<string, Json>();
  badge: string = '';
  badgeColor: string = '#6C71F5';
  title: string = '';
  popup: string = '';
  tabBadge: Map<number, string> = new Map<number, string>();
  actionEnabled: boolean = true;
  badgeCounts: boolean = false;
  blocked: Map<number, number> = new Map<number, number>();
  menus: Menu[] = [];
  alarms: Map<string, Json> = new Map<string, Json>();
  timers: Map<string, number> = new Map<string, number>();
  files: Map<string, string> = new Map<string, string>();
  staticRules: Map<string, RuleSet> = new Map<string, RuleSet>();
  rulesets: string[] = [];
  dynamicRules: Json[] = [];
  sessionRules: Json[] = [];
  dynamicSet: RuleSet = new RuleSet([]);
  sessionSet: RuleSet = new RuleSet([]);
  scripts: Dynamic[] = [];
  notes: Set<string> = new Set<string>();
  panel: string = '';
  /** Requests this extension's webRequest listener cancelled before; they are stopped the next time. */
  learned: Set<string> = new Set<string>();

  background: number = 0;
  backgroundReady: boolean = false;
  waiting: (() => void)[] = [];
  installReason: string = '';
  previousVersion: string = '';

  get name(): string {
    return this.manifest.name;
  }

  can(p: string): boolean {
    return this.granted.includes(p);
  }

  canReach(url: string): boolean {
    return this.hostMatcher.test(url);
  }

  setHosts(hosts: string[]): void {
    this.hosts = hosts;
    this.hostMatcher = new Matcher(hosts);
  }

  activeRules(): RuleSet[] {
    const l = [this.sessionSet, this.dynamicSet];
    this.rulesets.forEach(r => {
      const s = this.staticRules.get(r);
      if (s) {
        l.push(s);
      }
    });
    return l.filter(s => s.count > 0);
  }
}

function strings(v: unknown): string[] {
  return Array.isArray(v) ? (v as unknown[]).filter(x => typeof x === 'string') as string[] : (typeof v === 'string' ? [v] : []);
}
function obj(v: unknown): Json {
  return v && typeof v === 'object' ? v as Json : {};
}
function str(v: unknown): string {
  return typeof v === 'string' ? v : (typeof v === 'number' ? String(v) : '');
}
function readObj(text: string): Json {
  try {
    return obj(JSON.parse(text || '{}'));
  } catch (e) {
    return {};
  }
}
function token(): string {
  let s = '';
  for (let i = 0; i < 4; i++) {
    s += Math.floor(Math.random() * 0x100000000).toString(16).padStart(8, '0');
  }
  return s;
}
function reason(e: unknown): string {
  return e instanceof Error ? e.message : String(e);
}
function hex(v: unknown): string {
  return Array.isArray(v) ? '#' + (v as number[]).slice(0, 3).map(n => Number(n).toString(16).padStart(2, '0')).join('') : str(v);
}

/** Calls a content script may make. Everything else needs an extension page, as in Chrome. */
const CONTENT_MAY = /^(runtime\.(sendMessage|getPlatformInfo)|storage\.)/;
/** Namespaces that need a permission of the same name. */
const NEEDS: Record<string, string> = {
  'cookies': 'cookies', 'history': 'history', 'bookmarks': 'bookmarks', 'downloads': 'downloads', 'notifications': 'notifications',
  'alarms': 'alarms', 'scripting': 'scripting', 'webNavigation': 'webNavigation', 'webRequest': 'webRequest', 'storage': 'storage',
  'topSites': 'topSites', 'sessions': 'sessions'
};

export class ExtHost {
  readonly exts: Map<string, Ext> = new Map<string, Ext>();
  private ctxs: Map<number, Ctx> = new Map<number, Ctx>();
  private ports: Map<number, Port> = new Map<number, Port>();
  private pending: Map<number, Pending> = new Map<number, Pending>();
  private results: Map<number, Pending> = new Map<number, Pending>();
  private seq: number = 1;
  private random: () => string = token;
  shim: string = '';
  /** Goes up when the scripts for pages change, so open tabs know theirs are old. */
  revision: number = 0;

  constructor(private os: ExtPlatform) {
  }

  /** The system's secure random source, in place of Math.random. */
  setRandom(f: () => string): void {
    this.random = f;
  }

  // ---- coming and going -----------------------------------------------------------------------------------

  async load(r: ExtRecord, why: string = '', previousVersion: string = ''): Promise<Ext> {
    const messages = r.messages ? parseMessages(r.messages) : {};
    const x = new Ext();
    x.manifest = parseManifest(r.manifest, messages);
    x.messages = messages;
    x.id = r.id;
    x.base = 'https://' + r.id + EXT_DOMAIN + '/';
    x.title = x.manifest.actionTitle || x.manifest.name;
    x.popup = x.manifest.popup;
    x.areas.set('local', readObj(r.local));
    x.areas.set('sync', readObj(r.sync));
    x.areas.set('session', {});
    x.areas.set('managed', {});
    const s = readObj(r.state);
    x.granted = x.manifest.permissions.concat(strings(s['granted']));
    x.setHosts(x.manifest.hosts.concat(strings(s['hosts'])));
    x.rulesets = Array.isArray(s['rulesets']) ? strings(s['rulesets']) : x.manifest.ruleFiles.filter(f => f.enabled).map(f => f.id);
    x.dynamicRules = (Array.isArray(s['rules']) ? s['rules'] : []) as Json[];
    x.dynamicSet = new RuleSet(x.dynamicRules);
    (Array.isArray(s['scripts']) ? s['scripts'] as Json[] : []).forEach(d => x.scripts.push({ raw: d, script: this.toScript(d) }));
    const alarms = obj(s['alarms']);
    Object.keys(alarms).forEach(k => x.alarms.set(k, obj(alarms[k])));
    x.installReason = why;
    x.previousVersion = previousVersion;
    this.disable(r.id);
    this.exts.set(r.id, x);
    if (r.enabled) {
      await this.enable(r.id);
    }
    return x;
  }

  async enable(id: string): Promise<void> {
    const x = this.exts.get(id);
    if (!x || x.enabled) {
      return;
    }
    x.enabled = true;
    x.pageToken = this.random();
    x.contentToken = this.random();
    await this.readFiles(x);
    if (!x.enabled) {
      return;
    }
    this.revision++;
    x.alarms.forEach((_v, k) => this.arm(x, k));
    if (x.manifest.hasBackground) {
      this.os.startBackground(id);
    }
    this.os.changed();
  }

  disable(id: string): void {
    const x = this.exts.get(id);
    if (!x || !x.enabled) {
      return;
    }
    x.enabled = false;
    Array.from(this.ctxs.values()).filter(c => c.ext === x).forEach(c => {
      this.push(c, { t: 'dead' });
      this.drop(c, true);
    });
    x.timers.forEach(t => clearTimeout(t));
    x.timers.clear();
    x.menus = [];
    x.badge = '';
    x.tabBadge.clear();
    x.backgroundReady = false;
    x.pageToken = '';
    x.contentToken = '';
    this.wakeWaiting(x);
    this.revision++;
    this.os.stopBackground(id);
    this.os.changed();
  }

  remove(id: string): void {
    this.disable(id);
    this.exts.delete(id);
    this.os.changed();
  }

  enabledExts(): Ext[] {
    return Array.from(this.exts.values()).filter(x => x.enabled);
  }

  private async readFiles(x: Ext): Promise<void> {
    const need = new Set<string>();
    x.manifest.contentScripts.concat(x.scripts.map(d => d.script)).forEach(c => c.js.concat(c.css).forEach(f => need.add(f)));
    for (const f of Array.from(need)) {
      if (!x.files.has(f)) {
        await this.file(x, f);
      }
    }
    for (const r of x.manifest.ruleFiles) {
      if (x.rulesets.includes(r.id) && !x.staticRules.has(r.id)) {
        await this.loadRules(x, r.id);
      }
    }
  }

  private async file(x: Ext, path: string): Promise<string> {
    const p = normalize('/' + path).substring(1);
    const have = x.files.get(p);
    if (have !== undefined) {
      return have;
    }
    let t = '';
    try {
      t = (await this.os.readText(x.id, p)).replace(/^\ufeff/, '');
    } catch (e) {
      // A missing file is skipped, as in Chrome.
    }
    if (p.endsWith('.css')) {
      t = this.localizeText(x, t);
    }
    x.files.set(p, t);
    return t;
  }

  private async loadRules(x: Ext, id: string): Promise<void> {
    const f = x.manifest.ruleFiles.find(r => r.id === id);
    if (!f) {
      throw new Error('Unknown ruleset: ' + id);
    }
    try {
      const l = parseJson(await this.os.readText(x.id, f.path));
      x.staticRules.set(id, new RuleSet(Array.isArray(l) ? l as unknown[] : []));
    } catch (e) {
      x.staticRules.set(id, new RuleSet([]));
    }
  }

  /** __MSG_name__ in style sheets and pages. */
  localizeText(x: Ext, t: string): string {
    if (!t.includes('__MSG_')) {
      return t;
    }
    const rtl = /^(ar|fa|he|ur)/.test(this.os.language());
    const fixed: Record<string, string> = {
      '@@extension_id': x.id, '@@ui_locale': this.os.language(), '@@bidi_dir': rtl ? 'rtl' : 'ltr',
      '@@bidi_reversed_dir': rtl ? 'ltr' : 'rtl', '@@bidi_start_edge': rtl ? 'right' : 'left', '@@bidi_end_edge': rtl ? 'left' : 'right'
    };
    return t.replace(/chrome-extension:\/\/__MSG_@@extension_id__\//g, x.base)
      .replace(/__MSG_([\w@]+)__/g, (_a: string, k: string) => fixed[k] || str(obj(x.messages[k.toLowerCase()])['message']));
  }

  private saveState(x: Ext): void {
    const alarms: Json = {};
    x.alarms.forEach((v, k) => {
      alarms[k] = v;
    });
    this.os.save(x.id, 'state', JSON.stringify({
      granted: x.granted.filter(p => !x.manifest.permissions.includes(p)), hosts: x.hosts.filter(h => !x.manifest.hosts.includes(h)),
      rulesets: x.rulesets, rules: x.dynamicRules, alarms,
      scripts: x.scripts.filter(d => d.raw['persistAcrossSessions'] !== false).map(d => d.raw)
    }));
  }

  // ---- scripts for pages ------------------------------------------------------------------------------------

  private boot(x: Ext, page: boolean): string {
    return JSON.stringify({
      id: x.id, base: x.base, manifest: x.manifest.raw, messages: x.messages, lang: this.os.language(), background: page && x.manifest.hasBackground
    });
  }

  /** Keeps a script from ending the HTML element it is written into. */
  private static inline(js: string): string {
    return js.replace(/<\/(script)/gi, '<\\/$1').replace(/<!--/g, '<\\!--');
  }

  private toScript(d: Json): ContentScript {
    return {
      matches: strings(d['matches']).map(patternSource).filter(s => s), excludes: strings(d['excludeMatches']).map(patternSource).filter(s => s),
      includeGlobs: [], excludeGlobs: [], js: strings(d['js']).map(f => normalize('/' + f).substring(1)),
      css: strings(d['css']).map(f => normalize('/' + f).substring(1)), runAt: str(d['runAt']) || 'document_idle',
      allFrames: d['allFrames'] === true, mainWorld: d['world'] === 'MAIN'
    };
  }

  /** Every enabled extension's content scripts, one bundle each. They check the address themselves. */
  contentScripts(): PageScript[] {
    const out: PageScript[] = [];
    for (const x of this.enabledExts()) {
      const all = x.manifest.contentScripts.concat(x.scripts.map(d => d.script)).filter(c => c.matches.length > 0);
      const main = all.filter(c => c.mainWorld);
      const own = all.filter(c => !c.mainWorld);
      if (own.length) {
        out.push({ ext: x.id, code: this.bundle(x, own) });
      }
      main.forEach(c => out.push({ ext: x.id, code: this.mainWorld(x, c) }));
    }
    return out;
  }

  private static test(c: ContentScript): string {
    return `(${c.allFrames}||window.top===window)&&t(${JSON.stringify(c.matches)})&&!t(${JSON.stringify(c.excludes)})` +
      (c.includeGlobs.length ? `&&t(${JSON.stringify(c.includeGlobs)})` : '') + (c.excludeGlobs.length ? `&&!t(${JSON.stringify(c.excludeGlobs)})` : '');
  }

  private static readonly TESTER = 'var t=function(l){var u=location.href.split("#")[0];return l.some(function(s){return new RegExp(s,"i").test(u)})};';

  /** Runs `body` once the document has its root element: Chrome promises extensions that, a start script here may be earlier. */
  private static atRoot(body: string): string {
    return `(function(){var go=function(){${body}};if(document.documentElement){go();return;}` +
      'var o=new MutationObserver(function(){if(document.documentElement){o.disconnect();go();}});o.observe(document,{childList:true});})();';
  }

  /**
   * All files of one extension share one function, the way they share one world in Chrome. ArkWeb has no isolated
   * worlds: the page's own scripts can't see into this function, but both use the same document and prototypes.
   */
  private bundle(x: Ext, list: ContentScript[]): string {
    const guard = '__air_' + x.id.substring(0, 8) + this.revision;
    let body = '';
    for (const stage of ['document_start', 'document_end', 'document_idle']) {
      let part = '';
      list.forEach((c, i) => {
        const css = stage === 'document_start' ? c.css.map(f => x.files.get(f) || '').filter(s => s) : [];
        const js = c.runAt === stage ? c.js.map(f => x.files.get(f) || '') : [];
        if (css.length || js.length) {
          part += `if(__on[${i}]){${css.map(s => `__air.css(${JSON.stringify(s)});`).join('')}\n${js.join('\n;\n')}\n}\n`;
        }
      });
      if (part) {
        body += stage === 'document_start' ? part : `__air.ready("${stage}",()=>{\n${part}});\n`;
      }
    }
    return ExtHost.atRoot(`${ExtHost.TESTER}if(!/^https?:/.test(location.href)||window.${guard})return;` +
      `var on=[${list.map(c => ExtHost.test(c)).join(',')}];if(on.indexOf(true)<0)return;` +
      `Object.defineProperty(window,"${guard}",{value:1});` +
      `var air=${this.shim}("${x.contentToken}","content",${this.boot(x, false)});if(!air)return;` +
      `(function(chrome,browser,__air,__on){\n${body}}).call(window,air.chrome,air.chrome,air,on);`);
  }

  private mainWorld(x: Ext, c: ContentScript): string {
    const js = c.js.map(f => x.files.get(f) || '').join('\n;\n');
    const run = `function(){\n${js}\n}`;
    const when = c.runAt === 'document_start' ? `(${run}).call(window);`
      : `var f=${run};document.readyState==="loading"?document.addEventListener("DOMContentLoaded",f,{once:true}):f.call(window);`;
    return ExtHost.atRoot(`${ExtHost.TESTER}if(!(${ExtHost.test(c)}))return;${when}`);
  }

  // ---- extension pages ----------------------------------------------------------------------------------------

  /** The extension and file behind an address on Air's private extension domain, or null. */
  resolve(url: string): ExtFile | null {
    const a = parse(url);
    if (!a || a.scheme !== 'https' || !a.host.endsWith(EXT_DOMAIN)) {
      return null;
    }
    const x = this.exts.get(a.host.substring(0, a.host.length - EXT_DOMAIN.length));
    let p = a.path;
    try {
      p = decodeURIComponent(a.path);
    } catch (e) {
      // Used as it is.
    }
    return x && x.enabled ? { ext: x, path: normalize(p).substring(1) } : null;
  }

  static isExtUrl(url: string): boolean {
    return fullHost(url).endsWith(EXT_DOMAIN);
  }

  /**
   * May a request for an extension file be answered? Pages of the extension may read everything; other sites only
   * what the extension marked as web accessible. `from` is the page asking ("" for a page being opened).
   */
  mayRead(f: ExtFile, from: string, mainFrame: boolean, inTab: boolean): boolean {
    if (from.startsWith(f.ext.base) || (mainFrame && !inTab)) {
      return true;
    }
    if (mainFrame && !/^https?:/.test(from)) {
      return true;
    }
    return f.ext.manifest.accessible.some(w => matchesAny(w.resources, f.path) && (!w.matches.length || matchesAny(w.matches, from)));
  }

  /** The bridge goes in first, so it is there before any of the page's own scripts. */
  preparePage(x: Ext, html: string): string {
    const s = `<script>${ExtHost.inline(this.pageShim(x))}</script>`;
    const at = /<head(\s[^>]*)?>/i.exec(html) || /<html(\s[^>]*)?>/i.exec(html) || /<!doctype[^>]*>/i.exec(html);
    const i = at ? at.index + at[0].length : 0;
    return html.substring(0, i) + s + html.substring(i);
  }

  private pageShim(x: Ext): string {
    return `(function(){if(location.origin!=="${x.base.slice(0, -1)}"||window.__airPage)return;window.__airPage=1;` +
      `var air=${this.shim}("${x.pageToken}","page",${this.boot(x, true)});if(!air)return;` +
      `Object.defineProperty(window,"chrome",{value:air.chrome,configurable:true,writable:true});window.browser=air.chrome;` +
      `window.addEventListener("load",function(){setTimeout(air.loaded,0)});})();`;
  }

  /** For frames that show an extension's page inside another page; the check on the address is in the script. */
  frameShims(): PageScript[] {
    return this.enabledExts().map(x => ({ ext: x.id, code: this.pageShim(x) }));
  }

  /** The address the hidden background view opens. */
  backgroundUrl(x: Ext): string {
    return x.base + (x.manifest.page || '_generated_background_page.html');
  }

  /** The page that runs background scripts or an MV3 service worker (which gets the globals it expects). */
  backgroundPage(x: Ext): string {
    const m = x.manifest;
    const type = m.module ? ' type="module"' : '';
    const files = m.worker ? [m.worker] : m.scripts;
    const worker = m.worker ? `<script>
self.importScripts=function(){for(const u of arguments){const r=new XMLHttpRequest();r.open("GET",new URL(u,${JSON.stringify(x.base + m.worker)}).href,false);r.send();
if(r.status>=400)throw new DOMException("importScripts failed: "+u,"NetworkError");(0,eval)(r.responseText+"\\n//# sourceURL="+u)}};
self.skipWaiting=()=>Promise.resolve();self.clients={claim:()=>Promise.resolve(),matchAll:()=>Promise.resolve([]),get:()=>Promise.resolve(),openWindow:u=>chrome.tabs.create({url:u})};
self.registration={scope:${JSON.stringify(x.base)},active:null,showNotification:(t,o)=>chrome.notifications.create({type:"basic",title:t,message:o&&o.body||""}),unregister:()=>Promise.resolve(false)};
addEventListener("load",()=>{for(const n of ["install","activate"]){const e=new Event(n);e.waitUntil=()=>{};dispatchEvent(e)}});
</script>` : '';
    return '<!doctype html><html><head><meta charset="utf-8"></head><body>' + worker +
      files.map(f => `<script${type} src="/${encodeURI(f)}"></script>`).join('') + '</body></html>';
  }

  // ---- the bridge -----------------------------------------------------------------------------------------------

  /**
   * One call from a page. `web` is the web view it came from, `tab` its tab id (-1 for the app's own extension views),
   * `frameUrl` the frame's address when the system reports it.
   */
  call(web: number, tab: number, tok: string, ctxId: number, json: string, frameUrl: string = ''): string {
    try {
      const o = JSON.parse(json) as Json;
      if (o['m'] === 'hello') {
        return JSON.stringify(this.hello(web, tab, tok, o, frameUrl));
      }
      const c = this.ctxs.get(ctxId);
      if (!c || c.web !== web || tok === '' || tok !== (c.kind === 'page' ? c.ext.pageToken : c.ext.contentToken)) {
        return '{"e":"Extension context invalidated."}';
      }
      return JSON.stringify(this.handle(c, o));
    } catch (e) {
      return JSON.stringify({ e: reason(e) });
    }
  }

  private hello(web: number, tab: number, tok: string, o: Json, frameUrl: string): Json {
    const kind = str(o['kind']);
    const x = this.enabledExts().find(e => tok !== '' && tok === (kind === 'page' ? e.pageToken : e.contentToken));
    if (!x) {
      return {};
    }
    const url = frameUrl || str(o['url']);
    if (kind === 'page' && !url.startsWith(x.base)) {
      return {};
    }
    const top = o['top'] === true;
    const po = str(o['po']);
    if (top) {
      // A new page in this web view: everything from the page before it is gone.
      Array.from(this.ctxs.values()).filter(c => c.web === web && (!c.top || c.po !== po)).forEach(c => this.drop(c, false));
    }
    const id = this.seq++;
    const c: Ctx = { id, ext: x, web, tab, kind, frame: top ? 0 : id, url: str(o['url']), po, top, subs: new Map<string, Json>(), queue: [] };
    this.ctxs.set(id, c);
    if (web === x.background && top) {
      x.backgroundReady = false;
    }
    const t = this.os.tabs().find(i => i.id === tab);
    return { ctx: id, incognito: !!t && t.incognito };
  }

  /** The web view behind an extension's background page, so its contexts can be told apart from pop-ups. */
  setBackground(id: string, web: number): void {
    const x = this.exts.get(id);
    if (x) {
      x.background = web;
    }
  }

  /** A web view closed or its page went away for good. */
  webGone(web: number): void {
    Array.from(this.ctxs.values()).filter(c => c.web === web).forEach(c => this.drop(c, false));
  }

  private drop(c: Ctx, keepQueue: boolean): void {
    if (!keepQueue) {
      c.queue = [];
    }
    this.ctxs.delete(c.id);
    this.pending.forEach((p, mid) => this.noAnswer(mid, p, c.id));
    Array.from(this.ports.values()).forEach(p => {
      if (p.a === c) {
        this.closePort(p, c);
      } else if (p.b.includes(c)) {
        p.b = p.b.filter(b => b !== c);
        if (!p.b.length) {
          this.closePort(p, c);
        }
      }
    });
  }

  private push(c: Ctx, e: Json): void {
    c.queue.push(e);
    if (c.queue.length === 1 && c.top) {
      this.os.poke(c.web);
    }
  }

  private handle(c: Ctx, o: Json): Json {
    const x = c.ext;
    switch (o['m']) {
      case 'poll': {
        const q = c.queue.splice(0, 200);
        return { q, more: c.queue.length > 0 };
      }
      case 'sub':
        c.subs.set(str(o['name']), { filter: o['filter'] || null, extra: o['extra'] || [] });
        return {};
      case 'unsub':
        c.subs.delete(str(o['name']));
        return {};
      case 'loaded':
        if (c.web === x.background && c.top) {
          x.backgroundReady = true;
          this.wakeWaiting(x);
          if (x.installReason) {
            const d: Json = { reason: x.installReason };
            if (x.previousVersion) {
              d['previousVersion'] = x.previousVersion;
            }
            this.emitTo(x, 'runtime.onInstalled', [d]);
            x.installReason = '';
          } else {
            this.emitTo(x, 'runtime.onStartup', []);
          }
        }
        return {};
      case 'bye':
        this.drop(c, false);
        return {};
      case 'reply': {
        const mid = Number(o['mid']);
        const p = this.pending.get(mid);
        if (p && p.left.has(c.id)) {
          if (o['state'] === 'value') {
            this.pending.delete(mid);
            p.done(o['v']);
          } else if (o['state'] === 'error') {
            this.pending.delete(mid);
            p.fail(str(o['v']));
          } else {
            this.noAnswer(mid, p, c.id);
          }
        }
        return {};
      }
      case 'result': {
        const rid = Number(o['rid']);
        const p = this.results.get(rid);
        if (p && p.left.has(c.web)) {
          this.results.delete(rid);
          if (o['e'] !== undefined) {
            p.fail(str(o['e']));
          } else {
            p.done(o['v']);
          }
        }
        return {};
      }
      case 'verdict': {
        const p = this.results.get(Number(o['rid']));
        this.results.delete(Number(o['rid']));
        if (p && o['cancel'] === true) {
          p.done(true);
        }
        return {};
      }
      case 'connect':
        return { pid: this.connect(c, str(o['name']), Number(o['tab']), Number(o['frame'])) };
      case 'post': {
        const p = this.ports.get(Number(o['pid']));
        const early = p ? this.early.get(p.id) : undefined;
        if (p && p.a === c && early) {
          early.push(o['v']);
        } else if (p) {
          (p.a === c ? p.b : (p.b.includes(c) ? [p.a] : [])).forEach(t => this.push(t, { t: 'port', pid: p.id, v: o['v'] }));
        }
        return {};
      }
      case 'disc': {
        const p = this.ports.get(Number(o['pid']));
        if (p && (p.a === c || p.b.includes(c))) {
          this.closePort(p, c);
        }
        return {};
      }
      case 'api':
        return this.api(c, Number(o['id']), str(o['name']), (Array.isArray(o['args']) ? o['args'] : []) as unknown[]);
      default:
        return { e: 'Unknown call' };
    }
  }

  private api(c: Ctx, id: number, name: string, args: unknown[]): Json {
    if (c.kind !== 'page' && !CONTENT_MAY.test(name)) {
      return { e: name + ' is not available in content scripts' };
    }
    const need = NEEDS[name.split('.')[0]];
    if (need && !c.ext.can(need) && !(need === 'scripting' && c.ext.manifest.mv === 2)) {
      return { e: `The "${need}" permission is missing from the manifest.` };
    }
    let r: unknown;
    try {
      r = this.run(c, name, args);
    } catch (e) {
      return { e: reason(e) };
    }
    if (r instanceof Promise) {
      r.then((v: unknown) => this.push(c, { t: 'r', id, v: v === undefined ? null : v }),
        (e: unknown) => this.push(c, { t: 'r', id, e: reason(e) }));
      return { w: 1 };
    }
    return { v: r === undefined ? null : r };
  }

  // ---- events ---------------------------------------------------------------------------------------------------

  private listeners(x: Ext | null, name: string): Ctx[] {
    return Array.from(this.ctxs.values()).filter(c => (!x || c.ext === x) && c.subs.has(name));
  }

  private emitTo(x: Ext, name: string, args: unknown[]): void {
    this.listeners(x, name).forEach(c => this.push(c, { t: 'ev', name, args }));
  }

  /** Tells every extension that listens. */
  emit(name: string, args: unknown[]): void {
    this.listeners(null, name).forEach(c => this.push(c, { t: 'ev', name, args }));
  }

  private wakeWaiting(x: Ext): void {
    x.waiting.splice(0).forEach(f => f());
  }

  /** Resolves once the extension's background page has run its scripts (or has had long enough). */
  private background(x: Ext): Promise<void> {
    if (!x.manifest.hasBackground || x.backgroundReady || !x.enabled) {
      return Promise.resolve();
    }
    return new Promise<void>(done => {
      let once = false;
      const f = (): void => {
        if (!once) {
          once = true;
          clearTimeout(t);
          done();
        }
      };
      const t = setTimeout(f, WAIT_FOR_BACKGROUND);
      x.waiting.push(f);
    });
  }

  // ---- messages and ports -----------------------------------------------------------------------------------------

  private sender(c: Ctx): Json {
    const s: Json = { id: c.ext.id, url: c.url, origin: c.url.split('/').slice(0, 3).join('/'), documentId: String(c.id), documentLifecycle: 'active' };
    const t = this.os.tabs().find(i => i.id === c.tab);
    if (t) {
      s['tab'] = this.tabJson(c.ext, t);
      s['frameId'] = c.frame;
    }
    return s;
  }

  private ask(targets: Ctx[], msg: unknown, sender: Json): Promise<unknown> {
    if (!targets.length) {
      return Promise.reject(new Error('Could not establish connection. Receiving end does not exist.'));
    }
    return new Promise<unknown>((done, no) => {
      const mid = this.seq++;
      this.pending.set(mid, { left: new Set<number>(targets.map(t => t.id)), done, fail: e => no(new Error(e)) });
      targets.forEach(t => this.push(t, { t: 'msg', mid, msg, sender }));
    });
  }

  private noAnswer(mid: number, p: Pending, ctx: number): void {
    if (p.left.delete(ctx) && !p.left.size) {
      this.pending.delete(mid);
      p.done(undefined);
    }
  }

  private pagesOf(c: Ctx, event: string): Ctx[] {
    return this.listeners(c.ext, event).filter(t => t !== c && t.kind === 'page');
  }

  private inTab(x: Ext, tab: number, frame: number, event: string): Ctx[] {
    return this.listeners(x, event).filter(t => t.tab === tab && (frame < 0 || t.frame === frame));
  }

  private connect(c: Ctx, name: string, tab: number, frame: number): number {
    const p: Port = { id: this.seq++, ext: c.ext, a: c, b: [] };
    this.ports.set(p.id, p);
    const open = (): void => {
      if (!this.ports.has(p.id)) {
        return;
      }
      p.b = tab === -2 ? [] : (tab >= 0 ? this.inTab(c.ext, tab, frame, 'runtime.onConnect') : this.pagesOf(c, 'runtime.onConnect'));
      if (!p.b.length) {
        this.ports.delete(p.id);
        this.early.delete(p.id);
        this.push(c, { t: 'gone', pid: p.id, e: tab === -2 ? 'Specified native messaging host not found.' : 'Could not establish connection. Receiving end does not exist.' });
        return;
      }
      this.early.delete(p.id);
      p.b.forEach(t => this.push(t, { t: 'conn', pid: p.id, name, sender: this.sender(c) }));
      early.splice(0).forEach(v => p.b.forEach(t => this.push(t, { t: 'port', pid: p.id, v })));
    };
    const early: unknown[] = [];
    this.early.set(p.id, early);
    if (tab === -1 && c.ext.manifest.hasBackground && !c.ext.backgroundReady) {
      this.background(c.ext).then(open);
    } else {
      // After this call returns, so the caller has its port before it can hear that it was closed.
      setTimeout(open, 0);
    }
    return p.id;
  }

  private early: Map<number, unknown[]> = new Map<number, unknown[]>();

  private closePort(p: Port, by: Ctx): void {
    this.ports.delete(p.id);
    this.early.delete(p.id);
    [p.a].concat(p.b).filter(t => t !== by && this.ctxs.has(t.id)).forEach(t => this.push(t, { t: 'gone', pid: p.id }));
  }

  // ---- shapes extensions expect ------------------------------------------------------------------------------------

  tabJson(x: Ext, t: TabInfo): Json {
    const j: Json = {
      id: t.id, index: t.index, windowId: t.incognito ? 2 : 1, active: t.active, highlighted: t.active, selected: t.active, pinned: false,
      incognito: t.incognito, status: t.loading ? 'loading' : 'complete', audible: t.audible, mutedInfo: { muted: t.muted }, discarded: t.discarded,
      autoDiscardable: true, groupId: -1, width: t.width, height: t.height, lastAccessed: Date.now()
    };
    if (x.can('tabs') || x.can('activeTab') && t.active || x.canReach(t.url)) {
      j['url'] = t.url;
      j['title'] = t.title;
      if (t.favicon) {
        j['favIconUrl'] = t.favicon;
      }
    }
    return j;
  }

  private tab(x: Ext, id: unknown): TabInfo {
    const list = this.os.tabs();
    const t = id === undefined || id === null ? list.find(i => i.active) : list.find(i => i.id === id);
    if (!t) {
      throw new Error(`No tab with id: ${id}.`);
    }
    return t;
  }

  private windowJson(x: Ext, incognito: boolean, populate: boolean): Json {
    const tabs = this.os.tabs().filter(t => t.incognito === incognito);
    const w: Json = {
      id: incognito ? 2 : 1, focused: tabs.some(t => t.active), top: 0, left: 0, width: tabs.length ? tabs[0].width : 0,
      height: tabs.length ? tabs[0].height : 0, incognito, type: 'normal', state: 'maximized', alwaysOnTop: false
    };
    if (populate) {
      w['tabs'] = tabs.map(t => this.tabJson(x, t));
    }
    return w;
  }

  private changed(x: Ext, area: string, changes: Json): void {
    if (Object.keys(changes).length) {
      this.emitTo(x, 'storage.onChanged', [changes, area]);
      this.emitTo(x, 'storage.' + area + '.onChanged', [changes]);
      if (area === 'local' || area === 'sync') {
        this.os.save(x.id, area, JSON.stringify(x.areas.get(area)));
      }
    }
  }

  private storage(x: Ext, area: string, op: string, a: unknown[]): unknown {
    const s = x.areas.get(area);
    if (!s) {
      throw new Error('Unknown storage area');
    }
    const keys = a[0] === null || a[0] === undefined ? Object.keys(s) : strings(a[0]);
    const changes: Json = {};
    switch (op) {
      case 'get': {
        const out: Json = {};
        keys.filter(k => Object.prototype.hasOwnProperty.call(s, k)).forEach(k => {
          out[k] = s[k];
        });
        return out;
      }
      case 'getKeys':
        return Object.keys(s);
      case 'getBytesInUse':
        return keys.reduce((n, k) => n + (k in s ? k.length + JSON.stringify(s[k]).length : 0), 0);
      case 'setAccessLevel':
        return undefined;
      default:
        break;
    }
    if (area === 'managed') {
      throw new Error('This is a read-only store.');
    }
    if (op === 'set') {
      const v = obj(a[0]);
      Object.keys(v).forEach(k => {
        const old = s[k];
        if (JSON.stringify(old) !== JSON.stringify(v[k])) {
          changes[k] = old === undefined ? { newValue: v[k] } : { oldValue: old, newValue: v[k] };
        }
        s[k] = v[k];
      });
    } else {
      (op === 'clear' ? Object.keys(s) : keys).filter(k => k in s).forEach(k => {
        changes[k] = { oldValue: s[k] };
        delete s[k];
      });
    }
    this.changed(x, area, changes);
    return undefined;
  }

  // ---- running code in tabs --------------------------------------------------------------------------------------------

  private async inject(x: Ext, tabId: unknown, o: Json): Promise<unknown> {
    const t = this.tab(x, tabId);
    if (!/^https?:/.test(t.url) || ExtHost.isExtUrl(t.url)) {
      throw new Error('Cannot access contents of this page.');
    }
    if (!x.canReach(t.url) && !(x.can('activeTab') && t.active)) {
      throw new Error('Cannot access contents of the page. Extension manifest must request permission to access the respective host.');
    }
    const files = strings(o['files']).concat(strings(o['file']));
    let text = '';
    for (const f of files) {
      text += (await this.file(x, f)) + '\n;\n';
    }
    const main = o['world'] === 'MAIN';
    let body = '';
    if (typeof o['func'] === 'string') {
      body = `return (${o['func']}).apply(null,${JSON.stringify(o['args'] || [])});`;
    } else if (typeof o['code'] === 'string') {
      // eval gives back the last value, as Chrome does. Where a page's rules forbid it, the code still runs.
      body = `try{return eval(${JSON.stringify(o['code'])});}catch(e){if(!(e instanceof EvalError))throw e;}\n${o['code']}`;
    } else {
      body = text;
    }
    const rid = this.seq++;
    const code = `(function(){var air=${this.shim}("${x.contentToken}","content",${this.boot(x, false)});if(!air)return;` +
      `var run=function(${main ? '' : 'chrome,browser'}){\n${body}\n};var r;try{r=run.call(window${main ? '' : ',air.chrome,air.chrome'});}` +
      `catch(e){r=Promise.reject(e);}air.result(${rid},r);})();`;
    return new Promise<unknown>((done, no) => {
      const limit = setTimeout(() => {
        this.results.delete(rid);
        no(new Error('The page did not answer.'));
      }, 30000);
      this.results.set(rid, {
        left: new Set<number>([t.id]),
        done: v => {
          clearTimeout(limit);
          done(v);
        },
        fail: e => {
          clearTimeout(limit);
          no(new Error(e));
        }
      });
      if (!this.os.runInTab(t.id, code)) {
        clearTimeout(limit);
        this.results.delete(rid);
        no(new Error('The tab has no page loaded.'));
      }
    });
  }

  private async style(x: Ext, tabId: unknown, o: Json, remove: boolean): Promise<void> {
    const t = this.tab(x, tabId);
    if (!x.canReach(t.url) && !(x.can('activeTab') && t.active)) {
      throw new Error('Cannot access contents of the page.');
    }
    let css = str(o['css']) || str(o['code']);
    for (const f of strings(o['files']).concat(strings(o['file']))) {
      css += (await this.file(x, f)) + '\n';
    }
    const mark = JSON.stringify(x.id + ':' + css.length + ':' + css.substring(0, 60));
    this.os.runInTab(t.id, remove
      ? `document.querySelectorAll("style").forEach(function(s){if(s.airMark===${mark})s.remove()});`
      : `(function(){var s=document.createElement("style");s.airMark=${mark};s.textContent=${JSON.stringify(css)};(document.head||document.documentElement).appendChild(s)})();`);
  }

  // ---- alarms ---------------------------------------------------------------------------------------------------------

  private arm(x: Ext, name: string): void {
    const a = x.alarms.get(name);
    if (!a) {
      return;
    }
    clearTimeout(x.timers.get(name));
    const wait = Math.max(0, Number(a['scheduledTime']) - Date.now());
    x.timers.set(name, setTimeout(() => {
      if (wait > 0x7ffffff0) {
        this.arm(x, name);
        return;
      }
      const every = Number(a['periodInMinutes'] || 0);
      this.background(x).then(() => this.emitTo(x, 'alarms.onAlarm', [a]));
      if (every > 0) {
        x.alarms.set(name, { name, scheduledTime: Date.now() + every * 60000, periodInMinutes: every });
        this.arm(x, name);
      } else {
        x.alarms.delete(name);
      }
      this.saveState(x);
    }, Math.min(wait, 0x7ffffff0)) as unknown as number);
  }

  // ---- chrome.* ---------------------------------------------------------------------------------------------------------

  private run(c: Ctx, name: string, a: unknown[]): unknown {
    const x = c.ext;
    const dot = name.indexOf('.');
    const ns = name.substring(0, dot);
    const fn = name.substring(dot + 1);
    switch (ns) {
      case 'storage': {
        const p = fn.split('.');
        return this.storage(x, p[0], p[1], a);
      }
      case 'runtime':
        return this.runtime(c, fn, a);
      case 'tabs':
        return this.tabsApi(c, fn, a);
      case 'scripting':
        return this.scripting(x, fn, a);
      case 'windows':
        return this.windowsApi(x, fn, a);
      case 'action':
        return this.action(x, fn, a);
      case 'contextMenus':
        return this.menuApi(x, fn, a);
      case 'declarativeNetRequest':
        return this.dnr(x, fn, a);
      case 'cookies':
        return this.cookies(x, fn, a);
      case 'bookmarks':
        return this.bookmarks(fn, a);
      case 'history':
      case 'topSites':
        return this.history(fn, a);
      case 'downloads':
        return this.downloads(fn, a);
      case 'permissions':
        return this.permissions(x, fn, a);
      default:
        return this.small(x, name, a);
    }
  }

  private runtime(c: Ctx, fn: string, a: unknown[]): unknown {
    const x = c.ext;
    switch (fn) {
      case 'sendMessage':
        if (a[0] && a[0] !== x.id) {
          throw new Error('Could not establish connection. Receiving end does not exist.');
        }
        return this.background(x).then(() => this.ask(this.pagesOf(c, 'runtime.onMessage'), a[1], this.sender(c)));
      case 'getPlatformInfo':
        return { os: 'android', arch: 'arm64', nacl_arch: 'arm' };
      case 'getBrowserInfo':
        return { name: 'Air', vendor: 'Air', version: this.os.version(), buildID: '1' };
      case 'openOptionsPage':
        if (!x.manifest.options) {
          throw new Error('Could not create an options page.');
        }
        this.os.openTab(x.base + x.manifest.options, true);
        return undefined;
      case 'reload':
        this.disable(x.id);
        x.files.clear();
        return this.enable(x.id);
      case 'requestUpdateCheck':
        return { status: 'no_update' };
      case 'sendNativeMessage':
        throw new Error('Specified native messaging host not found.');
      case 'getContexts':
        return Array.from(this.ctxs.values()).filter(t => t.ext === x && t.kind === 'page').map(t => ({
          contextId: String(t.id), contextType: t.web === x.background ? (t.top ? 'BACKGROUND' : 'OFFSCREEN_DOCUMENT') : (t.tab >= 0 ? 'TAB' : 'POPUP'),
          documentUrl: t.url, documentOrigin: x.base.slice(0, -1), tabId: t.tab, frameId: t.frame, windowId: t.tab >= 0 ? 1 : -1, incognito: false
        })).filter(j => {
          const types = strings(obj(a[0])['contextTypes']);
          return !types.length || types.includes(j.contextType);
        });
      default:
        return undefined;
    }
  }

  private tabsApi(c: Ctx, fn: string, a: unknown[]): unknown {
    const x = c.ext;
    // tabs.update([id], props) and friends: the id may be left out.
    const first = typeof a[0] === 'number' ? a[0] : undefined;
    const rest = obj(typeof a[0] === 'number' || a[0] === null || a[0] === undefined ? a[1] : a[0]);
    switch (fn) {
      case 'query': {
        const q = obj(a[0]);
        const urls = strings(q['url']).map(patternSource);
        const title = str(q['title']);
        const same = (k: string, v: unknown): boolean => q[k] === undefined || q[k] === v;
        const priv = this.os.tabs().some(t => t.active && t.incognito);
        return this.os.tabs().filter(t => same('active', t.active) && same('highlighted', t.active) && same('audible', t.audible) &&
          same('muted', t.muted) && same('index', t.index) && same('pinned', false) && same('discarded', t.discarded) &&
          same('status', t.loading ? 'loading' : 'complete') && (q['currentWindow'] !== true && q['lastFocusedWindow'] !== true || t.incognito === priv) &&
          (q['windowId'] === undefined || Number(q['windowId']) < 0 || q['windowId'] === (t.incognito ? 2 : 1)) &&
          (!urls.length || matchesAny(urls, t.url)) && (!title || new RegExp(globSource(title), 'i').test(t.title))).map(t => this.tabJson(x, t));
      }
      case 'get':
        return this.tabJson(x, this.tab(x, a[0]));
      case 'getCurrent':
        return c.tab >= 0 ? this.tabJson(x, this.tab(x, c.tab)) : undefined;
      case 'create': {
        const o = obj(a[0]);
        const url = str(o['url']);
        const full = !url ? '' : (/^[a-z][a-z0-9+.-]*:/i.test(url) ? url : x.base + url.replace(/^\//, ''));
        const id = this.os.openTab(this.safeUrl(full), o['active'] !== false && o['selected'] !== false);
        return this.tabJson(x, this.tab(x, id));
      }
      case 'update': {
        const t = this.tab(x, first);
        if (typeof rest['url'] === 'string') {
          const u = rest['url'] as string;
          this.os.navigateTab(t.id, this.safeUrl(/^[a-z][a-z0-9+.-]*:/i.test(u) ? u : x.base + u.replace(/^\//, '')));
        }
        if (rest['active'] === true || rest['highlighted'] === true) {
          this.os.activateTab(t.id);
        }
        if (typeof rest['muted'] === 'boolean') {
          this.os.muteTab(t.id, rest['muted'] as boolean);
        }
        return this.tabJson(x, this.tab(x, t.id));
      }
      case 'remove':
        (Array.isArray(a[0]) ? a[0] as number[] : [a[0] as number]).forEach(id => this.os.closeTab(this.tab(x, id).id));
        return undefined;
      case 'reload':
        this.os.reloadTab(this.tab(x, first).id);
        return undefined;
      case 'duplicate':
        return this.tabJson(x, this.tab(x, this.os.openTab(this.tab(x, a[0]).url, true)));
      case 'goBack':
        this.os.historyStep(this.tab(x, first).id, -1);
        return undefined;
      case 'goForward':
        this.os.historyStep(this.tab(x, first).id, 1);
        return undefined;
      case 'captureVisibleTab': {
        const t = this.tab(x, undefined);
        if (!x.hostMatcher.all && !x.canReach(t.url) && !x.can('activeTab')) {
          throw new Error("Either the '<all_urls>' or 'activeTab' permission is required.");
        }
        return this.os.capture(t.id);
      }
      case 'sendMessage': {
        const f = obj(a[2])['frameId'];
        return this.ask(this.inTab(x, Number(a[0]), typeof f === 'number' ? f : -1, 'runtime.onMessage').filter(t => t !== c), a[1], this.sender(c));
      }
      case 'executeScript':
        return this.inject(x, first, rest).then(v => [v === undefined ? null : v]);
      case 'insertCSS':
        return this.style(x, first, rest, false);
      case 'removeCSS':
        return this.style(x, first, rest, true);
      case 'getZoom':
        return this.tab(x, first).zoom / 100;
      case 'setZoom':
        this.os.zoomTab(this.tab(x, a.length > 1 ? first : undefined).id, Math.round(Number(a[a.length - 1]) * 100) || 100);
        return undefined;
      case 'getZoomSettings':
        return { mode: 'automatic', scope: 'per-tab', defaultZoomFactor: 1 };
      case 'detectLanguage':
        return 'und';
      case 'move':
        return this.tabJson(x, this.tab(x, Array.isArray(a[0]) ? (a[0] as number[])[0] : a[0]));
      case 'group':
        return -1;
      default:
        return undefined;
    }
  }

  /** Extensions may open web pages and their own pages, nothing else. */
  private safeUrl(url: string): string {
    if (url && !/^(https?:|about:blank)/i.test(url)) {
      throw new Error('Illegal URL: "' + url + '".');
    }
    return url;
  }

  private scripting(x: Ext, fn: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    const tab = obj(o['target'])['tabId'];
    switch (fn) {
      case 'executeScript':
        return this.inject(x, tab, o).then(v => [{ frameId: 0, documentId: '0', result: v === undefined ? null : v }]);
      case 'insertCSS':
        return this.style(x, tab, o, false);
      case 'removeCSS':
        return this.style(x, tab, o, true);
      case 'getRegisteredContentScripts': {
        const ids = strings(o['ids']);
        return x.scripts.filter(d => !ids.length || ids.includes(str(d.raw['id']))).map(d => d.raw);
      }
      case 'unregisterContentScripts': {
        const ids = strings(o['ids']);
        x.scripts = x.scripts.filter(d => ids.length > 0 && !ids.includes(str(d.raw['id'])));
        break;
      }
      case 'registerContentScripts':
        for (const s of a[0] as Json[]) {
          if (x.scripts.some(d => d.raw['id'] === s['id'])) {
            throw new Error(`Duplicate script ID '${s['id']}'`);
          }
          x.scripts.push({ raw: s, script: this.toScript(s) });
        }
        break;
      case 'updateContentScripts':
        for (const s of a[0] as Json[]) {
          const d = x.scripts.find(i => i.raw['id'] === s['id']);
          if (!d) {
            throw new Error(`Script with ID '${s['id']}' does not exist`);
          }
          d.raw = Object.assign({}, d.raw, s);
          d.script = this.toScript(d.raw);
        }
        break;
      default:
        return undefined;
    }
    this.saveState(x);
    return this.readFiles(x).then(() => {
      this.revision++;
      this.os.changed();
    });
  }

  private windowsApi(x: Ext, fn: string, a: unknown[]): unknown {
    const last = obj(a[a.length - 1]);
    const priv = this.os.tabs().some(t => t.active && t.incognito);
    switch (fn) {
      case 'getAll':
        return [this.windowJson(x, false, last['populate'] === true)].concat(this.os.tabs().some(t => t.incognito) ? [this.windowJson(x, true, last['populate'] === true)] : []);
      case 'get':
        return this.windowJson(x, a[0] === 2, last['populate'] === true);
      case 'create': {
        const urls = strings(last['url']);
        (urls.length ? urls : ['']).forEach(u => this.os.openTab(this.safeUrl(!u || /^[a-z][a-z0-9+.-]*:/i.test(u) ? u : x.base + u.replace(/^\//, '')), true));
        return this.windowJson(x, priv, true);
      }
      case 'remove':
        return undefined;
      default:
        return this.windowJson(x, priv, last['populate'] === true);
    }
  }

  private action(x: Ext, fn: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    const tab = typeof o['tabId'] === 'number' ? o['tabId'] as number : -1;
    switch (fn) {
      case 'setBadgeText':
        if (tab >= 0) {
          x.tabBadge.set(tab, str(o['text']));
        } else {
          x.badge = str(o['text']);
        }
        break;
      case 'getBadgeText':
        return this.badgeFor(x, tab);
      case 'setBadgeBackgroundColor':
        x.badgeColor = hex(o['color']) || x.badgeColor;
        break;
      case 'getBadgeBackgroundColor':
        return [108, 113, 245, 255];
      case 'setTitle':
        x.title = str(o['title']) || x.manifest.name;
        break;
      case 'getTitle':
        return x.title;
      case 'setPopup': {
        const p = str(o['popup']);
        x.popup = p.startsWith(x.base) ? p.substring(x.base.length) : p.replace(/^\//, '');
        break;
      }
      case 'getPopup':
        return x.popup ? x.base + x.popup : '';
      case 'enable':
      case 'show':
        x.actionEnabled = true;
        break;
      case 'disable':
        if (typeof a[0] !== 'number') {
          x.actionEnabled = false;
        }
        break;
      case 'isEnabled':
        return x.actionEnabled;
      case 'getUserSettings':
        return { isOnToolbar: true };
      case 'openPopup':
        this.press(x.id);
        return undefined;
      default:
        return undefined;
    }
    this.os.changed();
    return undefined;
  }

  badgeFor(x: Ext, tab: number): string {
    const own = x.tabBadge.get(tab);
    if (own) {
      return own;
    }
    const n = x.badgeCounts ? x.blocked.get(tab) || 0 : 0;
    return n ? String(n) : x.badge;
  }

  /** The person pressed the extension's button. */
  press(id: string): void {
    const x = this.exts.get(id);
    if (!x || !x.enabled) {
      return;
    }
    if (x.popup) {
      this.os.openPopup(id, x.popup);
      return;
    }
    const t = this.os.tabs().find(i => i.active);
    if (this.listeners(x, 'action.onClicked').length || (x.manifest.hasBackground && !x.backgroundReady)) {
      this.background(x).then(() => this.emitTo(x, 'action.onClicked', [t ? this.tabJson(x, t) : undefined, { modifiers: [], button: 0 }]));
    } else if (x.panel) {
      this.os.openPopup(id, x.panel);
    } else if (x.manifest.options) {
      this.os.openTab(x.base + x.manifest.options, true);
    }
  }

  private menuApi(x: Ext, fn: string, a: unknown[]): unknown {
    const set = (m: Menu, o: Json): void => {
      m.title = o['title'] === undefined ? m.title : str(o['title']);
      m.contexts = o['contexts'] === undefined ? m.contexts : strings(o['contexts']);
      m.parent = o['parentId'] === undefined ? m.parent : str(o['parentId']);
      m.type = o['type'] === undefined ? m.type : str(o['type']);
      m.checked = o['checked'] === undefined ? m.checked : o['checked'] === true;
      m.enabled = o['enabled'] === undefined ? m.enabled : o['enabled'] === true;
      m.visible = o['visible'] === undefined ? m.visible : o['visible'] === true;
      m.docs = o['documentUrlPatterns'] === undefined ? m.docs : strings(o['documentUrlPatterns']).map(patternSource);
      m.targets = o['targetUrlPatterns'] === undefined ? m.targets : strings(o['targetUrlPatterns']).map(patternSource);
    };
    if (fn === 'create') {
      const o = obj(a[0]);
      const m: Menu = { id: str(o['id']), title: '', contexts: ['page'], parent: '', type: 'normal', checked: false, enabled: true, visible: true, docs: [], targets: [] };
      if (x.menus.some(i => i.id === m.id)) {
        throw new Error('Cannot create item with duplicate id ' + m.id);
      }
      set(m, o);
      x.menus.push(m);
    } else if (fn === 'update') {
      const m = x.menus.find(i => i.id === str(a[0]));
      if (!m) {
        throw new Error('Cannot find menu item with id ' + a[0]);
      }
      set(m, obj(a[1]));
    } else if (fn === 'remove') {
      x.menus = x.menus.filter(i => i.id !== str(a[0]) && i.parent !== str(a[0]));
    } else if (fn === 'removeAll') {
      x.menus = [];
    }
    return undefined;
  }

  /** Extension items for the page menu, flattened ("Parent › Child"). */
  menuItems(t: MenuTarget): MenuItem[] {
    const want = ['all'];
    if (t.linkUrl) {
      want.push('link');
    }
    if (t.mediaType && t.srcUrl) {
      want.push(t.mediaType);
    }
    if (t.selection) {
      want.push('selection');
    }
    if (t.editable) {
      want.push('editable');
    }
    if (want.length === 1) {
      want.push('page');
    }
    const out: MenuItem[] = [];
    for (const x of this.enabledExts()) {
      const usable = (m: Menu): boolean => m.visible && m.contexts.some(c => want.includes(c)) && (!m.docs.length || matchesAny(m.docs, t.pageUrl)) &&
        (!m.targets.length || matchesAny(m.targets, t.linkUrl || t.srcUrl));
      for (const m of x.menus) {
        if (m.type === 'separator' || !m.enabled || !usable(m) || x.menus.some(k => k.parent === m.id)) {
          continue;
        }
        const up = x.menus.find(p => p.id === m.parent);
        out.push({ ext: x.id, id: m.id, title: ((up ? up.title + ' › ' : '') + m.title).replace(/%s/g, t.selection.substring(0, 40)).replace(/&(?!&)/g, ''), icon: x.manifest.icon, checked: m.checked });
      }
    }
    return out;
  }

  clickMenu(item: MenuItem, t: MenuTarget): void {
    const x = this.exts.get(item.ext);
    const m = x ? x.menus.find(i => i.id === item.id) : undefined;
    if (!x || !m) {
      return;
    }
    const was = m.checked;
    if (m.type === 'checkbox') {
      m.checked = !m.checked;
    } else if (m.type === 'radio') {
      x.menus.filter(i => i.type === 'radio' && i.parent === m.parent).forEach(i => {
        i.checked = i === m;
      });
    }
    const info: Json = { menuItemId: /^\d+$/.test(m.id) ? Number(m.id) : m.id, pageUrl: t.pageUrl, editable: t.editable, frameId: 0 };
    if (m.parent) {
      info['parentMenuItemId'] = m.parent;
    }
    if (t.linkUrl) {
      info['linkUrl'] = t.linkUrl;
    }
    if (t.srcUrl) {
      info['srcUrl'] = t.srcUrl;
      info['mediaType'] = t.mediaType;
    }
    if (t.selection) {
      info['selectionText'] = t.selection;
    }
    if (m.type !== 'normal') {
      info['wasChecked'] = was;
      info['checked'] = m.checked;
    }
    const tab = this.os.tabs().find(i => i.id === t.tab);
    this.background(x).then(() => this.emitTo(x, 'contextMenus.onClicked', [info, tab ? this.tabJson(x, tab) : undefined]));
  }

  private dnr(x: Ext, fn: string, a: unknown[]): unknown {
    if (!x.can('declarativeNetRequest') && !x.can('declarativeNetRequestWithHostAccess')) {
      throw new Error('The "declarativeNetRequest" permission is missing from the manifest.');
    }
    const o = obj(a[0]);
    const merge = (list: Json[]): Json[] => {
      const gone = (Array.isArray(o['removeRuleIds']) ? o['removeRuleIds'] : []) as number[];
      const add = (Array.isArray(o['addRules']) ? o['addRules'] : []) as Json[];
      const dead = new Set<number>(gone);
      const kept = list.filter(r => !dead.has(r['id'] as number));
      const have = new Set<unknown>(kept.map(r => r['id']));
      add.forEach(r => {
        if (have.has(r['id'])) {
          throw new Error(`Rule with id ${r['id']} does not have a unique ID.`);
        }
        have.add(r['id']);
      });
      return kept.concat(add);
    };
    const pick = (list: Json[]): Json[] => {
      const ids = o['ruleIds'];
      return Array.isArray(ids) ? list.filter(r => (ids as unknown[]).includes(r['id'])) : list;
    };
    switch (fn) {
      case 'updateDynamicRules':
        x.dynamicRules = merge(x.dynamicRules);
        x.dynamicSet = new RuleSet(x.dynamicRules);
        this.saveState(x);
        return undefined;
      case 'updateSessionRules':
        x.sessionRules = merge(x.sessionRules);
        x.sessionSet = new RuleSet(x.sessionRules);
        return undefined;
      case 'getDynamicRules':
        return pick(x.dynamicRules);
      case 'getSessionRules':
        return pick(x.sessionRules);
      case 'getEnabledRulesets':
        return x.rulesets;
      case 'updateEnabledRulesets': {
        const off = strings(o['disableRulesetIds']);
        const on = strings(o['enableRulesetIds']);
        const next = x.rulesets.filter(r => !off.includes(r)).concat(on.filter(r => !x.rulesets.includes(r) || off.includes(r)));
        return Promise.all(on.filter(r => !x.staticRules.has(r)).map(r => this.loadRules(x, r))).then(() => {
          x.rulesets = next;
          this.saveState(x);
        });
      }
      case 'getAvailableStaticRuleCount':
        return 1000000;
      case 'getDisabledRuleIds':
        return [];
      case 'isRegexSupported':
        try {
          new RegExp(str(o['regex']));
          return { isSupported: true };
        } catch (e) {
          return { isSupported: false, reason: 'syntaxError' };
        }
      case 'getMatchedRules':
        return { rulesMatchedInfo: [] };
      case 'setExtensionActionOptions':
        if (typeof o['displayActionCountAsBadgeText'] === 'boolean') {
          x.badgeCounts = o['displayActionCountAsBadgeText'] as boolean;
        }
        return undefined;
      case 'testMatchOutcome': {
        const r = decide(x.activeRules(), { url: str(o['url']), initiator: str(o['initiator']), type: str(o['type']), method: str(o['method']) || 'get' }, x.base);
        return { matchedRules: r.kind ? [{ ruleId: 0, rulesetId: '' }] : [] };
      }
      default:
        return undefined;
    }
  }

  private cookies(x: Ext, fn: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    if (fn === 'getAllCookieStores') {
      return [{ id: '0', tabIds: this.os.tabs().map(t => t.id) }];
    }
    let url = str(o['url']);
    if (!url && str(o['domain'])) {
      url = 'https://' + str(o['domain']).replace(/^\./, '') + (str(o['path']) || '/');
    }
    if (!url && fn === 'getAll') {
      // The system only answers "which cookies does this address get", so all cookies means those of the open tabs.
      const seen = new Set<string>();
      const all: Json[] = [];
      this.os.tabs().map(t => t.url).filter(u => /^https?:/.test(u) && x.canReach(u)).forEach(u => {
        if (!seen.has(fullHost(u))) {
          seen.add(fullHost(u));
          this.readCookies(u).forEach(k => all.push(k));
        }
      });
      return all.filter(k => o['name'] === undefined || k['name'] === o['name']);
    }
    if (!x.canReach(url)) {
      throw new Error(`No host permissions for cookies at url: "${url}".`);
    }
    const list = (): Json[] => this.readCookies(url).filter(k => o['name'] === undefined || k['name'] === o['name']);
    switch (fn) {
      case 'get':
        return list()[0] || null;
      case 'getAll':
        return list();
      case 'set': {
        const exp = Number(o['expirationDate'] || 0);
        this.os.setCookie(url, `${str(o['name'])}=${str(o['value'])}; Path=${str(o['path']) || '/'}` + (o['domain'] ? '; Domain=' + str(o['domain']) : '') +
          (exp ? '; Expires=' + new Date(exp * 1000).toUTCString() : '') + (o['secure'] ? '; Secure' : '') + (o['httpOnly'] ? '; HttpOnly' : '') +
          (o['sameSite'] === 'no_restriction' ? '; SameSite=None; Secure' : (o['sameSite'] === 'strict' ? '; SameSite=Strict' : '')));
        const k = list()[0] || null;
        this.emit('cookies.onChanged', [{ removed: false, cookie: k, cause: 'explicit' }]);
        return k;
      }
      case 'remove':
        this.os.setCookie(url, `${str(o['name'])}=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT`);
        return { url, name: str(o['name']), storeId: '0' };
      default:
        return undefined;
    }
  }

  private readCookies(url: string): Json[] {
    return this.os.cookies(url).split(';').map(s => s.trim()).filter(s => s).map(s => {
      const i = s.indexOf('=');
      return {
        name: i < 0 ? '' : s.substring(0, i), value: s.substring(i + 1), domain: fullHost(url), path: '/', hostOnly: true, session: false,
        secure: url.startsWith('https'), httpOnly: false, sameSite: 'unspecified', storeId: '0', expirationDate: Math.floor(Date.now() / 1000) + 86400
      };
    });
  }

  private bookmarks(fn: string, a: unknown[]): unknown {
    // Air keeps one flat list; extensions see it as the bookmarks bar. A bookmark's id is its address.
    const node = (b: Saved, i: number): Json => ({ id: 'b:' + b.url, parentId: '1', index: i, title: b.title, url: b.url, dateAdded: b.time });
    const all = this.os.bookmarks().map(node);
    const bar: Json = { id: '1', parentId: '0', index: 0, title: 'Bookmarks bar', children: all };
    const find = (id: unknown): Json[] => id === '1' ? [bar] : (id === '0' ? [{ id: '0', title: '', children: [bar] }] : all.filter(n => n['id'] === id));
    const url = (id: unknown): string => str(id).substring(2);
    switch (fn) {
      case 'getTree':
        return find('0');
      case 'getSubTree':
      case 'get':
        return (Array.isArray(a[0]) ? a[0] as unknown[] : [a[0]]).reduce((l: Json[], id: unknown) => l.concat(find(id)), []);
      case 'getChildren':
        return a[0] === '0' ? [bar] : (a[0] === '1' ? all : []);
      case 'getRecent':
        return all.slice().sort((p, q) => Number(q['dateAdded']) - Number(p['dateAdded'])).slice(0, Number(a[0]));
      case 'search': {
        const q = typeof a[0] === 'string' ? { 'query': a[0] } as Json : obj(a[0]);
        const text = str(q['query']).toLowerCase();
        return all.filter(n => (!text || (str(n['title']) + ' ' + str(n['url'])).toLowerCase().includes(text)) &&
          (!q['url'] || n['url'] === q['url']) && (!q['title'] || n['title'] === q['title']));
      }
      case 'create': {
        const o = obj(a[0]);
        if (!str(o['url'])) {
          return bar;
        }
        this.os.addBookmark(str(o['title']), this.safeUrl(str(o['url'])));
        const n: Json = { id: 'b:' + str(o['url']), parentId: '1', index: 0, title: str(o['title']), url: str(o['url']), dateAdded: Date.now() };
        this.emit('bookmarks.onCreated', [n['id'], n]);
        return n;
      }
      case 'update': {
        const o = obj(a[1]);
        const old = find(a[0])[0];
        if (!old) {
          throw new Error("Can't find bookmark for id.");
        }
        this.os.removeBookmark(url(a[0]));
        const u = str(o['url']) || str(old['url']);
        const t = o['title'] === undefined ? str(old['title']) : str(o['title']);
        this.os.addBookmark(t, this.safeUrl(u));
        return { id: 'b:' + u, parentId: '1', index: 0, title: t, url: u };
      }
      case 'remove':
      case 'removeTree':
        if (a[0] !== '1' && a[0] !== '0') {
          this.os.removeBookmark(url(a[0]));
          this.emit('bookmarks.onRemoved', [a[0], { parentId: '1', index: 0, node: { id: a[0], title: '' } }]);
        }
        return undefined;
      case 'move':
        return find(a[0])[0];
      default:
        return undefined;
    }
  }

  private history(fn: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    const item = (s: Saved): Json => ({ id: s.url, url: s.url, title: s.title, lastVisitTime: s.time, visitCount: 1, typedCount: 0 });
    switch (fn) {
      case 'search': {
        const text = str(o['text']).toLowerCase();
        const from = o['startTime'] === undefined ? Date.now() - 86400000 : Number(o['startTime']);
        const to = Number(o['endTime'] || Date.now());
        return this.os.history().filter(s => s.time >= from && s.time <= to && (!text || (s.title + ' ' + s.url).toLowerCase().includes(text)))
          .slice(0, Number(o['maxResults'] || 100)).map(item);
      }
      case 'getVisits':
        return this.os.history().filter(s => s.url === o['url']).map((s, i) => ({ id: s.url, visitId: String(i), visitTime: s.time, referringVisitId: '0', transition: 'link' }));
      case 'deleteUrl':
        this.os.removeHistory(str(o['url']), 0, Number.MAX_SAFE_INTEGER);
        return undefined;
      case 'deleteRange':
        this.os.removeHistory('', Number(o['startTime']), Number(o['endTime']));
        return undefined;
      case 'deleteAll':
        this.os.removeHistory('', 0, Number.MAX_SAFE_INTEGER);
        return undefined;
      case 'get': {
        const n = new Map<string, number>();
        this.os.history().forEach(s => n.set(s.url, (n.get(s.url) || 0) + 1));
        return Array.from(n.entries()).sort((p, q) => q[1] - p[1]).slice(0, 10).map(e => {
          const s = this.os.history().find(h => h.url === e[0]);
          return { url: e[0], title: s ? s.title : '' };
        });
      }
      default:
        return undefined;
    }
  }

  private downloads(fn: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    const item = (d: DownloadInfo): Json => ({
      id: d.id, url: d.url, finalUrl: d.url, filename: d.filename, mime: d.mime, state: d.state, bytesReceived: d.received, totalBytes: d.total,
      fileSize: d.total, startTime: new Date(d.startTime).toISOString(), paused: false, canResume: false, danger: 'safe', exists: true, incognito: false
    });
    switch (fn) {
      case 'download': {
        const u = str(o['url']);
        if (!/^(https?|data|blob):/i.test(u)) {
          throw new Error('Invalid URL.');
        }
        return this.os.download(u, str(o['filename']).split('/').pop() || '');
      }
      case 'search':
        return this.os.downloads().filter(d => (o['id'] === undefined || d.id === o['id']) && (o['url'] === undefined || d.url === o['url']) &&
          (o['state'] === undefined || d.state === o['state'])).map(item);
      case 'cancel':
        this.os.cancelDownload(Number(a[0]));
        return undefined;
      case 'erase':
        return [];
      default:
        return undefined;
    }
  }

  private async permissions(x: Ext, fn: string, a: unknown[]): Promise<unknown> {
    const perms = strings(obj(a[0])['permissions']);
    const origins = strings(obj(a[0])['origins']);
    const covered = (p: string): boolean => x.hosts.includes(p) || x.hostMatcher.all || x.canReach(p.replace(/^\*:/, 'https:').replace('://*.', '://').replace(/\*/g, 'x'));
    switch (fn) {
      case 'getAll':
        return { permissions: x.granted, origins: x.hosts };
      case 'contains':
        return perms.every(p => x.can(p)) && origins.every(covered);
      case 'request': {
        const np = perms.filter(p => !x.can(p));
        const no = origins.filter(p => !covered(p));
        if (np.some(p => !x.manifest.optional.includes(p)) || no.some(p => !patternSource(p))) {
          throw new Error('Only permissions specified in the manifest may be requested.');
        }
        if (!np.length && !no.length) {
          return true;
        }
        const m = new Manifest();
        m.permissions = np;
        m.hosts = no;
        if (!(await this.os.confirm(x.id, x.name, abilities(m).map((i: Ability) => i.text)))) {
          return false;
        }
        x.granted = x.granted.concat(np);
        x.setHosts(x.hosts.concat(no));
        this.saveState(x);
        this.emitTo(x, 'permissions.onAdded', [{ permissions: np, origins: no }]);
        return true;
      }
      case 'remove':
        if (perms.some(p => x.manifest.permissions.includes(p))) {
          throw new Error('You cannot remove required permissions.');
        }
        x.granted = x.granted.filter(p => !perms.includes(p));
        x.setHosts(x.hosts.filter(p => !origins.includes(p)));
        this.saveState(x);
        this.emitTo(x, 'permissions.onRemoved', [{ permissions: perms, origins }]);
        return true;
      default:
        return undefined;
    }
  }

  private small(x: Ext, name: string, a: unknown[]): unknown {
    const o = obj(a[0]);
    switch (name) {
      case 'net.fetch': {
        const q = a[0] as NetCall;
        if (!x.canReach(q.url)) {
          throw new Error('blocked by CORS policy: the extension has no permission for ' + fullHost(q.url));
        }
        return this.os.fetch(q);
      }
      case 'alarms.create': {
        const n = str(a[0]);
        const i = obj(a[1]);
        const every = Number(i['periodInMinutes'] || 0);
        const when = Number(i['when'] || 0) || Date.now() + Number(i['delayInMinutes'] === undefined ? every : i['delayInMinutes']) * 60000;
        const v: Json = { name: n, scheduledTime: when };
        if (every) {
          v['periodInMinutes'] = every;
        }
        x.alarms.set(n, v);
        this.arm(x, n);
        this.saveState(x);
        return undefined;
      }
      case 'alarms.get':
        return x.alarms.get(str(a[0])) || undefined;
      case 'alarms.getAll':
        return Array.from(x.alarms.values());
      case 'alarms.clear':
      case 'alarms.clearAll': {
        const gone = name === 'alarms.clear' ? [str(a[0])] : Array.from(x.alarms.keys());
        const had = gone.some(k => x.alarms.has(k));
        gone.forEach(k => {
          clearTimeout(x.timers.get(k));
          x.timers.delete(k);
          x.alarms.delete(k);
        });
        this.saveState(x);
        return had;
      }
      case 'notifications.create':
      case 'notifications.update': {
        const id = str(a[0]) || 'n' + this.seq++;
        const v = obj(a[1]);
        x.notes.add(id);
        this.os.notify(x.id, id, str(v['title']) || x.name, str(v['message']));
        return name.endsWith('create') ? id : true;
      }
      case 'notifications.clear':
        this.os.clearNotification(x.id, str(a[0]));
        return x.notes.delete(str(a[0]));
      case 'notifications.getAll': {
        const all: Json = {};
        x.notes.forEach(n => {
          all[n] = true;
        });
        return all;
      }
      case 'notifications.getPermissionLevel':
        return 'granted';
      case 'webNavigation.getAllFrames':
      case 'webNavigation.getFrame': {
        const t = this.tab(x, o['tabId']);
        const frames = [{ frameId: 0, parentFrameId: -1, url: t.url, errorOccurred: false }].concat(Array.from(this.ctxs.values())
          .filter(c => c.ext === x && c.tab === t.id && !c.top).map(c => ({ frameId: c.frame, parentFrameId: 0, url: c.url, errorOccurred: false })));
        return name.endsWith('getFrame') ? frames.find(f => f.frameId === o['frameId']) || null : frames;
      }
      case 'management.getSelf':
        return this.info(x);
      case 'management.getAll':
        return Array.from(this.exts.values()).filter(e => e === x || x.can('management')).map(e => this.info(e));
      case 'management.uninstallSelf':
        this.os.uninstall(x.id);
        return undefined;
      case 'idle.queryState':
        return 'active';
      case 'commands.getAll': {
        const cmds = obj(x.manifest.raw['commands']);
        return Object.keys(cmds).map(k => ({ name: k, description: str(obj(cmds[k])['description']), shortcut: '' }));
      }
      case 'search.query':
        if (str(o['text'])) {
          this.os.search(str(o['text']));
        }
        return undefined;
      case 'sessions.getRecentlyClosed':
        return this.os.closedTabs().slice(0, Number(o['maxResults'] || 25)).map((s, i) => ({ lastModified: Math.floor(s.time / 1000), tab: { sessionId: String(i), title: s.title, url: s.url, index: 0, windowId: 1 } }));
      case 'sidePanel.setOptions':
        x.panel = str(o['path']).replace(/^\//, '') || x.panel;
        return undefined;
      case 'sidePanel.getOptions':
        return { enabled: true, path: x.panel || str(obj(x.manifest.raw['side_panel'])['default_path']) };
      case 'sidePanel.getPanelBehavior':
        return { openPanelOnActionClick: false };
      case 'sidePanel.open': {
        const p = x.panel || str(obj(x.manifest.raw['side_panel'])['default_path']);
        if (!p) {
          throw new Error('No side panel.');
        }
        this.os.openPopup(x.id, p.replace(/^\//, ''));
        return undefined;
      }
      case 'identity.launchWebAuthFlow':
      case 'identity.getAuthToken':
        throw new Error('Signing in through the browser is not available in Air.');
      case 'identity.getProfileUserInfo':
        return { email: '', id: '' };
      default:
        return undefined;
    }
  }

  private info(x: Ext): Json {
    return {
      id: x.id, name: x.name, shortName: x.name, description: x.manifest.description, version: x.manifest.version, enabled: x.enabled, mayDisable: true,
      type: 'extension', installType: 'normal', optionsUrl: x.manifest.options ? x.base + x.manifest.options : '', permissions: x.granted,
      hostPermissions: x.hosts, offlineEnabled: false
    };
  }

  // ---- what the browser tells the host ----------------------------------------------------------------------------------

  /** A notification an extension posted was tapped. */
  noteClicked(id: string, note: string): void {
    const x = this.exts.get(id);
    if (x) {
      this.background(x).then(() => this.emitTo(x, 'notifications.onClicked', [note]));
    }
  }

  tabCreated(id: number): void {
    this.eachTab(id, 'tabs.onCreated', (x, t) => [this.tabJson(x, t)]);
  }

  tabActivated(id: number): void {
    this.emit('tabs.onActivated', [{ tabId: id, windowId: 1 }]);
    this.emit('tabs.onHighlighted', [{ tabIds: [id], windowId: 1 }]);
  }

  tabRemoved(id: number): void {
    this.webGone(id);
    this.exts.forEach(x => {
      x.tabBadge.delete(id);
      x.blocked.delete(id);
    });
    this.emit('tabs.onRemoved', [id, { windowId: 1, isWindowClosing: false }]);
  }

  /** `change` is what is new: { status, url, title, audible, favIconUrl }. */
  tabUpdated(id: number, change: Json): void {
    if (change['status'] === 'loading' && change['url']) {
      this.exts.forEach(x => {
        x.tabBadge.delete(id);
        x.blocked.delete(id);
      });
    }
    this.eachTab(id, 'tabs.onUpdated', (x, t) => {
      const see = x.can('tabs') || x.canReach(t.url);
      const c: Json = {};
      Object.keys(change).filter(k => see || k === 'status' || k === 'audible').forEach(k => {
        c[k] = change[k];
      });
      return [id, c, this.tabJson(x, t)];
    });
  }

  private eachTab(id: number, name: string, args: (x: Ext, t: TabInfo) => unknown[]): void {
    const t = this.os.tabs().find(i => i.id === id);
    if (t) {
      this.listeners(null, name).forEach(c => this.push(c, { t: 'ev', name, args: args(c.ext, t) }));
    }
  }

  /** onBeforeNavigate, onCommitted, onDOMContentLoaded, onCompleted, onErrorOccurred or onHistoryStateUpdated. */
  navigation(name: string, tab: number, url: string): void {
    const full = 'webNavigation.' + name;
    const d = { tabId: tab, url, frameId: 0, parentFrameId: -1, timeStamp: Date.now(), processId: 1, transitionType: 'link', transitionQualifiers: [] as string[] };
    this.listeners(null, full).forEach(c => {
      const f = obj(obj(c.subs.get(full))['filter'])['url'];
      if (!Array.isArray(f) || (f as Json[]).some(r => ExtHost.urlFilter(r, url))) {
        this.push(c, { t: 'ev', name: full, args: [d] });
      }
    });
  }

  private static urlFilter(f: Json, url: string): boolean {
    const host = fullHost(url);
    const a = parse(url);
    const has = (k: string, test: (v: string) => boolean): boolean => f[k] === undefined || test(str(f[k]));
    return has('hostEquals', v => host === v) && has('hostSuffix', v => ('.' + host).endsWith(v)) && has('hostContains', v => ('.' + host).includes(v)) &&
      has('hostPrefix', v => host.startsWith(v)) && has('urlContains', v => url.includes(v)) && has('urlPrefix', v => url.startsWith(v)) &&
      has('urlEquals', v => url === v) && has('urlSuffix', v => url.endsWith(v)) && has('urlMatches', v => new RegExp(v).test(url)) &&
      has('pathPrefix', v => !!a && a.path.startsWith(v)) && has('pathContains', v => !!a && a.path.includes(v)) && has('pathEquals', v => !!a && a.path === v) &&
      (!Array.isArray(f['schemes']) || (!!a && (f['schemes'] as string[]).includes(a.scheme)));
  }

  /**
   * Every request passes here. declarativeNetRequest rules decide at once. webRequest listeners live in a page and
   * answer a moment later, which is too late for the request itself: a "cancel" is remembered and used from then on.
   */
  request(q: NetRequest, tab: number): Outcome {
    let win: Outcome = { kind: '', url: '' };
    for (const x of this.exts.values()) {
      if (!x.enabled) {
        continue;
      }
      if (x.learned.has(q.url) && q.type !== 'main_frame') {
        this.count(x, tab);
        return { kind: 'block', url: '' };
      }
      const sets = x.activeRules();
      if (sets.length) {
        const r = decide(sets, q, x.base);
        const allowed = r.kind === 'block' || r.kind === 'upgrade' || x.canReach(q.url);
        if (r.kind && allowed) {
          this.count(x, tab);
          if (r.kind === 'block') {
            return r;
          }
          win = win.kind ? win : r;
        }
      }
    }
    this.observe(q, tab);
    return win;
  }

  private count(x: Ext, tab: number): void {
    x.blocked.set(tab, (x.blocked.get(tab) || 0) + 1);
    if (x.badgeCounts) {
      this.os.changed();
    }
  }

  private observe(q: NetRequest, tab: number): void {
    for (const c of this.listeners(null, 'webRequest.onBeforeRequest')) {
      const sub = obj(c.subs.get('webRequest.onBeforeRequest'));
      const f = obj(sub['filter']);
      const types = strings(f['types']);
      if (!c.ext.canReach(q.url) || (types.length && !types.includes(q.type)) || !this.compiled(strings(f['urls'])).test(q.url)) {
        continue;
      }
      const id = this.seq++;
      const d: Json = {
        requestId: String(id), url: q.url, method: q.method, tabId: tab, type: q.type, frameId: 0,
        parentFrameId: -1, timeStamp: Date.now(), initiator: q.initiator, documentUrl: q.initiator, originUrl: q.initiator
      };
      if (strings(sub['extra']).includes('blocking')) {
        const x = c.ext;
        this.results.set(id, {
          left: new Set<number>(),
          done: () => {
            if (x.learned.size > 20000) {
              x.learned.clear();
            }
            x.learned.add(q.url);
          },
          fail: () => {}
        });
        this.push(c, { t: 'req', rid: id, name: 'webRequest.onBeforeRequest', args: [d] });
      } else {
        this.push(c, { t: 'ev', name: 'webRequest.onBeforeRequest', args: [d] });
      }
    }
    this.listeners(null, 'webRequest.onCompleted').filter(c => c.ext.canReach(q.url)).forEach(c => this.push(c, {
      t: 'ev', name: 'webRequest.onCompleted',
      args: [{ requestId: '0', url: q.url, method: q.method, tabId: tab, type: q.type, frameId: 0, timeStamp: Date.now(), statusCode: 200, fromCache: false }]
    }));
  }

  private matchers: Map<string, Matcher> = new Map<string, Matcher>();

  private compiled(urls: string[]): Matcher {
    const k = urls.join(' ');
    let m = this.matchers.get(k);
    if (!m) {
      m = new Matcher(urls.length ? urls : ['<all_urls>']);
      this.matchers.set(k, m);
    }
    return m;
  }
}

export interface ExtFile {
  ext: Ext;
  path: string;
}
