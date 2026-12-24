// What the island shows, and why. The views only draw it.
import commonEventManager from '@ohos.commonEventManager';
import batteryInfo from '@ohos.batteryInfo';
import audio from '@ohos.multimedia.audio';
import display from '@ohos.display';
import reminderAgentManager from '@ohos.reminderAgentManager';
import effectKit from '@ohos.effectKit';
import image from '@ohos.multimedia.image';
import vibrator from '@ohos.vibrator';
import { glow, Hole, place, readPlaying, Spot } from '../core/Island';
import { trimWww } from '../core/Urls';
import { Net } from '../native/Net';
import { Sys } from '../native/Sys';
import { Air } from './Air';
import { DlRecord, DlState } from './Downloads';
import { Tab } from './Tab';
import { Ui } from './Ui';

export class LiveItem {
  /** 'sound', 'download', 'timer' or 'quick'. */
  readonly kind: string;
  readonly id: string;
  /** The tab's or the download's number. */
  readonly n: number;

  constructor(kind: string, n: number = 0) {
    this.kind = kind;
    this.id = kind + n;
    this.n = n;
  }
}

export class Flash {
  readonly left: string;
  readonly right: string;
  readonly tint: string;
  readonly icon: Resource;

  constructor(icon: Resource, left: string, right: string, tint: string) {
    this.icon = icon;
    this.left = left;
    this.right = right;
    this.tint = tint;
  }
}

export class Island {
  static flash: Flash | null = null;
  static big: boolean = false;
  /** Swiped away, until something new starts. */
  static hidden: string = '';
  /** Where the page's sound is, in seconds. */
  static at: number = 0;
  static total: number = 0;
  /** From the page itself, when it says: the song, who sings it, and its cover. */
  static title: string = '';
  static artist: string = '';
  static cover: image.PixelMap | null = null;
  static tint: string = '#D9C2CF';
  private static coverFrom: string = '';
  private static tabId: number = -1;
  static spot: Spot = { x: 180, y: 11, k: 1 };
  /** The timer rang and nobody has pressed Stop yet. */
  static rang: boolean = false;
  private static subscriber: commonEventManager.CommonEventSubscriber | null = null;
  private static flashTimer: number = -1;
  private static bigTimer: number = -1;
  private static ticker: number = -1;
  private static ticks: number = 0;
  private static listening: boolean = false;

  static start(): void {
    if (Air.prefs.island) {
      Island.listen();
      Air.browser.heard = () => Island.tick();
      Air.downloads.finished = (d: DlRecord) => Island.finished(d);
      // A timer that ran out while Air was closed: the system has rung already.
      if (Air.prefs.timerEnd > 0 && Air.prefs.timerEnd < Date.now()) {
        Island.stopTimer();
      }
      Island.tick();
    }
  }

  static async setOn(on: boolean): Promise<void> {
    Air.prefs.island = on;
    Ui.bump();
    if (on) {
      Island.measure();
      Island.start();
      await Sys.mayNotify();
    } else {
      Island.stopTimer();
      Island.flash = null;
      Island.big = false;
      if (Island.subscriber) {
        commonEventManager.unsubscribe(Island.subscriber, () => {});
        Island.subscriber = null;
      }
    }
    Ui.bump();
  }

  /** Around the camera, wherever this device has it. */
  static measure(): void {
    let hole: Hole | null = null;
    try {
      const d = display.getDefaultDisplaySync();
      const wide = px2vp(d.width);
      const bar = AppStorage.get<number>('top') ?? 0;
      const done = (h: Hole | null): void => {
        Island.spot = place(wide, bar, h);
        Ui.bump();
      };
      done(null);
      d.getCutoutInfo().then((c: display.CutoutInfo) => {
        if (c.boundingRects.length > 0) {
          const r = c.boundingRects[0];
          hole = { left: px2vp(r.left), top: px2vp(r.top), width: px2vp(r.width), height: px2vp(r.height) };
          done(hole);
        }
      }).catch(() => {});
    } catch (e) {
      // Stays where it was.
    }
  }

