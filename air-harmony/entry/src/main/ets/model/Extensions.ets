// Chrome and Firefox extensions: finding, adding, keeping and running them. The rules of the WebExtensions world are in
// ext/ (plain TypeScript, tested outside the phone); this file joins them to HarmonyOS.
import { widgetData } from '../native/Widget';
import zlib from '@ohos.zlib';
import fs from '@ohos.file.fs';
import formBindingData from '@ohos.app.form.formBindingData';
import formProvider from '@ohos.app.form.formProvider';
import webview from '@ohos.web.webview';
import image from '@ohos.multimedia.image';
import componentSnapshot from '@ohos.arkui.componentSnapshot';
import { extensionId, storeDownloadUrl, storeId, zipOffset } from '../ext/Crx';
import { Ext, ExtHost, ExtRecord } from '../ext/ExtHost';
import { DownloadInfo, ExtPlatform, NetCall, NetReply, TabInfo } from '../ext/ExtTypes';
import { abilities, Ability, Manifest, parseManifest, parseMessages } from '../ext/Manifest';
import { findDirectory, manifestFolder, readDirectory, safeName, ZipList } from '../ext/Zip';
import { Saved } from '../core/Library';
import { bytesText } from '../core/Text';
import { extOf, hostOf } from '../core/Urls';
import { Files } from '../native/Files';
import { FileFetch, Net } from '../native/Net';
import { Sys } from '../native/Sys';
import { Air } from './Air';
import { Tab } from './Tab';
import { Ask, Ui } from './Ui';

/** A web view that belongs to an extension: its background page or its pop-up. */
@Observed
export class ExtView {
  controller: webview.WebviewController = new webview.WebviewController();
  attached: boolean = false;

  readonly web: number;
  readonly ext: string;
  readonly url: string;

  constructor(web: number, ext: string, url: string) {
    this.web = web;
    this.ext = ext;
    this.url = url;
  }
}

export interface Meta {
  id: string;
  enabled: boolean;
  dir: string;
  version: string;
  source: string;
  added: number;
}

export interface Found {
  id: string;
  name: string;
  summary: string;
  icon: string;
  users: number;
  rating: number;
  url: string;
  author: string;
  /** How many people rated it. */
  votes: number;
  /** Its page on Mozilla's site. */
  page: string;
}

interface AmoFile { url: string }
interface AmoVersion { version: string; file: AmoFile }
interface AmoRatings { average: number; count: number }
interface AmoAuthor { name: string }
interface AmoItem {
  guid: string;
  name: Record<string, string> | string;
  summary: Record<string, string> | string | null;
  icon_url: string;
  average_daily_users: number;
  ratings: AmoRatings | null;
  current_version: AmoVersion;
  authors: AmoAuthor[] | null;
  url: string;
}
interface AmoPage { results: AmoItem[] }

function word(v: Record<string, string> | string | null): string {
  if (v === null || v === undefined) {
    return '';
  }
  if (typeof v === 'string') {
    return v;
  }
  const all = Object.values(v);
  return v['en-US'] ? v['en-US'] : all.length > 0 && typeof all[0] === 'string' ? all[0] : '';
}

/** How many the catalogue gives at a time. */
export const EXPLORE_PAGE: number = 24;

export class Extensions implements ExtPlatform {
  readonly host: ExtHost;
  metas: Meta[] = [];
  backgrounds: ExtView[] = [];
  popup: ExtView | null = null;
  /** What is happening while one is added. */
  busy: string = '';
  /** The one from the catalogue that is being added. */
  adding: string = '';
  private nextWeb: number = -10;
  private saves: Map<string, string> = new Map<string, string>();
  private saveTimer: number = -1;
  private notes: Map<number, string[]> = new Map<number, string[]>();

  constructor() {
    this.host = new ExtHost(this);
    this.host.setRandom(() => Air.random());
    this.host.shim = Files.raw('ext/shim.js').replace(/^(\s*\/\/[^\n]*\n)+/, '').trim();
  }

  // ---- start

  async begin(): Promise<void> {
    try {
      const t = Files.read(`${Files.root}/ext/list.json`);
      this.metas = t ? JSON.parse(t) as Meta[] : [];
    } catch (e) {
      this.metas = [];
    }
    for (const m of this.metas) {
      await this.start(m, '', '').catch(() => {
        m.enabled = false;
      });
    }
    Ui.bump();
  }

  private dir(id: string): string {
    return `${Files.root}/ext/${id}`;
  }

