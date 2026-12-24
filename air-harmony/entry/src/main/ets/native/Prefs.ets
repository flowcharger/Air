// Every setting, with the same names and starting values as on Android (Prefs.kt, SiteSettings.kt).
import { Files } from './Files';

type Value = string | number | boolean;

/** A small key and value file, saved shortly after the last change. */
export class KeyFile {
  private map: Map<string, Value> = new Map<string, Value>();
  private timer: number = -1;

  private path: string;

  constructor(path: string) {
    this.path = path;
    const text = Files.read(path);
    if (text) {
      try {
        const o = JSON.parse(text) as Record<string, Value>;
        Object.entries(o).forEach((e: [string, Value]) => {
          this.map.set(e[0], e[1]);
        });
      } catch (e) {
        // Damaged: keep a copy to look at and start fresh.
        Files.write(path + '.bad', text);
      }
    }
  }

  num(key: string, or: number): number {
    const v = this.map.get(key);
    return typeof v === 'number' && !isNaN(v) ? v : or;
  }

  flag(key: string, or: boolean): boolean {
    const v = this.map.get(key);
    return typeof v === 'boolean' ? v : or;
  }

  text(key: string, or: string): string {
    const v = this.map.get(key);
    return typeof v === 'string' ? v : or;
  }

  put(key: string, v: Value): void {
    if (this.map.get(key) === v) {
      return;
    }
    this.map.set(key, v);
    this.later();
  }

  drop(key: string): void {
    if (this.map.delete(key)) {
      this.later();
    }
  }

  private later(): void {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.flush(), 250);
  }

  flush(): void {
    clearTimeout(this.timer);
    this.timer = -1;
    const o: Record<string, Value> = {};
    this.map.forEach((v: Value, k: string) => {
      o[k] = v;
    });
    Files.write(this.path, JSON.stringify(o));
  }

  get dirty(): boolean {
    return this.timer !== -1;
  }
}

const clamp = (v: number, lo: number, hi: number): number => Math.max(lo, Math.min(hi, Math.round(v)));

export class Prefs {
  private f: KeyFile = new KeyFile(`${Files.root}/data/settings.json`);

  flush(): void {
    if (this.f.dirty) {
      this.f.flush();
    }
  }

