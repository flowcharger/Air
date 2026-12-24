// Downloads. HarmonyOS 4.1 and later: the engine does the work, so sign-ins, forms and blob files come along. Before that Air
// fetches the file itself, with the site's cookies. Finished files are looked at by Air Sentinel before they can be opened.
import webview from '@ohos.web.webview';
import { scan } from '../core/Antivirus';
import { bytesText } from '../core/Text';
import { extOf, fileNameFor, isRiskyFile, isWeb, mimeForExt } from '../core/Urls';
import { DownloadInfo } from '../ext/ExtTypes';
import { Files } from '../native/Files';
import { FileFetch } from '../native/Net';
import { Sys } from '../native/Sys';
import { readDataUrl } from '../web/Kind';
import { Air } from './Air';
import { Ui } from './Ui';

export enum DlState {
  RUNNING = 0,
  DONE = 1,
  FAILED = 2,
  PAUSED = 3
}

export interface DlRecord {
  id: number;
  url: string;
  name: string;
  file: string;
  mime: string;
  state: DlState;
  received: number;
  total: number;
  time: number;
  error: string;
  /** What Air Sentinel found. */
  danger: string;
  isPrivate: boolean;
}

export class Downloads {
  list: DlRecord[] = [];
  /** Told when a file is complete: the island says so. */
  finished: (d: DlRecord) => void = () => {};
  private path: string = `${Files.root}/data/downloads.json`;
  private timer: number = -1;
  private nextId: number = 1;
  private fetches: Map<number, FileFetch> = new Map<number, FileFetch>();
  private items: Map<number, webview.WebDownloadItem> = new Map<number, webview.WebDownloadItem>();
  private byGuid: Map<string, number> = new Map<string, number>();
  private asked: Map<string, number> = new Map<string, number>();

  constructor() {
    try {
      const t = Files.read(this.path);
      this.list = t ? JSON.parse(t) as DlRecord[] : [];
    } catch (e) {
      this.list = [];
    }
    this.list.forEach((d: DlRecord) => {
      this.nextId = Math.max(this.nextId, d.id + 1);
      if (d.state === DlState.RUNNING) {
        d.state = DlState.PAUSED;
        d.received = Files.size(d.file);
      }
    });
  }

  private save(): void {
    if (this.timer === -1) {
      this.timer = setTimeout(() => {
        this.timer = -1;
        this.write();
      }, 1000);
    }
    Ui.bump();
  }

  private write(): void {
    Files.write(this.path, JSON.stringify(this.list.filter((d: DlRecord) => !d.isPrivate)));
  }