  private async start(m: Meta, why: string, before: string): Promise<void> {
    const at = `${this.dir(m.id)}/${m.dir}`;
    const manifest = Files.read(`${at}/manifest.json`);
    const r: ExtRecord = {
      id: m.id, manifest: manifest, messages: this.messagesOf(at, manifest), enabled: m.enabled,
      local: Files.read(`${this.dir(m.id)}/local.json`), sync: Files.read(`${this.dir(m.id)}/sync.json`), state: Files.read(`${this.dir(m.id)}/state.json`)
    };
    await this.host.load(r, why, before);
  }

  /** The words of an extension: in your language when it has them, on top of its own default language. */
  private messagesOf(at: string, manifest: string): string {
    const base = parseManifest(manifest, {} as Record<string, Object>).locale;
    if (!base) {
      return '';
    }
    const first = Files.read(`${at}/_locales/${base}/messages.json`);
    const mine = this.language().replace('-', '_');
    for (const l of [mine, mine.split('_')[0]]) {
      const text = l === base ? '' : Files.read(`${at}/_locales/${l}/messages.json`);
      if (text) {
        const all = parseMessages(first);
        const over = parseMessages(text);
        Object.keys(over).forEach((k: string) => {
          all[k] = over[k];
        });
        return JSON.stringify(all);
      }
    }
    return first;
  }

  private saveList(): void {
    Files.write(`${Files.root}/ext/list.json`, JSON.stringify(this.metas));
    Ui.bump();
  }

  meta(id: string): Meta | undefined {
    return this.metas.find((m: Meta) => m.id === id);
  }

  async setEnabled(id: string, on: boolean): Promise<void> {
    const m = this.meta(id);
    if (!m) {
      return;
    }
    m.enabled = on;
    this.saveList();
    if (on) {
      await this.host.enable(id);
    } else {
      this.host.disable(id);
    }
  }

  icon(id: string): string {
    const x = this.host.exts.get(id);
    const m = this.meta(id);
    return x && m && x.manifest.icon ? `file://${this.dir(id)}/${m.dir}/${x.manifest.icon.replace(/^\/+/, '')}` : '';
  }

  /** Path of one of an extension's files, or ''. */
  filePath(id: string, name: string): string {
    const m = this.meta(id);
    const clean = name.replace(/^\/+/, '');
    return m && safeName(clean) ? `${this.dir(id)}/${m.dir}/${clean}` : '';
  }

  // ---- adding. No limit on size: files go straight to storage and are never held in memory.

  isPackage(url: string, name: string): boolean {
    const e = extOf(name).toLowerCase();
    return e === 'crx' || (e === 'xpi' && hostOf(url).length > 0);
  }

  /** The Chrome Web Store page in a tab, as an extension number, or ''. */
  storePage(url: string): string {
    const h = hostOf(url);
    return h === 'chromewebstore.google.com' || (h === 'chrome.google.com' && url.includes('/webstore/')) ? storeId(url) : '';
  }

  async addFromStore(text: string): Promise<void> {
    const id = storeId(text);
    if (!id) {
      Sys.toast('That is not a Chrome Web Store link or number.');
      return;
    }
    await this.addFromUrl(storeDownloadUrl(id), id, 'chrome:' + id);
  }

  async addFromUrl(url: string, id: string = '', source: string = ''): Promise<void> {
    if (this.busy) {
      Sys.toast('Another extension is being added.');
      return;
    }
    const file = `${Files.cache}/new-extension.bin`;
    try {
      this.say('Downloading…');
      const f = new FileFetch(url, file, (p: FileFetch) => {
        this.say(`Downloading… ${bytesText(p.received)}` + (p.total > 0 ? ` of ${bytesText(p.total)}` : ''));
      });
      await f.run({} as Record<string, string>);
      await this.unpack(file, id, source ? source : url);
    } catch (e) {
      Ui.tell('It couldn\'t be added', this.why(e as Error));
    } finally {
      Files.remove(file);
      this.say('');
    }
  }

  async addFromFile(): Promise<void> {
    if (this.busy) {
      Sys.toast('Another extension is being added.');
      return;
    }
    const l = await Sys.pickFiles(1);
    if (l.length === 0) {
      return;
    }
    const file = `${Files.cache}/new-extension.bin`;
    try {
      this.say('Reading the file…');
      if (!Sys.bring(l[0], file)) {
        throw new Error('The file couldn\'t be read.');
      }
      await this.unpack(file, '', 'file');
    } catch (e) {
      Ui.tell('It couldn\'t be added', this.why(e as Error));
    } finally {
      Files.remove(file);
      this.say('');
    }
  }