  // ---- what is going on

  /** For the small island: the first of each kind, then the other tabs that play. */
  static items(): LiveItem[] {
    const l = Island.all();
    const first = l.filter((i: LiveItem, n: number) => l.findIndex((x: LiveItem) => x.kind === i.kind) === n);
    return first.concat(l.filter((i: LiveItem) => i.kind === 'sound' && !first.includes(i))).filter((i: LiveItem) => i.id !== Island.hidden);
  }

  /** Everything that is going on: the timer, every tab that plays, every download. */
  static all(): LiveItem[] {
    const l: LiveItem[] = [];
    const p = Air.prefs;
    if (p.timerEnd > 0 || p.timerLeft > 0 || Island.rang) {
      l.push(new LiveItem('timer'));
    }
    if (p.islandSound) {
      Island.playing().forEach((t: Tab) => l.push(new LiveItem('sound', t.id)));
    }
    if (p.islandDownloads) {
      Island.loads().forEach((d: DlRecord) => l.push(new LiveItem('download', d.id)));
    }
    return l;
  }

  /** What is heard first, then what was paused from here. */
  static playing(): Tab[] {
    const l = Air.browser.tabs;
    const loud = l.filter((t: Tab) => t.audible && !t.muted);
    const list = loud.concat(l.filter((t: Tab) => t.held && !loud.includes(t)));
    // While it is open, pausing the first one doesn't make it trade places with another.
    const now = Island.big ? list.find((t: Tab) => t.id === Island.tabId) : undefined;
    return now ? [now].concat(list.filter((t: Tab) => t !== now)) : list;
  }

  /** The one the big island has the buttons of. */
  static sounding(): Tab | undefined {
    return Island.playing()[0];
  }

  static loads(): DlRecord[] {
    return Air.downloads.list.filter((d: DlRecord) => d.state === DlState.RUNNING);
  }

  /** How far they are together, 0 to 100. Those that don't say how long they are don't count. */
  static part(): number {
    let got = 0;
    let total = 0;
    Island.loads().forEach((d: DlRecord) => {
      if (d.total > 0) {
        got += d.received;
        total += d.total;
      }
    });
    return total > 0 ? Math.min(100, got * 100 / total) : 0;
  }

  static tab(i: LiveItem): Tab | undefined {
    return Air.browser.tabs.find((t: Tab) => t.id === i.n);
  }

  static load(i: LiveItem): DlRecord | undefined {
    return Air.downloads.list.find((d: DlRecord) => d.id === i.n);
  }

  // ---- hands

  static open(on: boolean): void {
    clearTimeout(Island.bigTimer);
    Island.big = on;
    if (on) {
      Island.knock();
      Island.look();
      Island.tick();
      Island.stay();
    }
    Ui.bump();
  }

  /** The small knock under the finger when it opens. */
  private static knock(): void {
    try {
      vibrator.startVibration({ type: 'time', duration: 12 }, { usage: 'touch' }).catch(() => {});
    } catch (e) {
      // No motor, as in most tablets.
    }
  }

  /** Closes by itself when it is left alone. */
  static stay(): void {
    clearTimeout(Island.bigTimer);
    if (!Island.rang) {
      Island.bigTimer = setTimeout(() => Island.open(false), 7000);
    }
  }

  /** A swipe: smaller first, then out of the way. */
  static swipe(): void {
    if (Island.big) {
      Island.open(false);
      return;
    }
    const l = Island.items();
    if (l.length > 0) {
      Island.hidden = l[0].id;
    } else {
      Island.hidden = '';
    }
    Ui.bump();
  }

  /** A tap goes to where it comes from, as on the iPhone. */
  static tap(i: LiveItem): void {
    if (i.kind === 'timer') {
      Island.open(true);
    } else {
      Island.open(false);
      if (i.kind === 'sound') {
        const t = Island.tab(i);
        if (t) {
          Ui.page = '';
          Ui.overview = false;
          Air.browser.select(t);
        }
      } else {
        Ui.open('downloads');
      }
    }
  }