  get adBlockOwn(): boolean { return this.f.flag('adBlock', true); }
  get adBlock(): boolean { return this.adBlockOwn && this.extAdBlock; }
  set adBlock(v: boolean) { this.f.put('adBlock', v); }
  get extAdBlock(): boolean { return this.f.flag('extAdBlock', true); }
  set extAdBlock(v: boolean) { this.f.put('extAdBlock', v); }
  get adLevel(): number { return clamp(this.f.num('adLevel', 1), 0, 3); }
  set adLevel(v: number) { this.f.put('adLevel', clamp(v, 0, 3)); }
  get suggestions(): boolean { return this.f.flag('suggestions', true); }
  set suggestions(v: boolean) { this.f.put('suggestions', v); }
  get bgFit(): number { return clamp(this.f.num('bgFit', 0), 0, 3); }
  set bgFit(v: number) { this.f.put('bgFit', clamp(v, 0, 3)); }
  get bgDim(): number { return clamp(this.f.num('bgDim', 0), 0, 60); }
  set bgDim(v: number) { this.f.put('bgDim', clamp(v, 0, 60)); }
  get bgPreset(): number { return clamp(this.f.num('bgPreset', 0), 0, 4); }
  set bgPreset(v: number) { this.f.put('bgPreset', clamp(v, 0, 4)); }
  get bgPicture(): boolean { return this.f.flag('bgPicture', false); }
  set bgPicture(v: boolean) { this.f.put('bgPicture', v); }
  get totalBlocked(): number { return this.f.num('totalBlocked', 0); }
  set totalBlocked(v: number) { this.f.put('totalBlocked', v); }
  get statsOn(): boolean { return this.f.flag('statsOn', true); }
  set statsOn(v: boolean) { this.f.put('statsOn', v); }
  get bookmarkBar(): boolean { return this.f.flag('bookmarkBar', true); }
  set bookmarkBar(v: boolean) { this.f.put('bookmarkBar', v); }
  get bgPlay(): boolean { return this.f.flag('bgPlay', true); }
  set bgPlay(v: boolean) { this.f.put('bgPlay', v); }
  get directSearch(): boolean { return this.f.flag('directSearch', false); }
  set directSearch(v: boolean) { this.f.put('directSearch', v); }
  get safeSearch(): boolean { return this.f.flag('safeSearch', true); }
  set safeSearch(v: boolean) { this.f.put('safeSearch', v); }
  get desktop(): boolean { return this.f.flag('desktop', false); }
  set desktop(v: boolean) { this.f.put('desktop', v); }
  /** 0 follows the system, 1 light, 2 dark. */
  get theme(): number { return clamp(this.f.num('theme', 0), 0, 2); }
  set theme(v: number) { this.f.put('theme', clamp(v, 0, 2)); }
  get ramLimitOn(): boolean { return this.f.flag('ramLimitOn', false); }
  set ramLimitOn(v: boolean) { this.f.put('ramLimitOn', v); }
  get ramLimitMb(): number { return this.f.num('ramLimitMb', 1536); }
  set ramLimitMb(v: number) { this.f.put('ramLimitMb', v); }
  get sponsored(): boolean { return this.f.flag('sponsored', true); }
  set sponsored(v: boolean) { this.f.put('sponsored', v); }
  /** 0 Wikipedia, 1 Perplexity button, 2 off. */
  get overview(): number { return clamp(this.f.num('overview', 2), 0, 2); }
  set overview(v: number) { this.f.put('overview', clamp(v, 0, 2)); }
  get secureTabs(): boolean { return this.f.flag('secureTabs', true); }
  set secureTabs(v: boolean) { this.f.put('secureTabs', v); }
  get restoreTabs(): boolean { return this.f.flag('restoreTabs', true); }
  set restoreTabs(v: boolean) { this.f.put('restoreTabs', v); }
  get session(): string { return this.f.text('session', ''); }
  set session(v: string) { this.f.put('session', v); }
  get searchEngine(): number { return this.f.num('searchEngine', 1); }
  set searchEngine(v: number) { this.f.put('searchEngine', v); }
  get customEngine(): string { return this.f.text('customEngine', ''); }
  set customEngine(v: string) { this.f.put('customEngine', v); }
  get newsOn(): boolean { return this.f.flag('newsOn', true); }
  set newsOn(v: boolean) { this.f.put('newsOn', v); }
  get newsSources(): string[] { return this.f.text('newsSources', 'bbc,aljazeera,dw,verge').split(',').filter((s: string) => s.length > 0); }
  set newsSources(v: string[]) { this.f.put('newsSources', v.join(',')); }
  get pageFit(): number { return clamp(this.f.num('pageFit', 100), 50, 120); }
  set pageFit(v: number) { this.f.put('pageFit', clamp(v, 50, 120)); }
  get zoom(): number { return clamp(this.f.num('zoom', 100), 30, 300); }
  set zoom(v: number) { this.f.put('zoom', clamp(v, 30, 300)); }
  get language(): string { return this.f.text('language', ''); }
  set language(v: string) { this.f.put('language', v); }
  get autoTranslate(): boolean { return this.f.flag('autoTranslate', true); }
  set autoTranslate(v: boolean) { this.f.put('autoTranslate', v); }
  /** Text goes to a translation service here (Android did it on the device), so nothing is sent before a clear yes. */
  get translateOk(): boolean { return this.f.flag('translateOk', false); }
  set translateOk(v: boolean) { this.f.put('translateOk', v); }
  get cookieMode(): number { return clamp(this.f.num('cookieMode', 1), 0, 3); }
  set cookieMode(v: number) { this.f.put('cookieMode', clamp(v, 0, 3)); }
  get clearOnExit(): boolean { return this.f.flag('clearOnExit', false); }
  set clearOnExit(v: boolean) { this.f.put('clearOnExit', v); }
  get httpsOnly(): boolean { return this.f.flag('httpsOnly', false); }
  set httpsOnly(v: boolean) { this.f.put('httpsOnly', v); }
  get safeBrowsing(): boolean { return this.f.flag('safeBrowsing', true); }
  set safeBrowsing(v: boolean) { this.f.put('safeBrowsing', v); }
  get fingerprint(): boolean { return this.f.flag('fingerprint', false); }
  set fingerprint(v: boolean) { this.f.put('fingerprint', v); }
  get gpc(): boolean { return this.f.flag('gpc', true); }
  set gpc(v: boolean) { this.f.put('gpc', v); }
  get stripTracking(): boolean { return this.f.flag('stripTracking', true); }
  set stripTracking(v: boolean) { this.f.put('stripTracking', v); }
  get blockPopups(): boolean { return this.f.flag('blockPopups', false); }
  set blockPopups(v: boolean) { this.f.put('blockPopups', v); }
  get blockExternal(): boolean { return this.f.flag('blockExternal', true); }
  set blockExternal(v: boolean) { this.f.put('blockExternal', v); }
  get warnDownloads(): boolean { return this.f.flag('warnDownloads', true); }
  set warnDownloads(v: boolean) { this.f.put('warnDownloads', v); }
  get siteNotifications(): boolean { return this.f.flag('siteNotifications', true); }
  set siteNotifications(v: boolean) { this.f.put('siteNotifications', v); }
  get askLocation(): boolean { return this.f.flag('askLocation', true); }
  set askLocation(v: boolean) { this.f.put('askLocation', v); }
  get askMedia(): boolean { return this.f.flag('askMedia', true); }
  set askMedia(v: boolean) { this.f.put('askMedia', v); }
  get savePasswords(): boolean { return this.f.flag('savePasswords', true); }
  set savePasswords(v: boolean) { this.f.put('savePasswords', v); }
  get neverSave(): string[] { return this.f.text('neverSave', '').split(' ').filter((s: string) => s.length > 0); }
  set neverSave(v: string[]) { this.f.put('neverSave', v.join(' ')); }
  get antivirusOwn(): boolean { return this.f.flag('antivirus', true); }
  get antivirus(): boolean { return this.antivirusOwn && this.extSentinel; }
  set antivirus(v: boolean) { this.f.put('antivirus', v); }
  get extSentinel(): boolean { return this.f.flag('extSentinel', true); }
  set extSentinel(v: boolean) { this.f.put('extSentinel', v); }
  // ---- the island. Off until it is asked for.
  get island(): boolean { return this.f.flag('island', false); }
  set island(v: boolean) { this.f.put('island', v); }
  /** The black pill stays when nothing is going on. */
  get islandAlways(): boolean { return this.f.flag('islandAlways', true); }
  set islandAlways(v: boolean) { this.f.put('islandAlways', v); }
  get islandSound(): boolean { return this.f.flag('islandSound', true); }
  set islandSound(v: boolean) { this.f.put('islandSound', v); }
  get islandDownloads(): boolean { return this.f.flag('islandDownloads', true); }
  set islandDownloads(v: boolean) { this.f.put('islandDownloads', v); }
  get islandAlerts(): boolean { return this.f.flag('islandAlerts', true); }
  set islandAlerts(v: boolean) { this.f.put('islandAlerts', v); }
  /** When the timer rings, in ms since 1970. 0: not running. */
  get timerEnd(): number { return this.f.num('timerEnd', 0); }
  set timerEnd(v: number) { this.f.put('timerEnd', v); }
  /** What is left of a paused one. */
  get timerLeft(): number { return this.f.num('timerLeft', 0); }
  set timerLeft(v: number) { this.f.put('timerLeft', v); }
  get timerTotal(): number { return this.f.num('timerTotal', 300000); }
  set timerTotal(v: number) { this.f.put('timerTotal', v); }
  get timerReminder(): number { return this.f.num('timerReminder', -1); }
  set timerReminder(v: number) { this.f.put('timerReminder', v); }
  /** H.264 video only. */
  get softVideo(): boolean { return this.f.flag('softVideo', false); }
  set softVideo(v: boolean) { this.f.put('softVideo', v); }
}