  private why(e: Error): string {
    return e.message ? e.message : 'Something went wrong.';
  }

  private say(s: string): void {
    this.busy = s;
    Ui.bump();
  }

  private list(path: string): ZipList {
    const size = Files.size(path);
    const f = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const n = Math.min(size, 65557);
      const tail = new ArrayBuffer(n);
      fs.readSync(f.fd, tail, { offset: size - n });
      const at = findDirectory(new Uint8Array(tail), size);
      if (!at) {
        throw new Error('This file isn\'t an extension, or it is damaged.');
      }
      const dir = new ArrayBuffer(at[1]);
      fs.readSync(f.fd, dir, { offset: at[0] });
      const l = readDirectory(new Uint8Array(dir), (b: Uint8Array) => Files.decode(b.slice()));
      // A list that stops early would hide names from the check below. (The count wraps at 65536.)
      if (l.names.length % 65536 !== at[2]) {
        throw new Error('This file is damaged.');
      }
      return l;
    } finally {
      fs.closeSync(f);
    }
  }

  private async unpack(file: string, knownId: string, source: string): Promise<void> {
    this.say('Checking…');
    const at = zipOffset(Files.bytes(file, 65536));
    if (at < 0) {
      throw new Error('This file isn\'t an extension. Use a .crx, .xpi or .zip file.');
    }
    const zip = `${Files.cache}/new-extension.zip`;
    const stage = `${Files.root}/ext/new-${Date.now()}`;
    try {
      // A .crx is a zip behind a signature. Only the zip is wanted, copied piece by piece.
      const from = fs.openSync(file, fs.OpenMode.READ_ONLY);
      const to = fs.openSync(zip, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const buf = new ArrayBuffer(4194304);
        let pos = at;
        while (true) {
          const n = fs.readSync(from.fd, buf, { offset: pos });
          if (n <= 0) {
            break;
          }
          fs.writeSync(to.fd, buf, { length: n });
          pos += n;
        }
      } finally {
        fs.closeSync(from);
        fs.closeSync(to);
      }
      const l = this.list(zip);
      if (!l.names.every((n: string) => safeName(n))) {
        throw new Error('This file tries to write outside its own folder, so Air won\'t open it.');
      }
      const inner = manifestFolder(l.names);
      if (inner === null) {
        throw new Error('There is no extension in this file (manifest.json is missing).');
      }
      this.say(`Unpacking ${bytesText(l.size)}…`);
      Files.mkdir(stage);
      await zlib.decompressFile(zip, stage);
      await this.settle(stage, inner, knownId, source);
    } finally {
      Files.remove(zip);
      Files.remove(stage);
    }
  }

  private async settle(stage: string, inner: string, knownId: string, source: string): Promise<void> {
    const root = inner ? `${stage}/${inner.replace(/\/$/, '')}` : stage;
    const text = Files.read(`${root}/manifest.json`);
    let m: Manifest;
    try {
      const words = this.messagesOf(root, text);
      m = parseManifest(text, words ? parseMessages(words) : {} as Record<string, Object>);
    } catch (e) {
      throw new Error('Its manifest can\'t be read: ' + this.why(e as Error));
    }
    const id = knownId ? knownId : extensionId(m.key, m.geckoId ? m.geckoId : m.name);
    const old = this.meta(id);
    this.say('');
    const known = old ? this.host.exts.get(id) : undefined;
    const before = known ? known.manifest : null;
    const was = new Set<string>((before ? abilities(before) : []).map((a: Ability) => a.text));
    const can = abilities(m).filter((a: Ability) => !was.has(a.text));
    if (!old || can.length > 0) {
      if (!await this.confirmAdd(m, can, old !== undefined, `file://${root}/${m.icon.replace(/^\/+/, '')}`)) {
        return;
      }
    }
    const dir = 'v' + Date.now();
    Files.mkdir(this.dir(id));
    if (old) {
      this.host.disable(id);
    }
    fs.renameSync(root, `${this.dir(id)}/${dir}`);
    const meta: Meta = { id: id, enabled: true, dir: dir, version: m.version, source: source, added: old ? old.added : Date.now() };
    const previous = old ? `${this.dir(id)}/${old.dir}` : '';
    this.metas = this.metas.filter((x: Meta) => x.id !== id).concat([meta]);
    this.saveList();
    try {
      await this.start(meta, old ? 'update' : 'install', old ? old.version : '');
    } catch (e) {
      meta.enabled = false;
      this.saveList();
      throw new Error('It was added but couldn\'t start: ' + this.why(e as Error));
    }
    if (previous) {
      Files.remove(previous);
    }
    Sys.toast(old ? `${m.name} was updated` : `Added ${m.name}`);
  }

  private confirmAdd(m: Manifest, can: Ability[], update: boolean, icon: string): Promise<boolean> {
    return new Promise<boolean>((resolve: (v: boolean) => void) => {
      const a = new Ask(update ? `Update ${m.name}?` : `Add ${m.name}?`);
      const broad = can.some((x: Ability) => x.strong);
      a.kind = 'extension';
      a.icon = icon;
      a.message = 'Version ' + m.version;
      a.tag = can.length === 0 ? 'Needs no special access' : broad ? 'Asks for broad access' : 'Asks for limited access';
      a.danger = broad;
      a.lines = can.map((x: Ability) => x.text);
      a.strong = can.map((x: Ability) => x.strong);
      a.ok = update ? 'Update' : 'Add extension';
      a.done = (v: number) => resolve(v === 1);
      Ui.ask(a);
    });
  }

  async askRemove(id: string): Promise<void> {
    const x = this.host.exts.get(id);
    if (await Ui.confirm(`Remove ${x ? x.name : 'this extension'}?`, 'Its data is deleted too.', 'Remove')) {
      this.uninstall(id);
      Sys.toast('Removed');
    }
  }

  async update(id: string): Promise<void> {
    const m = this.meta(id);
    if (!m) {
      return;
    }
    if (m.source.startsWith('chrome:')) {
      await this.addFromStore(m.source.substring(7));
    } else if (m.source.startsWith('amo:')) {
      try {
        const r = await Net.send(`https://addons.mozilla.org/api/v5/addons/addon/${encodeURIComponent(m.source.substring(4))}/`);
        const i = JSON.parse(Files.decode(r.body)) as AmoItem;
        if (i.current_version.version === m.version) {
          Sys.toast('It is up to date.');
        } else {
          await this.addFromUrl(i.current_version.file.url, id, m.source);
        }
      } catch (e) {
        Sys.toast('Couldn\'t check for an update.');
      }
    } else {
      Sys.toast('This one was added from a file. Add the new file to update it.');
    }
  }

  /** Mozilla's catalogue: made for phones, and open to search. */
  /** Mozilla's catalogue. `sort`: 0 popular, 1 recommended, 2 top rated, 3 new. */
  async explore(text: string, sort: number, page: number): Promise<Found[]> {
    const by = ['&sort=users', '&promoted=recommended&sort=users', '&sort=rating', '&sort=updated'][sort];
    const q = text.trim() ? `&q=${encodeURIComponent(text.trim())}` : '';
    const r = await Net.send(`https://addons.mozilla.org/api/v5/addons/search/?app=android&type=extension&lang=en-US&page_size=${EXPLORE_PAGE}&page=${page}${by}${q}`);
    if (r.status !== 200) {
      throw new Error('The catalogue didn\'t answer.');
    }
    return (JSON.parse(Files.decode(r.body)) as AmoPage).results.map((i: AmoItem): Found => {
      return {
        id: i.guid, name: word(i.name), summary: word(i.summary), icon: i.icon_url, users: i.average_daily_users,
        rating: i.ratings ? i.ratings.average : 0, votes: i.ratings ? i.ratings.count : 0, url: i.current_version.file.url,
        author: i.authors && i.authors.length > 0 ? i.authors[0].name : '', page: i.url ? i.url : ''
      };
    });
  }

  async addFound(f: Found): Promise<void> {
    if (!this.busy) {
      this.adding = f.id;
    }
    await this.addFromUrl(f.url, extensionId('', f.id), 'amo:' + f.id);
    this.adding = '';
    Ui.bump();
  }

  has(f: Found): boolean {
    return this.meta(extensionId('', f.id)) !== undefined;
  }

  // ---- ExtPlatform: what the host asks of the browser

  tabs(): TabInfo[] {
    const n = AppStorage.get<number>('width');
    const h = AppStorage.get<number>('height');
    // Extensions do not see private tabs.
    return Air.browser.tabs.filter((t: Tab) => !t.isPrivate).map((t: Tab, i: number): TabInfo => {
      return {
        id: t.id, url: t.home ? 'about:newtab' : t.url, title: t.label(), index: i, active: t.id === Air.browser.activeId, incognito: false,
        loading: t.loading, favicon: '', audible: t.audible, muted: t.muted, discarded: !t.live && !t.home, width: n ? n : 400, height: h ? h : 800,
        zoom: Air.prefs.zoom
      };
    });
  }

  openTab(url: string, active: boolean): number {
    const b = Air.browser;
    const id = b.newTab('', false, active).id;
    const t = b.tab(id);
    if (t && url && url !== 'about:newtab') {
      b.go(t, url);
    }
    this.closePopup();
    if (active) {
      Ui.open('');
    }
    return id;
  }

  navigateTab(id: number, url: string): void {
    const t = Air.browser.tab(id);
    if (t) {
      Air.browser.go(t, url);
    }
  }

  activateTab(id: number): void {
    const t = Air.browser.tab(id);
    if (t) {
      Air.browser.select(t);
    }
  }

  muteTab(id: number, muted: boolean): void {
    const t = Air.browser.tab(id);
    if (t) {
      Air.browser.mute(t, muted);
    }
  }

  zoomTab(_id: number, percent: number): void {
    Air.browser.setZoom(percent);
  }

  closeTab(id: number): void {
    const t = Air.browser.tab(id);
    if (t) {
      Air.browser.close(t);
    }
  }

  reloadTab(id: number): void {
    const t = Air.browser.tab(id);
    if (t && t.attached && !t.home) {
      t.controller.refresh();
    }
  }

  historyStep(id: number, step: number): void {
    const t = Air.browser.tab(id);
    if (t) {
      if (step < 0) {
        Air.browser.back(t);
      } else {
        Air.browser.forward(t);
      }
    }
  }

  runInTab(id: number, code: string): boolean {
    const t = Air.browser.tab(id);
    if (!t || !t.attached || t.home || t.isPrivate) {
      return false;
    }
    Air.browser.run(t, code);
    return true;
  }

  poke(web: number): void {
    const code = 'window.dispatchEvent(new Event("airx"))';
    if (web > 0) {
      const t = Air.browser.tab(web);
      if (t) {
        Air.browser.run(t, code);
      }
      return;
    }
    const v = this.popup && this.popup.web === web ? this.popup : this.backgrounds.find((x: ExtView) => x.web === web);
    if (v && v.attached) {
      try {
        v.controller.runJavaScript(code).catch(() => {});
      } catch (e) {
        // Closed.
      }
    }
  }

  async capture(id: number): Promise<string> {
    const map = await componentSnapshot.get('web' + id);
    const packer = image.createImagePacker();
    const data = await packer.packing(map, { format: 'image/jpeg', quality: 85 });
    packer.release();
    map.release();
    return 'data:image/jpeg;base64,' + Files.toBase64(new Uint8Array(data));
  }

  readText(ext: string, path: string): Promise<string> {
    const p = this.filePath(ext, path);
    return p && Files.exists(p) ? fs.readText(p) : Promise.reject(new Error(`${path} is missing`));
  }

  save(ext: string, area: string, json: string): void {
    this.saves.set(`${this.dir(ext)}/${area}.json`, json);
    if (this.saveTimer === -1) {
      this.saveTimer = setTimeout(() => this.flush(), 500);
    }
  }

  flush(): void {
    clearTimeout(this.saveTimer);
    this.saveTimer = -1;
    this.saves.forEach((v: string, k: string) => {
      Files.write(k, v);
    });
    this.saves.clear();
  }

  startBackground(ext: string): void {
    const x = this.host.exts.get(ext);
    if (!x) {
      return;
    }
    const v = new ExtView(this.nextWeb--, ext, this.host.backgroundUrl(x));
    this.host.setBackground(ext, v.web);
    this.backgrounds = this.backgrounds.concat([v]);
    Ui.bump();
  }

  stopBackground(ext: string): void {
    this.backgrounds = this.backgrounds.filter((v: ExtView) => v.ext !== ext);
    if (this.popup && this.popup.ext === ext) {
      this.closePopup();
    }
    Ui.bump();
  }

  openPopup(ext: string, path: string): void {
    const x = this.host.exts.get(ext);
    if (x) {
      this.closePopup();
      this.popup = new ExtView(this.nextWeb--, ext, x.base + path.replace(/^\/+/, ''));
      Ui.closeLayers();
    }
  }

  closePopup(): void {
    if (this.popup) {
      const v = this.popup;
      this.popup = null;
      this.host.webGone(v.web);
      Ui.bump();
    }
  }

  /** The options page, in a tab of its own. */
  openOptions(x: Ext): void {
    this.openTab(x.base + x.manifest.options.replace(/^\/+/, ''), true);
  }

  confirm(ext: string, name: string, list: string[]): Promise<boolean> {
    return new Promise<boolean>((resolve: (v: boolean) => void) => {
      const a = new Ask(`Give ${name} more access?`);
      a.kind = 'extension';
      a.icon = this.icon(ext);
      a.tag = 'Asks for more access';
      a.danger = true;
      a.lines = list;
      a.strong = list.map((): boolean => true);
      a.ok = 'Allow';
      a.cancel = 'Don\'t allow';
      a.done = (v: number) => resolve(v === 1);
      Ui.ask(a);
    });
  }

  uninstall(ext: string): void {
    this.host.remove(ext);
    this.metas = this.metas.filter((m: Meta) => m.id !== ext);
    this.saveList();
    this.flush();
    if (ext) {
      Files.remove(this.dir(ext));
    }
  }

  changed(): void {
    AppStorage.setOrCreate<number>('scripts', this.host.revision);
    Ui.bump();
  }

  async fetch(call: NetCall): Promise<NetReply> {
    const h: Record<string, string> = {};
    call.headers.forEach((p: string[]) => {
      h[p[0]] = p[1];
    });
    if (call.credentials !== 'omit') {
      const c = Air.browser.cookies(call.url);
      if (c) {
        h['cookie'] = c;
      }
    }
    const body = call.body ? Files.fromBase64(call.body).slice().buffer as ArrayBuffer : null;
    const r = await Net.send(call.url, call.method, h, body, 60000);
    // The body arrives unpacked, whatever the server said.
    const heads = Object.entries(r.headers).filter((e: [string, string]) => !/^(set-cookie|content-encoding|content-length)$/.test(e[0]))
      .map((e: [string, string]) => [e[0], e[1]]);
    return { status: r.status, statusText: '', headers: heads, body: Files.toBase64(r.body), url: call.url };
  }

  cookies(url: string): string { return Air.browser.cookies(url); }
  setCookie(url: string, value: string): void { Air.browser.setCookie(url, value); }

  private noteNumber(ext: string, id: string): number {
    let found = -1;
    this.notes.forEach((v: string[], k: number) => {
      if (v[0] === ext && v[1] === id) {
        found = k;
      }
    });
    if (found < 0) {
      found = 70000 + this.notes.size;
      this.notes.set(found, [ext, id]);
    }
    return found;
  }

  notify(ext: string, id: string, title: string, message: string): void {
    const x = this.host.exts.get(ext);
    const n = this.noteNumber(ext, id);
    Sys.mayNotify().then((ok: boolean) => {
      if (ok) {
        Sys.notify(n, title, `${message}\n${x ? x.name : ''}`, `airnote:${n}`);
      }
    });
  }

  clearNotification(ext: string, id: string): void {
    Sys.unnotify(this.noteNumber(ext, id));
  }

  noteTapped(n: number): void {
    const v = this.notes.get(n);
    if (v) {
      this.host.noteClicked(v[0], v[1]);
    }
  }

  download(url: string, name: string): number { return Air.downloads.startForExtension(url, name); }
  downloads(): DownloadInfo[] { return Air.downloads.info(); }
  cancelDownload(id: number): void {
    const d = Air.downloads.list.find((x) => x.id === id);
    if (d) {
      Air.downloads.cancel(d);
    }
  }
  search(text: string): void { Air.browser.newTab(text, false); }
  bookmarks(): Saved[] { return Air.browser.bookmarks; }
  addBookmark(title: string, url: string): void { Air.browser.addBookmarks([{ title: title, url: url, time: Date.now() }]); }
  removeBookmark(url: string): void { Air.browser.removeBookmark(url); }
  history(): Saved[] { return Air.browser.history; }
  removeHistory(url: string, from: number, to: number): void { Air.browser.removeHistory(url, from, to); }
  closedTabs(): Saved[] { return Air.browser.closed; }
  language(): string { return Air.prefs.language ? Air.prefs.language : 'en'; }
  version(): string { return '2.0.0'; }

  // ---- the home-screen widget shows the first bookmarks

  async widget(): Promise<void> {
    try {
      const ids = JSON.parse(Files.read(`${Files.root}/data/widgets.json`) || '[]') as string[];
      for (const id of ids) {
        await formProvider.updateForm(id, formBindingData.createFormBindingData(widgetData()));
      }
    } catch (e) {
      // No widget on the home screen.
    }
  }
}