  // ---- short news

  static say(f: Flash): void {
    if (Air.prefs.island && Air.prefs.islandAlerts) {
      Island.show(f);
    }
  }

  private static finished(d: DlRecord): void {
    if (Air.prefs.island && Air.prefs.islandDownloads) {
      Island.show(new Flash($r('app.media.ic_download'), d.isPrivate ? 'Private download' : d.name, 'Done', '#30D158'));
    }
  }

  private static show(f: Flash): void {
    clearTimeout(Island.flashTimer);
    Island.flash = f;
    Island.flashTimer = setTimeout(() => {
      Island.flash = null;
      Ui.bump();
    }, 2800);
    Ui.bump();
  }

  static unlocked(): void {
    Island.say(new Flash($r('app.media.ic_lock'), 'Unlocked', '✓', '#30D158'));
  }

  private static listen(): void {
    if (!Island.subscriber) {
      commonEventManager.createSubscriber({
        events: [commonEventManager.Support.COMMON_EVENT_POWER_CONNECTED, commonEventManager.Support.COMMON_EVENT_BATTERY_LOW,
          commonEventManager.Support.COMMON_EVENT_SCREEN_UNLOCKED]
      }).then((s: commonEventManager.CommonEventSubscriber) => {
        Island.subscriber = s;
        commonEventManager.subscribe(s, (e, d: commonEventManager.CommonEventData) => {
          if (!e) {
            Island.heard(d);
          }
        });
      }).catch(() => {});
    }
    if (Island.listening) {
      return;
    }
    Island.listening = true;
    try {
      const m = audio.getAudioManager();
      m.getVolumeManager().getVolumeGroupManagerSync(audio.DEFAULT_VOLUME_GROUP_ID).on('ringerModeChange', (v: audio.AudioRingMode) => {
        if (v === audio.AudioRingMode.RINGER_MODE_NORMAL) {
          Island.say(new Flash($r('app.media.ic_bell'), 'Ring', '', '#FFFFFF'));
        } else {
          Island.say(new Flash($r('app.media.ic_volume_off'), v === audio.AudioRingMode.RINGER_MODE_SILENT ? 'Silent' : 'Vibrate', '', '#FF453A'));
        }
      });
      m.getRoutingManager().on('deviceChange', audio.DeviceFlag.OUTPUT_DEVICES_FLAG, (c: audio.DeviceChangeAction) => {
        const d = c.deviceDescriptors.length > 0 ? c.deviceDescriptors[0].deviceType : audio.DeviceType.SPEAKER;
        const phones = [audio.DeviceType.BLUETOOTH_A2DP, audio.DeviceType.WIRED_HEADSET, audio.DeviceType.WIRED_HEADPHONES,
          audio.DeviceType.USB_HEADSET].includes(d);
        if (phones && c.type === audio.DeviceChangeType.CONNECT) {
          Island.say(new Flash($r('app.media.ic_volume'), 'Headphones', 'Connected', '#30D158'));
        }
      });
    } catch (e) {
      // This device doesn't tell. The rest works without it.
    }
  }

  private static heard(d: commonEventManager.CommonEventData): void {
    if (d.event === commonEventManager.Support.COMMON_EVENT_POWER_CONNECTED) {
      Island.say(new Flash($r('app.media.ic_battery'), 'Charging', batteryInfo.batterySOC + '%', '#30D158'));
    } else if (d.event === commonEventManager.Support.COMMON_EVENT_BATTERY_LOW) {
      Island.say(new Flash($r('app.media.ic_battery'), 'Low battery', batteryInfo.batterySOC + '%', '#FF453A'));
    } else {
      Island.unlocked();
    }
  }

  // ---- the timer

  static left(): number {
    const p = Air.prefs;
    return p.timerEnd > 0 ? Math.max(0, p.timerEnd - Date.now()) : p.timerLeft;
  }