  flush(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
      this.write();
    }
  }

  get running(): number {
    return this.list.filter((d: DlRecord) => d.state === DlState.RUNNING).length;
  }

  private freePath(name: string): string {
    const dir = `${Files.root}/downloads`;
    const e = extOf(name);
    const stem = e ? name.substring(0, name.length - e.length - 1) : name;
    let path = `${dir}/${name}`;
    let n = 1;
    while (Files.exists(path) || this.list.some((d: DlRecord) => d.file === path)) {
      path = e ? `${dir}/${stem} (${n}).${e}` : `${dir}/${stem} (${n})`;
      n++;
    }
    return path;
  }

  private add(url: string, name: string, mime: string, total: number, isPrivate: boolean): DlRecord {
    const file = this.freePath(name);
    const type = mime && mime !== 'application/octet-stream' ? mime : mimeForExt(extOf(name));
    const d: DlRecord = {
      id: this.nextId++, url: url.length > 4096 ? '' : url, name: file.substring(file.lastIndexOf('/') + 1), file: file, mime: type,
      state: DlState.RUNNING, received: 0, total: total, time: Date.now(), error: '', danger: '', isPrivate: isPrivate
    };
    this.list = [d].concat(this.list);
    this.save();
    return d;
  }

  /** The question before a program, a script or a file from an open connection. */
  private async clear(name: string, mime: string, url: string): Promise<boolean> {
    if (!Air.prefs.warnDownloads) {
      return true;
    }
    const open = url.toLowerCase().startsWith('http://');
    if (!isRiskyFile(name, mime) && !open) {
      return true;
    }
    return Ui.confirm('Download this file?', `${name}\n\n` + (open ? 'It comes over a connection that isn\'t secure, so it could have been changed on the way.' :
      'Files of this kind can change or harm a device. Only keep it if you trust where it came from.'), 'Download', 'Cancel', true);
  }

  // ---- the engine's own downloads

  /** Joins a web view's downloads to the list. */
  attach(c: webview.WebviewController, isPrivate: boolean): void {
    if (Sys.api < 11) {
      return;
    }
    const g = new webview.WebDownloadDelegate();
    g.onBeforeDownload((i: webview.WebDownloadItem) => {
      this.before(i, isPrivate);
    });
    g.onDownloadUpdated((i: webview.WebDownloadItem) => {
      const d = this.of(i);
      if (d && d.state === DlState.RUNNING) {
        d.received = i.getReceivedBytes();
        d.total = i.getTotalBytes();
        this.save();
      }
    });
    g.onDownloadFinish((i: webview.WebDownloadItem) => {
      const d = this.of(i);
      if (d) {
        d.received = i.getReceivedBytes();
        this.done(d);
      }
      this.forget(i);
    });
    g.onDownloadFailed((i: webview.WebDownloadItem) => {
      const d = this.of(i);
      if (d && d.state === DlState.RUNNING) {
        d.state = DlState.FAILED;
        d.error = 'The download stopped';
        this.save();
      }
      this.forget(i);
    });
    c.setDownloadDelegate(g);
  }

  private of(i: webview.WebDownloadItem): DlRecord | undefined {
    const id = this.byGuid.get(i.getGuid());
    return this.list.find((d: DlRecord) => d.id === id);
  }

  private forget(i: webview.WebDownloadItem): void {
    const id = this.byGuid.get(i.getGuid());
    this.byGuid.delete(i.getGuid());
    if (id !== undefined) {
      this.items.delete(id);
    }
  }

  private async before(i: webview.WebDownloadItem, isPrivate: boolean): Promise<void> {
    const url = i.getUrl();
    const mime = i.getMimeType();
    const given = i.getSuggestedFileName();
    const name = fileNameFor(url, given ? `attachment; filename="${given.replace(/"/g, '')}"` : '', mime);
    if (Air.ext.isPackage(url, name)) {
      i.cancel();
      Air.ext.addFromUrl(url);
      return;
    }
    if (!await this.clear(name, mime, url)) {
      i.cancel();
      return;
    }
    const known = this.asked.get(url);
    this.asked.delete(url);
    const old = this.list.find((x: DlRecord) => x.id === known);
    const d = old ? old : this.add(url, name, mime, i.getTotalBytes(), isPrivate);
    d.state = DlState.RUNNING;
    d.error = '';
    this.byGuid.set(i.getGuid(), d.id);
    this.items.set(d.id, i);
    try {
      i.start(d.file);
      Sys.toast('Downloading ' + d.name);
    } catch (e) {
      d.state = DlState.FAILED;
      d.error = 'It could not be saved';
    }
    this.save();
  }

  // ---- Air's own downloads

  /** Starts a download by address. Returns its number, or -1 when the person said no. */
  async start(url: string, disposition: string = '', mime: string = '', name: string = '', isPrivate: boolean = false): Promise<number> {
    const file = name ? name.replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_') : fileNameFor(url, disposition, mime);
    if (Air.ext.isPackage(url, file)) {
      Air.ext.addFromUrl(url);
      return -1;
    }
    const t = Air.browser.active();
    if (url.startsWith('blob:')) {
      if (t && Sys.api >= 11) {
        t.controller.startDownload(url);
      } else {
        Sys.toast('This HarmonyOS version can\'t save files a page makes itself.');
      }
      return -1;
    }
    if (!await this.clear(file, mime, url)) {
      return -1;
    }
    if (url.startsWith('data:')) {
      const x = readDataUrl(url);
      if (!x) {
        return -1;
      }
      const d = this.add('', file, x.mime, 0, isPrivate);
      Files.write(d.file, x.base64 ? Files.fromBase64(x.data).slice().buffer as ArrayBuffer : x.data);
      this.done(d);
      return d.id;
    }
    if (!isWeb(url)) {
      return -1;
    }
    const d = this.add(url, file, mime, 0, isPrivate);
    Sys.toast('Downloading ' + d.name);
    this.run(d, 0);
    return d.id;
  }

  private async run(d: DlRecord, from: number): Promise<void> {
    d.state = DlState.RUNNING;
    d.error = '';
    const f = new FileFetch(d.url, d.file, (p: FileFetch) => {
      d.received = p.received;
      d.total = p.total;
      this.save();
    });
    this.fetches.set(d.id, f);
    this.save();
    try {
      const head: Record<string, string> = {};
      const c = d.isPrivate ? '' : Air.browser.cookies(d.url);
      if (c) {
        head['cookie'] = c;
      }
      await f.run(head, from);
      this.done(d);
    } catch (e) {
      if (d.state === DlState.RUNNING) {
        d.state = DlState.FAILED;
        d.error = (e as Error).message;
      }
      this.save();
    }
    this.fetches.delete(d.id);
  }

  private done(d: DlRecord): void {
    d.state = DlState.DONE;
    d.received = Files.size(d.file);
    d.total = d.received;
    if (Air.prefs.antivirus) {
      const v = scan(d.name, d.url, Files.bytes(d.file, 65536));
      if (v.danger) {
        d.danger = v.reasons.join(' ');
        Ui.tell('Air Sentinel found something', `${d.name}\n\n${d.danger}\n\nIt was kept, but think twice before you open it.`);
      }
    }
    this.save();
    this.finished(d);
    if (!d.isPrivate) {
      Sys.notify(2000 + d.id % 900, 'Download finished', `${d.name}  ·  ${bytesText(d.received)}`, 'chrome://downloads');
    }
    Sys.toast(d.name + ' is ready');
  }

  pause(d: DlRecord): void {
    const f = this.fetches.get(d.id);
    const i = this.items.get(d.id);
    d.state = DlState.PAUSED;
    if (f) {
      f.stop();
    } else if (i) {
      i.pause();
    }
    this.save();
  }

  resume(d: DlRecord): void {
    const i = this.items.get(d.id);
    if (i) {
      d.state = DlState.RUNNING;
      i.resume();
      this.save();
    } else if (d.url) {
      // A stopped engine download starts over; one of Air's own goes on where it was.
      this.run(d, d.state === DlState.PAUSED ? Files.size(d.file) : 0);
    } else {
      Sys.toast('Open the page again to download this file.');
    }
  }

  cancel(d: DlRecord): void {
    const f = this.fetches.get(d.id);
    const i = this.items.get(d.id);
    d.state = DlState.FAILED;
    d.error = 'Cancelled';
    if (f) {
      f.stop();
    }
    if (i) {
      i.cancel();
    }
    this.save();
  }

  async open(d: DlRecord): Promise<void> {
    if (!Files.exists(d.file)) {
      Sys.toast('The file is no longer there.');
      return;
    }
    if (d.danger && !await Ui.confirm('Open it anyway?', d.danger, 'Open', 'Cancel', true)) {
      return;
    }
    if (!await Sys.openFile(d.file, d.mime)) {
      Sys.toast('No app here can open this file. You can save it to a folder instead.');
    }
  }

  async saveTo(d: DlRecord): Promise<void> {
    const r = await Sys.saveCopy(d.file, d.name);
    if (r !== undefined) {
      Sys.toast(r ? 'Saved' : 'Couldn\'t save the file.');
    }
  }

  async share(d: DlRecord): Promise<void> {
    if (!await Sys.shareFile(d.file, d.mime)) {
      Sys.toast('No app to share with.');
    }
  }

  /** `file` false only takes it off the list. */
  remove(d: DlRecord, file: boolean): void {
    if (d.state === DlState.RUNNING) {
      this.cancel(d);
    }
    if (file) {
      Files.remove(d.file);
    }
    this.list = this.list.filter((x: DlRecord) => x !== d);
    this.save();
  }

  clearList(): void {
    this.list = this.list.filter((d: DlRecord) => d.state === DlState.RUNNING);
    this.save();
  }

  /** For extensions. */
  info(): DownloadInfo[] {
    return this.list.filter((d: DlRecord) => !d.isPrivate).map((d: DlRecord): DownloadInfo => {
      const state = d.state === DlState.DONE ? 'complete' : d.state === DlState.FAILED ? 'interrupted' : 'in_progress';
      return { id: d.id, url: d.url, filename: d.name, mime: d.mime, state: state, received: d.received, total: d.total, startTime: d.time };
    });
  }

  /** Same as start(), but the number is known at once. */
  startForExtension(url: string, name: string): number {
    const id = this.nextId;
    this.start(url, '', '', name.split('/').pop() ?? '');
    return id;
  }
}