export enum Choice {
  ASK = 0,
  ALLOW = 1,
  BLOCK = 2
}

export class SiteKind {
  static readonly LOCATION = 'loc';
  static readonly CAMERA = 'cam';
  static readonly MIC = 'mic';
  static readonly AUTOPLAY = 'auto';
  static readonly DRM = 'drm';
  static readonly CROSS_SITE = 'xsite';
  static readonly NOTIFY = 'notif';
  static readonly POPUPS = 'pop';
}

const KINDS = ['ads', 'js', 'loc', 'cam', 'mic', 'media', 'auto', 'drm', 'xsite', 'pop', 'notif'];

/** What you chose for one site. */
export class Sites {
  private f: KeyFile = new KeyFile(`${Files.root}/data/sites.json`);

  private key(kind: string, host: string): string {
    return kind + ':' + (host.startsWith('www.') ? host.substring(4) : host);
  }

  private static standard(kind: string): number {
    return kind === SiteKind.AUTOPLAY || kind === SiteKind.CROSS_SITE ? Choice.ALLOW : Choice.ASK;
  }

  get(kind: string, host: string): number {
    if (!host) {
      return Sites.standard(kind);
    }
    let or = Sites.standard(kind);
    if (kind === SiteKind.CAMERA || kind === SiteKind.MIC) {
      or = this.f.num(this.key('media', host), or);
    }
    return this.f.num(this.key(kind, host), or);
  }

  set(kind: string, host: string, v: number): void {
    if (!host) {
      return;
    }
    if (v === Sites.standard(kind)) {
      this.f.drop(this.key(kind, host));
    } else {
      this.f.put(this.key(kind, host), v);
    }
  }

  ads(host: string): boolean { return !host || this.f.num(this.key('ads', host), 1) === 1; }
  setAds(host: string, on: boolean): void { this.onOff('ads', host, on); }
  js(host: string): boolean { return !host || this.f.num(this.key('js', host), 1) === 1; }
  setJs(host: string, on: boolean): void { this.onOff('js', host, on); }

  private onOff(kind: string, host: string, on: boolean): void {
    if (!host) {
      return;
    }
    if (on) {
      this.f.drop(this.key(kind, host));
    } else {
      this.f.put(this.key(kind, host), 0);
    }
  }

  customised(host: string): boolean {
    if (!this.ads(host) || !this.js(host)) {
      return true;
    }
    return [SiteKind.LOCATION, SiteKind.CAMERA, SiteKind.MIC, SiteKind.AUTOPLAY, SiteKind.DRM, SiteKind.CROSS_SITE, SiteKind.NOTIFY,
      SiteKind.POPUPS].some((k: string) => this.get(k, host) !== Sites.standard(k));
  }

  reset(host: string): void {
    if (host) {
      KINDS.forEach((k: string) => this.f.drop(this.key(k, host)));
    }
  }

  flush(): void {
    if (this.f.dirty) {
      this.f.flush();
    }
  }
}