  static startTimer(ms: number): void {
    const p = Air.prefs;
    Island.dropReminder();
    Island.rang = false;
    Island.hidden = '';
    p.timerTotal = ms;
    p.timerLeft = 0;
    p.timerEnd = Date.now() + ms;
    Island.remind(ms);
    Island.open(false);
    Island.tick();
  }

  static pauseTimer(): void {
    const p = Air.prefs;
    if (p.timerEnd > 0) {
      p.timerLeft = Math.max(1000, p.timerEnd - Date.now());
      p.timerEnd = 0;
      Island.dropReminder();
    } else if (p.timerLeft > 0) {
      p.timerEnd = Date.now() + p.timerLeft;
      Island.remind(p.timerLeft);
      p.timerLeft = 0;
      Island.tick();
    }
    Island.stay();
    Ui.bump();
  }

  static stopTimer(): void {
    Island.dropReminder();
    Island.rang = false;
    Air.prefs.timerEnd = 0;
    Air.prefs.timerLeft = 0;
    Island.open(false);
  }

  /** The system rings, even if Air is closed by then. */
  private static async remind(ms: number): Promise<void> {
    const end = Air.prefs.timerEnd;
    try {
      const me = Sys.context.abilityInfo;
      const r: reminderAgentManager.ReminderRequestTimer = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
        triggerTimeInSeconds: Math.max(1, Math.round(ms / 1000)),
        title: 'Timer', content: 'Time is up', ringDuration: 20,
        actionButton: [{ title: 'Stop', type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE }],
        wantAgent: { pkgName: me.bundleName, abilityName: me.name }
      };
      const id = await reminderAgentManager.publishReminder(r);
      if (Air.prefs.timerEnd === end) {
        Air.prefs.timerReminder = id;
      } else {
        reminderAgentManager.cancelReminder(id).catch(() => {});
      }
    } catch (e) {
      // Not allowed here: then Air has to be running to tell.
      Air.prefs.timerReminder = -1;
    }
  }

  private static dropReminder(): void {
    if (Air.prefs.timerReminder >= 0) {
      reminderAgentManager.cancelReminder(Air.prefs.timerReminder).catch(() => {});
      Air.prefs.timerReminder = -1;
    }
  }

  // ---- once a second, and only while something moves

  private static tick(): void {
    if (Island.ticker !== -1 || !Air.prefs.island) {
      return;
    }
    Island.look();
    Island.ticker = setInterval(() => {
      const p = Air.prefs;
      if (p.timerEnd > 0 && Date.now() >= p.timerEnd) {
        const rung = p.timerReminder >= 0;
        p.timerEnd = 0;
        p.timerReminder = -1;
        Island.rang = true;
        Island.open(true);
        if (!rung) {
          Sys.notify(1900, 'Timer', 'Time is up', '');
        }
      }
      const plays = p.islandSound && Island.sounding()?.audible === true;
      if (Island.big || (plays && Island.ticks % 8 === 0)) {
        Island.look();
      }
      if (p.timerEnd === 0 && !Island.big && !plays) {
        clearInterval(Island.ticker);
        Island.ticker = -1;
      }
      AppStorage.setOrCreate<number>('islandTick', ++Island.ticks);
    }, 500);
  }

  // ---- the page's sound

  private static readonly FIND: string = 'var l=Array.prototype.slice.call(document.querySelectorAll("video,audio"));' +
    'var m=l.filter(function(e){return !e.paused})[0]||l.filter(function(e){return e.__airHeld})[0]||l[0];';

  private static readonly ASK: string = `(function(){${Island.FIND}if(!m)return "{}";var d=(navigator.mediaSession||{}).metadata||{},a=d.artwork||[],` +
    'g=document.querySelector(\'meta[property="og:image"]\'),u=a.length?a[a.length-1].src:(m.poster||(g?g.content:""));try{u=u?new URL(u,location.href).href:""}catch(e){u=""}' +
    'return JSON.stringify({at:m.currentTime,total:isFinite(m.duration)?m.duration:0,title:d.title||"",artist:d.artist||"",art:u})})()';

  private static look(): void {
    const t = Air.prefs.islandSound ? Island.sounding() : undefined;
    if (!t || !t.attached) {
      return;
    }
    if (t.id !== Island.tabId) {
      Island.tabId = t.id;
      Island.bare();
    }
    t.controller.runJavaScript(Island.ASK).then((v: string) => {
      const p = readPlaying(v ? v : '');
      if (!p || t.id !== Island.tabId) {
        return;
      }
      if (Date.now() > Island.settle) {
        Island.at = p.at;
      }
      Island.total = p.total;
      if (!t.isPrivate) {
        Island.title = p.title;
        Island.artist = p.artist;
        if (p.art !== Island.coverFrom) {
          Island.coverFrom = p.art;
          Island.fetchCover(p.art);
        }
      }
    }).catch(() => {});
  }

  /** After a jump the page needs a moment. Until then its old answer would pull the bar back. */
  private static settle: number = 0;

  private static bare(): void {
    Island.at = 0;
    Island.total = 0;
    Island.title = '';
    Island.artist = '';
    Island.cover = null;
    Island.coverFrom = '';
    Island.tint = '#D9C2CF';
  }

  private static async fetchCover(url: string): Promise<void> {
    let map: image.PixelMap | null = null;
    let tint = '#D9C2CF';
    if (url) {
      try {
        const r = await Net.send(url, 'GET', {}, null, 8000);
        if (r.status === 200 && r.body.length > 60) {
          const source = image.createImageSource(r.body.slice().buffer as ArrayBuffer);
          const size = (await source.getImageInfo()).size;
          const k = Math.min(1, 240 / Math.max(1, Math.min(size.width, size.height)));
          map = await source.createPixelMap({ desiredSize: { width: Math.round(size.width * k), height: Math.round(size.height * k) } });
          source.release();
          const c = await (await effectKit.createColorPicker(map)).getMainColor();
          tint = glow(c.red, c.green, c.blue);
        }
      } catch (e) {
        // Then the site's icon stands in for it.
      }
    }
    if (url === Island.coverFrom) {
      Island.cover = map;
      Island.tint = tint;
      Ui.bump();
    }
  }

  /** To a part of the whole, 0 to 1. */
  static seek(part: number): void {
    if (Island.total > 0) {
      Island.jump(`${Math.floor(part * Island.total)}`);
      Island.at = part * Island.total;
    }
  }

  private static jump(to: string): void {
    const t = Island.sounding();
    Island.settle = Date.now() + 900;
    if (t && t.attached) {
      t.controller.runJavaScript(`(function(){${Island.FIND}if(m)m.currentTime=${to}})()`).catch(() => {});
    }
    Island.stay();
    Ui.bump();
  }

  static skip(seconds: number): void {
    Island.at = Math.max(0, Island.total > 0 ? Math.min(Island.total, Island.at + seconds) : Island.at + seconds);
    Island.jump(`Math.max(0,m.currentTime+(${seconds}))`);
  }

  static play(t: Tab, on: boolean): void {
    Air.browser.playTab(t, on);
    Island.stay();
    Ui.bump();
  }

  static cancel(d: DlRecord): void {
    Air.downloads.cancel(d);
    if (Island.items().length === 0) {
      Island.open(false);
    } else {
      Island.stay();
    }
  }

  static soundName(t: Tab): string {
    return t.isPrivate ? 'Private tab' : t.id === Island.tabId && Island.title ? Island.title : t.label();
  }

  /** Who sings it, when the page says. */
  static soundArtist(t: Tab): string {
    return !t.isPrivate && t.id === Island.tabId ? Island.artist : '';
  }

  /** The website it comes from. */
  static soundSite(t: Tab): string {
    return t.isPrivate ? '' : trimWww(t.host);
  }
}
