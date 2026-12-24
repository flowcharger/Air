// Settings (SettingsPage.kt): the same sections and wording, with what is different on HarmonyOS said where it matters.
import { CUSTOM_ENGINE, Engine, engineName, ENGINES, findLang } from '../core/Engines';
import { NEWS_SOURCES, NewsSource } from '../core/Feed';
import { bookmarksToHtml, Imported, sortImport } from '../core/Library';
import { Login } from '../core/Logins';
import { DlRecord, DlState } from '../model/Downloads';
import { hostOf, isWeb, originOf, trimWww } from '../core/Urls';
import { Air } from '../model/Air';
import { MEMORY_MIN, MEMORY_STEP } from '../model/Browser';
import { Sponsors } from '../model/Feeds';
import { Island } from '../model/Island';
import { Tab } from '../model/Tab';
import { Ask, Field, MenuEntry, Pal, Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Sys } from '../native/Sys';
import { Act } from './Actions';
import { picturePath } from './Home';
import { Choose, Flip, Goto, Head, Ic, IcBtn, Note, Radio1 } from './Kit';
import { askLanguage } from './Layers';
import { SearchBox } from './Library';

class Section {
  readonly key: string;
  readonly label: string;
  readonly icon: Resource;
  readonly group: string;

  constructor(key: string, label: string, icon: Resource, group: string) {
    this.key = key;
    this.label = label;
    this.icon = icon;
    this.group = group;
  }
}

function sections(): Section[] {
  return [
    new Section('privacy', 'Privacy and security', $r('app.media.ic_shield'), 'Features'),
    new Section('news', 'News', $r('app.media.ic_newtab'), 'Features'),
    new Section('passwords', 'Passwords', $r('app.media.ic_key'), 'Features'),
    new Section('memory', 'Memory', $r('app.media.ic_memory'), 'Features'),
    new Section('general', 'General', $r('app.media.ic_tune'), 'General'),
    new Section('themes', 'Themes', $r('app.media.ic_palette'), 'General'),
    new Section('downloads', 'Downloads', $r('app.media.ic_download'), 'General'),
    new Section('data', 'Import and export', $r('app.media.ic_swap'), 'General'),
    new Section('about', 'About', $r('app.media.ic_info'), 'General'),
    new Section('help', 'Help', $r('app.media.ic_star'), 'General')
  ];
}

export function sectionName(key: string): string {
  return sections().find((s: Section) => s.key === key)?.label ?? 'General';
}

/** What the search box looks through: name, other words for it, section. */
const INDEX: string[][] = [
  ['Search engine', 'google brave duckduckgo bing custom', 'general'], ['Search suggestions', 'autocomplete typing', 'general'],
  ['Open sites directly', 'lucky name', 'general'], ['SafeSearch', 'adult filter google', 'general'],
  ['Start page overview', 'wikipedia perplexity ai', 'general'], ['Restore tabs', 'session startup', 'general'],
  ['Request desktop site', 'computer mode', 'general'], ['Background play', 'music sound screen off', 'general'],
  ['Battery settings', 'battery optimisation keep running', 'general'],
  ['Language', 'websites language', 'themes'], ['Translate pages', 'translation google', 'themes'],
  ['Air Island', 'dynamic island pill timer charging music downloads', 'themes'], ['Help with the island', 'guide how dynamic island', 'help'],
  ['Theme', 'dark light night', 'themes'], ['Bookmarks bar', 'toolbar', 'themes'], ['Start page background', 'wallpaper picture colour', 'themes'],
  ['Sponsored wallpapers', 'ads sponsor', 'themes'], ['Page zoom', 'text size bigger', 'themes'], ['Fit more on screen', 'cut off bottom youtube shorts layout smaller scale', 'themes'],
  ['Picture fit', 'background upload cropped cut off fit fill stretch center', 'themes'],
  ['News on the start page', 'headlines channels feed', 'news'], ['Cookies and site data', 'tracking third-party', 'privacy'],
  ['Clear cookies and site data on exit', 'forget', 'privacy'], ['Clear browsing data', 'delete history cache cookies', 'privacy'],
  ['Air Block', 'ads trackers blocker', 'privacy'], ['Blocking strength', 'light standard strong aggressive', 'privacy'],
  ['Air Sentinel', 'antivirus scan', 'privacy'], ['Warn about dangerous sites', 'phishing malware safe browsing', 'privacy'],
  ['HTTPS-only mode', 'secure connection', 'privacy'], ['Block pop-ups and sneaky redirects', 'windows', 'privacy'],
  ['Website notifications', 'alerts', 'privacy'], ['Stop pages opening other apps', 'external links', 'privacy'],
  ['Remove tracking from links', 'utm fbclid gclid', 'privacy'], ['Fingerprinting protection', 'canvas identify', 'privacy'],
  ['Warn before risky downloads', 'apk programs', 'privacy'], ['Send Global Privacy Control', 'gpc sell share', 'privacy'],
  ['Site permissions', 'location camera microphone ask', 'privacy'], ['Hide private tabs', 'screenshot recents incognito', 'privacy'],
  ['Limit memory use', 'ram memory limit sleep tabs', 'memory'], ['Free memory now', 'ram clear caches background tabs', 'memory'],
  ['Saved passwords', 'logins vault password manager', 'passwords'], ['Offer to save passwords', 'autofill login', 'passwords'],
  ['Downloads', 'files download list storage', 'downloads'], ['Import bookmarks', 'chrome brave firefox html', 'data'],
  ['Export bookmarks', 'backup html', 'data'], ['Import and export passwords', 'csv chrome brave migrate', 'data'],
  ['Import history', 'browser data transfer', 'data'], ['About Air', 'version licence open source', 'about']
];

const COOKIES: string[][] = [
  ['Allow all cookies', 'Sites can remember you everywhere. Least private.'],
  ['Block cross-site tracking cookies (recommended)', 'Stops cookies that follow you from site to site.'],
  ['Block all third-party cookies', 'Cookies only work on the site you are on. Some sign-in buttons may stop working.'],
  ['Block all cookies', 'Sites can\'t remember you at all. Most sites will not let you sign in.']
];
const LEVELS: string[][] = [
  ['Light', 'Only servers that exist just to show ads. The safest choice for fussy sites.'],
  ['Standard', 'Also trackers loaded by other sites, and hides empty ad boxes. Recommended.'],
  ['Strong', 'Also blocks requests that look like ads and hides common ad boxes.'],
  ['Aggressive', 'The strictest: wide matching, removes "turn off your ad blocker" walls and blocks fingerprinting. A few sites may not like it.']
];
const FITS: string[] = ['Fit (show the whole picture)', 'Fill (cover, may crop)', 'Stretch', 'Center (original size)'];
const DIMS: string[] = ['No dimming', 'Slightly darker', 'Darker', 'Much darker'];
const DIM_VALUES: number[] = [0, 15, 30, 50];

function dimStep(): number {
  return Math.max(0, DIM_VALUES.filter((v: number) => Air.prefs.bgDim >= v).length - 1);
}
const PRESETS: string[] = ['Plain', 'Gold', 'Blush', 'Sage', 'Sky'];

/** The island's guide: a heading, then "what|how". */
const GUIDE: string[][] = [
  ['Using the island', 'Turn it on|Settings, Themes, Air Island. Air asks for notifications, so a timer can ring.',
    'Tap|Opens what it is about: the tab that plays, or your downloads. A timer opens in the island itself.',
    'Hold|Makes it big, with its buttons. It closes by itself after a few seconds.',
    'Swipe|Closes the big island. Swipe again to put the small one away until something new starts.',
    'Several things at once|The small island shows one, with a second in the bubble next to it. Hold it and they are all there, one below the other. Tap one to go to it.'],
  ['What it shows', 'Music and video|Every tab that plays, also in the background: the song, its cover, and the website it comes from. Pause any of them from here. ' +
    'Drag the bar to move in the first one, or jump 10 seconds. Private tabs show no names or covers.',
    'Downloads|All of them. The ring shows how far they are together. Hold for each file\'s name and size, or to cancel one. It says so when a file is done.',
    'Timer|Hold the empty island and pick the minutes. Pause, cancel, or repeat it when it rings.',
    'Short news|Charging and low battery, silent mode, headphones and unlocking.'],
  ['Good to know', 'Only in Air|The island is part of Air and shows what Air does. It isn\'t there in other apps or on the home screen.',
    'When you leave Air|With Background play on, sound goes on, and you control it from the system\'s own media controls.',
    'Muted tabs|A tab you muted isn\'t shown.']
];

function mb(n: number): string {
  return n >= 1024 ? `${(n / 1024).toFixed(1)} GB` : `${n} MB`;
}

/** Changes that also change what pages get. */
function applied(run: () => void, said: string = ''): void {
  run();
  Air.browser.applySettings();
  if (said) {
    Sys.toast(said);
  }
  Ui.bump();
}

/** Says what it needs before the system asks. */
async function islandOn(): Promise<void> {
  if (!await Ui.confirm('Turn on Air Island?', 'Air will ask to send notifications, so a timer can ring when Air is closed. It also listens for charging, silent mode, ' +
    'headphones and unlocking, to show them. None of this leaves your device.', 'Turn on')) {
    Ui.bump();
    return;
  }
  await Island.setOn(true);
}

function customEngine(): void {
  const a = new Ask('Custom search engine');
  a.message = 'Paste the address of a search results page and put %s where the search words go.';
  a.fields = [new Field('https://example.com/search?q=%s', Air.prefs.customEngine)];
  a.ok = 'Save';
  a.done = (v: number) => {
    const u = a.fields[0].value.trim();
    if (v !== 1) {
      return;
    }
    if (/^https:\/\//i.test(u) && u.includes('%s')) {
      Air.prefs.customEngine = u;
      Air.prefs.searchEngine = CUSTOM_ENGINE;
      Sys.toast('Search engine saved');
    } else {
      Sys.toast('The address must start with https and contain %s');
    }
    Ui.bump();
  };
  Ui.ask(a);
}

// ---- passwords

async function saved(ok: boolean, text: string): Promise<void> {
  if (ok) {
    await Air.vault.save();
  }
  Sys.toast(ok ? text : 'Enter a website and a password.');
  Ui.bump();
}

function addPassword(): void {
  const a = new Ask('Add password');
  a.fields = [new Field('Website, like example.com'), new Field('Username or email'), new Field('Password', '', true)];
  a.ok = 'Save';
  a.done = (v: number) => {
    if (v === 1) {
      const raw = a.fields[0].value.trim();
      const url = raw.includes('://') ? raw : 'https://' + raw;
      saved(isWeb(url) && hostOf(url).includes('.') && a.fields[2].value !== '' &&
        Air.vault.logins.save(originOf(url), a.fields[1].value.trim(), a.fields[2].value), 'Password saved');
    }
  };
  Ui.ask(a);
}

function showLogin(l: Login): void {
  const a = new Ask(trimWww(hostOf(l.origin)));
  a.kind = 'login';
  a.about = l;
  a.done = (v: number) => {
    if (v === 2) {
      Air.vault.logins.remove(l.id);
      Air.vault.save();
      Sys.toast('Password deleted');
      Ui.bump();
    }
  };
  Ui.ask(a);
}

async function deletePasswords(): Promise<void> {
  if (await Ui.confirm('Delete all passwords?', 'This can\'t be undone. Export them first if you want a copy.', 'Delete', 'Cancel', true) &&
    await Sys.unlock('Delete all saved passwords')) {
    Air.vault.logins.list.slice().forEach((l: Login) => Air.vault.logins.remove(l.id));
    await Air.vault.save();
    Sys.toast('Passwords deleted');
    Ui.bump();
  }
}

// ---- import and export

async function importFiles(only: string): Promise<void> {
  const picked = await Sys.pickFiles(10);
  if (picked.length === 0) {
    return;
  }
  const out = new Imported();
  let unread = 0;
  picked.forEach((uri: string) => {
    const raw = Sys.readPicked(uri);
    if (raw === null) {
      unread++;
    } else {
      sortImport(raw, out, Date.now());
    }
  });
  const said: string[] = [];
  if (only !== 'passwords' && out.bookmarks.length > 0) {
    said.push(`${Air.browser.addBookmarks(out.bookmarks)} bookmarks`);
  }
  if (!only && out.history.length > 0) {
    said.push(`${Air.browser.addHistory(out.history)} history entries`);
  }
  if (only !== 'bookmarks' && out.passwordFiles.length > 0) {
    if (Air.vault.ready) {
      const n = out.passwordFiles.reduce((s: number, x: string): number => s + Air.vault.logins.importCsv(x), 0);
      await Air.vault.save();
      said.push(`${n} passwords`);
    } else {
      Sys.toast('The password store isn\'t available on this device.');
    }
  }
  Sys.toast(said.length > 0 ? 'Imported ' + said.join(', ') : unread > 0 ? 'Couldn\'t read that file.' : 'Nothing new found in there.');
  Ui.bump();
}

async function exportBookmarks(): Promise<void> {
  const ok = await Sys.saveText(bookmarksToHtml(Air.browser.bookmarks, Date.now()), 'air-bookmarks.html');
  if (ok !== undefined) {
    Sys.toast(ok ? 'Bookmarks exported' : 'Couldn\'t save the file.');
  }
}

async function exportPasswords(): Promise<void> {
  if (Air.vault.logins.list.length === 0) {
    Sys.toast('There are no saved passwords to export.');
    return;
  }
  if (await Ui.confirm('Export passwords?', 'The file will hold your passwords as plain text. Anyone who can open it can read them. ' +
    'Keep it somewhere safe and delete it when you are done.', 'Continue') && await Sys.unlock('Export your saved passwords')) {
    const ok = await Sys.saveText(Air.vault.logins.toCsv(), 'air-passwords.csv');
    if (ok !== undefined) {
      Sys.toast(ok ? 'Passwords exported' : 'Couldn\'t save the file.');
    }
  }
}

function howTo(): void {
  Ui.tell('Exporting from your old browser', 'Chrome, Brave and Edge (on a computer):\n- Bookmarks: open the bookmark manager, menu, Export bookmarks.\n' +
    '- Passwords: Settings, Passwords, Export passwords.\n- History: Google Takeout, choose Chrome, then pick the History.json file.\n\nFirefox:\n' +
    '- Bookmarks: Library, Import and Backup, Export Bookmarks to HTML.\n- Passwords: about:logins, menu, Export Logins.\n\n' +
    'Send the files to this phone, tap Import, and choose them all at once.\n\nCookies, open tabs and saved cards can\'t be moved: browsers lock them to ' +
    'the device they were made on.');
}

async function pickPicture(): Promise<void> {
  const l = await Sys.pickPhotos(1);
  if (l.length === 0) {
    return;
  }
  if (Sys.bring(l[0], picturePath())) {
    Air.prefs.bgPicture = true;
    Ui.picture++;
    Ui.bump();
  } else {
    Sys.toast('Couldn\'t use that picture.');
  }
}

/** Air keeps downloads in its own folder, so without the list there would be no way left to reach the files. */
export async function clearDownloads(): Promise<void> {
  if (await Ui.confirm('Clear download list?', 'HarmonyOS keeps Air\'s downloads inside Air, so the files are deleted too. Copies you saved to Files stay.', 'Clear')) {
    Air.downloads.list.filter((d: DlRecord) => d.state !== DlState.RUNNING).forEach((d: DlRecord) => Air.downloads.remove(d, true));
    Sys.toast('Download list cleared');
    Ui.bump();
  }
}

@Component
export struct SettingsPage {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @State query: string = '';
  @State logins: string = '';
  /** Where the row is that was pressed last. */
  private spot: Area | null = null;
  private strip: Scroller = new Scroller();
  private body: Scroller = new Scroller();
  /** Goes up to empty the search box. */
  @State turn: number = 0;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private hits(): string[][] {
    const w = this.query.toLowerCase().split(' ').filter((x: string) => x.length > 0);
    const hits = INDEX.filter((e: string[]) => w.every((x: string) => (e[0] + ' ' + e[1]).toLowerCase().includes(x)));
    const first = (e: string[]): boolean => e[0].toLowerCase().includes(w[0] ?? '');
    return hits.filter((e: string[]) => first(e)).concat(hits.filter((e: string[]) => !first(e)));
  }

  private at(key: string): boolean {
    return this.r(Ui.section) === key;
  }

  private choose(options: string[], now: number, done: (i: number) => void): void {
    if (this.spot) {
      Ui.hang(this.spot, options.map((o: string, i: number) => new MenuEntry(o, () => {
        done(i);
        Ui.bump();
      }, '', '', i === now)), 16, 16);
    }
  }

  @Builder
  nav() {
    ForEach(sections(), (s: Section, i: number) => {
      if (i === 0 || i === 4) {
        Text(s.group).fontSize(13.5).fontColor(this.pal.link).width('100%').padding({ left: 16, right: 8, top: i === 0 ? 12 : 22, bottom: 8 })
      }
      Row({ space: 18 }) {
        Ic({ src: s.icon, sz: 22, tint: this.at(s.key) ? this.pal.link : this.pal.ink })
        Text(s.label).fontSize(16).fontColor(this.at(s.key) ? this.pal.link : this.pal.ink)
      }.width('100%').height(52).padding({ left: 16, right: 16 }).margin({ bottom: 4 }).borderRadius(18)
      .backgroundColor(this.at(s.key) ? '#38' + this.pal.link.substring(1) : '#00000000').onClick(() => this.show(s.key))
    }, (s: Section) => s.key)
  }

  /** On a phone the sections are a row of chips. */
  @Builder
  chips() {
    Scroll(this.strip) {
      Row({ space: 8 }) {
        ForEach(sections(), (s: Section) => {
          Row({ space: 8 }) {
            Ic({ src: s.icon, sz: 18 })
            Text(s.label).fontSize(14).fontColor(this.pal.ink).fontWeight(this.at(s.key) ? FontWeight.Bold : FontWeight.Normal)
          }.height(40).padding({ left: 14, right: 16 }).borderRadius(20).backgroundColor(this.at(s.key) ? this.pal.mint : this.pal.soft)
          .onClick(() => this.show(s.key))
        }, (s: Section) => s.key)
      }.padding({ left: 12, right: 12, top: 4, bottom: 8 })
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
  }

  private show(key: string): void {
    this.query = '';
    this.turn++;
    if (Ui.section !== key) {
      Ui.section = key;
      this.body.scrollEdge(Edge.Top);
      Ui.bump();
    }
  }

  @Builder
  news() {
    Head({ text: 'Start page' })
    Flip({
      title: 'News on the start page', on: this.r(Air.prefs.newsOn),
      sub: 'Headlines under the search bar, loaded straight from each channel\'s own feed. Off in private tabs.', change: (on: boolean) => {
        Air.prefs.newsOn = on;
        Ui.bump();
      }
    })
    if (this.r(Air.prefs.newsOn)) {
      ForEach(NEWS_SOURCES, (s: NewsSource) => {
        Flip({ title: s.name, on: this.r(Air.prefs.newsSources.includes(s.id)), change: (on: boolean) => {
          const l = Air.prefs.newsSources.filter((x: string) => x !== s.id);
          Air.prefs.newsSources = on ? l.concat([s.id]) : l;
          Ui.bump();
        } })
      }, (s: NewsSource) => s.id)
    }
    Note({ text: 'News comes straight from each channel\'s own public feed. Nothing is loaded in private tabs.' })
  }

  @Builder
  general() {
    Head({ text: 'Search' })
    Goto({
      title: 'Search engine', sub: this.r(engineName(Air.prefs.searchEngine, Air.prefs.customEngine)),
      at: (a: Area) => {
        this.spot = a;
      }, act: () => this.choose( ENGINES.map((e: Engine): string => e.name),
        Air.prefs.searchEngine, (i: number) => {
          if (i === CUSTOM_ENGINE && !Air.prefs.customEngine) {
            customEngine();
          } else {
            Air.prefs.searchEngine = i;
            Sys.toast('Search engine: ' + ENGINES[i].name);
          }
        })
    })
    if (this.r(Air.prefs.searchEngine) === CUSTOM_ENGINE) {
      Goto({ title: 'Custom search address', sub: this.r(Air.prefs.customEngine ? Air.prefs.customEngine : 'Not set'), act: () => customEngine() })
    }
    Flip({
      title: 'Search suggestions', on: this.r(Air.prefs.suggestions),
      sub: 'Shows suggestions from your search engine while you type in the address bar. What you type is sent to it. When off, the address bar only offers ' +
        'search, Perplexity and Wikipedia.', change: (on: boolean) => {
        Air.prefs.suggestions = on;
        Sys.toast(on ? 'Suggestions on' : 'Suggestions off');
      }
    })
    Flip({
      title: 'Open sites directly', on: this.r(Air.prefs.directSearch),
      sub: 'Off by default. Typing just a name, like flappybird, takes you straight to that site\'s page instead of a search page. Full addresses such as ' +
        'chat.deepseek.com always open directly. Off: a name is searched with your search engine. The name is sent to DuckDuckGo to find the site.',
      change: (on: boolean) => {
        Air.prefs.directSearch = on;
        Sys.toast(on ? 'Names open the site directly' : 'Names are searched');
      }
    })
    Flip({
      title: 'SafeSearch', sub: 'Applies to Google searches. Other search engines use their own setting.', on: this.r(Air.prefs.safeSearch),
      change: (on: boolean) => {
        Air.prefs.safeSearch = on;
        Sys.toast(on ? 'SafeSearch on' : 'SafeSearch off');
      }
    })
    Head({ text: 'Start page overview' })
    ForEach([['Wikipedia overview', 'Shows a short summary and pictures from Wikipedia under your search.'],
      ['AI overview', 'Adds an Ask Perplexity button. It opens perplexity.ai in a tab, using your own account and limits.'],
      ['Off', 'Just the search bar.']], (o: string[], i: number) => {
      Choose({ title: o[0], sub: o[1], on: this.r(Air.prefs.overview) === i, act: () => {
        Air.prefs.overview = i;
        Sys.toast(['Start page: Wikipedia overview', 'Start page: AI overview', 'Start page overview off'][i]);
        Ui.bump();
      } })
    }, (o: string[]) => o[0])
    Head({ text: 'On startup and pages' })
    Flip({
      title: 'Restore tabs', sub: 'Open the pages you had open last time. Private tabs are never saved.', on: this.r(Air.prefs.restoreTabs),
      change: (on: boolean) => {
        Air.prefs.restoreTabs = on;
        Sys.toast(on ? 'Tabs will be restored' : 'Tabs will not be restored');
        if (!on) {
          Air.prefs.session = '';
        }
      }
    })
    Flip({ title: 'Request desktop site', sub: 'Open new tabs the way a computer would see them.', on: this.r(Air.prefs.desktop),
      change: (on: boolean) => {
        Air.prefs.desktop = on;
        Sys.toast(on ? 'New tabs open as desktop sites' : 'New tabs open as mobile sites');
      } })
    Head({ text: 'Media and battery' })
    Flip({ title: 'Background play', sub: 'Keep sound playing when the screen is off.', on: this.r(Air.prefs.bgPlay), change: (on: boolean) => {
      Air.prefs.bgPlay = on;
      Sys.toast(on ? 'Background play on' : 'Background play off');
      Air.browser.sound();
    } })
    Goto({ title: 'Battery settings', sub: 'Let HarmonyOS keep Air running in the background', act: () => {
      Sys.openAppSettings();
    } })
  }

  @Builder
  memory() {
    Head({ text: 'Memory limit' })
    Flip({
      title: 'Limit memory use', sub: 'When Air uses more than this, the tabs you haven\'t used for longest go to sleep', on: this.r(Air.prefs.ramLimitOn),
      change: (on: boolean) => {
        Air.prefs.ramLimitOn = on;
        Air.browser.enforceMemory();
        Ui.bump();
      }
    })
    if (this.r(Air.prefs.ramLimitOn)) {
      Column() {
        Text(mb(this.r(Air.browser.limitMb()))).fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
        Slider({ value: this.r(Air.browser.limitMb()), min: MEMORY_MIN, max: Air.browser.maxLimitMb(), step: MEMORY_STEP }).selectedColor(this.pal.link).blockColor(this.pal.link).width('100%').margin({ top: 8 })
          .onChange((v: number) => {
            Air.prefs.ramLimitMb = Math.round(v);
            Ui.bump();
          })
        Row() {
          Text(mb(MEMORY_MIN)).fontSize(12.5).fontColor(this.pal.muted)
          Blank()
          Text(mb(Air.browser.maxLimitMb())).fontSize(12.5).fontColor(this.pal.muted)
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 12, bottom: 12 }).margin({ bottom: 3 }).borderRadius(10)
      .backgroundColor(this.pal.soft)
    }
    if (Air.browser.deviceMb() > 0) {
      Note({ text: `This device has ${mb(Air.browser.deviceMb())} of memory. The limit can go up to ${mb(Air.browser.maxLimitMb())}, so HarmonyOS and your ` +
        'other apps always have room.' })
    }
    Head({ text: 'Right now' })
    Goto({ title: 'Air is using', end: '', sub: `${mb(this.r(Air.browser.usedMb()))}  ·  ${this.r(Air.browser.liveTabs())} tabs awake` })
    Goto({ title: 'Free memory now', sub: 'Put background tabs to sleep and empty the page caches', act: () => {
      Air.browser.freeMemory();
      Sys.toast('Freeing memory');
      setTimeout(() => Ui.bump(), 1500);
    } })
    Note({ text: 'HarmonyOS only tells Air about its own part. The web engine runs separately, so pages use more than this shows. A sleeping tab stays in the tab ' +
      'bar and reloads when you open it. The tab you are on and any tab playing sound are never put to sleep.' })
  }

  @Builder
  step(label: string, by: number, set: (v: number) => void) {
    Text(label).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width(40).height(40).borderRadius(20).textAlign(TextAlign.Center)
      .backgroundColor(this.pal.white).onClick(() => set(by))
  }

  @Builder
  sizer(title: string, sub: string, value: () => number, by: number, set: (v: number) => void) {
    Row() {
      Column({ space: 3 }) {
        Text(title).fontSize(16).fontColor(this.pal.ink)
        Text(sub).fontSize(13).fontColor(this.pal.muted)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      this.step('−', -by, set)
      Text(`${this.r(value())}%`).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width(60).textAlign(TextAlign.Center)
      this.step('+', by, set)
    }.width('100%').constraintSize({ minHeight: 60 }).padding({ left: 18, right: 16, top: 13, bottom: 13 }).margin({ bottom: 3 }).borderRadius(10)
    .backgroundColor(this.pal.soft)
  }

  /** A little drawing of the browser in one of the themes. */
  @Builder
  mini(dark: boolean, wide: string) {
    Column() {
      Row().width('80%').height(14).borderRadius(6).backgroundColor(dark ? '#343B38' : '#FFFFFF').margin({ top: 10 })
      Row().width('60%').height(6).borderRadius(3).backgroundColor(dark ? '#343B38' : '#FFFFFF').margin({ top: 12 }).alignSelf(ItemAlign.Start)
        .offset({ x: 8 })
    }.width(wide).height('100%').backgroundColor(dark ? '#101412' : '#F4F2E9')
  }

  @Builder
  tile(i: number, name: string) {
    Column() {
      Row() {
        if (i === 0) {
          this.mini(false, '50%')
          this.mini(true, '50%')
        } else {
          this.mini(i === 2, '100%')
        }
      }.width('100%').height(84).borderRadius(15).clip(true)
      .border({ width: this.r(Air.prefs.theme) === i ? 3 : 0, color: Pal.SKY })

      Row({ space: 8 }) {
        Radio1({ on: this.r(Air.prefs.theme) === i, sz: 20 })
        Text(name).fontSize(14).fontWeight(this.r(Air.prefs.theme) === i ? FontWeight.Bold : FontWeight.Normal).fontColor(this.pal.ink).flexShrink(1)
      }.margin({ top: 10 })
    }.layoutWeight(1).margin({ left: 6, right: 6 }).onClick(() => {
      Air.prefs.theme = i;
      Ui.theme(i);
      Sys.barColors(Ui.pal.dark);
      Sys.toast('Theme: ' + name);
    })
  }

  @Builder
  themes() {
    Head({ text: 'Toolbar' })
    Flip({ title: 'Bookmarks bar', sub: 'Show your bookmarks under the address bar', on: this.r(Air.prefs.bookmarkBar), change: (on: boolean) => {
      Air.prefs.bookmarkBar = on;
      Ui.bump();
    } })
    Head({ text: 'Start page background' })
    ForEach(PRESETS, (p: string, i: number) => {
      Choose({ title: p, on: this.r(!Air.prefs.bgPicture && Air.prefs.bgPreset === i), act: () => {
        Air.prefs.bgPreset = i;
        Air.prefs.bgPicture = false;
        Ui.bump();
      } })
    }, (p: string) => p)
    Goto({ title: 'Use my own picture', sub: this.r(Air.prefs.bgPicture) ? 'In use. Tap to choose another.' : 'Pick any photo from your phone', act: () => {
      pickPicture();
    } })
    if (this.r(Air.prefs.bgPicture)) {
      Goto({ title: 'Picture fit', sub: this.r(FITS[Air.prefs.bgFit]), at: (a: Area) => {
        this.spot = a;
      }, act: () => this.choose( FITS, Air.prefs.bgFit, (i: number) => {
        Air.prefs.bgFit = i;
      }) })
      Goto({
        title: 'Darken picture', sub: this.r(DIMS[dimStep()]), at: (a: Area) => {
        this.spot = a;
      }, act: () => this.choose( DIMS,
          dimStep(), (i: number) => {
            Air.prefs.bgDim = DIM_VALUES[i];
          })
      })
      Goto({ title: 'Remove my picture', end: '', act: () => {
        Air.prefs.bgPicture = false;
        Files.remove(picturePath());
        Ui.bump();
      } })
    }
    Column().height(10)
    Flip({
      title: 'Sponsored wallpapers', on: this.r(Air.prefs.sponsored),
      sub: 'Sometimes shows a sponsor\'s picture behind the start page, always labelled. Nothing about you is sent or tracked.', change: (on: boolean) => {
        Air.prefs.sponsored = on;
        Sponsors.pick();
        Ui.bump();
      }
    })
    Note({ text: 'This colour or picture shows behind the start page and the tab view.' })
    Head({ text: 'Language and translation' })
    Goto({ title: 'Language', sub: 'Websites are asked for this language, and Air translates other languages into it.',
      strong: true,
      end: this.r(findLang(Air.prefs.language)?.native ?? 'Not chosen'), act: () => askLanguage(false) })
    Flip({
      title: 'Translate pages automatically', on: this.r(Air.prefs.autoTranslate),
      sub: 'When a page is in a different language, Air offers to translate it. HarmonyOS has no translator on the device for other apps, so the page\'s text is sent ' +
        'to Google Translate, and only after you say so. Private tabs, banks and sign-in pages are never offered.', change: (on: boolean) => {
        Air.prefs.autoTranslate = on;
      }
    })
    if (this.r(Air.prefs.translateOk)) {
      Flip({ title: 'Translate without asking', sub: 'You chose Always. Turn off to be asked again.', on: true, change: () => {
        Air.prefs.translateOk = false;
        Ui.bump();
      } })
    }
    this.island()
    Head({ text: 'Theme' })
    Row() {
      ForEach(['System default', 'Light', 'Dark'], (o: string, i: number) => {
        this.tile(i, o)
      }, (o: string) => o)
    }.width('100%').alignItems(VerticalAlign.Top).padding({ left: 10, right: 10, top: 14, bottom: 12 }).borderRadius(20).backgroundColor(this.pal.soft)
    .margin({ bottom: -10 })
    Note({ text: 'System default follows your phone\'s light or dark setting. Web pages follow the theme too.' })
    Head({ text: 'Page zoom' })
    this.sizer('Text and page size', 'Makes pages larger or smaller', () => Air.prefs.zoom, 10, (d: number) => Air.browser.setZoom(Air.prefs.zoom + d))
    Head({ text: 'Fit more on screen' })
    this.sizer('Page layout size', 'Lower shows more of a page at once, so the bottom of sites like YouTube Shorts isn\'t cut off.', () => Air.prefs.pageFit, 5,
      (d: number) => {
        Air.prefs.pageFit = Air.prefs.pageFit + d;
        Air.browser.tabs.forEach((t: Tab) => Air.browser.applyZoom(t));
        Ui.bump();
      })
  }

  @Builder
  privacy() {
    Head({ text: 'Cookies and site data' })
    ForEach(COOKIES, (o: string[], i: number) => {
      Choose({ title: o[0], sub: o[1], on: this.r(Air.prefs.cookieMode) === i, act: () => applied(() => {
        Air.prefs.cookieMode = i;
      }, 'Cookie setting saved') })
    }, (o: string[]) => o[0])
    Flip({ title: 'Clear cookies and site data on exit', sub: 'Forgets them the next time Air starts.', on: this.r(Air.prefs.clearOnExit),
      change: (on: boolean) => {
        Air.prefs.clearOnExit = on;
      } })
    Goto({ title: 'Clear browsing data', sub: 'History, cookies and cached files', act: () => Act.clearData() })
    Head({ text: 'Air Block' })
    Flip({
      title: 'Air Block', on: this.r(Air.prefs.adBlock), sub: `Stops requests to ${Air.ads.size.toLocaleString()} known ad and tracker servers before they load, and ` +
        'hides the empty ad boxes. It never changes a page\'s own layout.', change: (on: boolean) => {
        if (!Air.prefs.extAdBlock) {
          Sys.toast('Air Block is turned off in Extensions. Switch it on there first.');
          Ui.bump();
        } else {
          applied(() => {
            Air.prefs.adBlock = on;
          }, on ? 'Air Block on' : 'Air Block off');
        }
      }
    })
    if (this.r(Air.prefs.adBlock)) {
      Head({ text: 'Blocking strength' })
      ForEach(LEVELS, (o: string[], i: number) => {
        Choose({ title: o[0], sub: o[1], on: this.r(Air.prefs.adLevel) === i, act: () => applied(() => {
          Air.prefs.adLevel = i;
        }, 'Blocking strength: ' + o[0]) })
      }, (o: string[]) => o[0])
      Note({ text: 'YouTube, sign-in pages, banks, shops, streaming and captcha pages are always kept on the gentlest setting so they keep working. Changes apply ' +
        'the next time a page loads.' })
    }
    Head({ text: 'Air Sentinel' })
    Flip({
      title: 'Air Sentinel', on: this.r(Air.prefs.antivirus),
      sub: 'Scans your downloads, warns about fake look-alike addresses, risky files and dangerous sites. It protects what you do in Air; it does not scan the ' +
        'rest of your device.', change: (on: boolean) => {
        if (!Air.prefs.extSentinel) {
          Sys.toast('Air Sentinel is turned off in Extensions. Switch it on there first.');
          Ui.bump();
        } else {
          Air.prefs.antivirus = on;
        }
      }
    })
    Head({ text: 'Safe browsing and hacker protection' })
    Flip({ title: 'Warn about dangerous sites', sub: 'Blocks phishing and malware pages before they open.', on: this.r(Air.prefs.safeBrowsing),
      change: (on: boolean) => applied(() => {
        Air.prefs.safeBrowsing = on;
      }) })
    Flip({ title: 'HTTPS-only mode', sub: 'Only opens sites over a secure connection. Sites without one will not load.', on: this.r(Air.prefs.httpsOnly),
      change: (on: boolean) => {
        Air.prefs.httpsOnly = on;
      } })
    Flip({ title: 'Block pop-ups and sneaky redirects', sub: 'Stops pages from opening windows you didn\'t ask for.', on: this.r(Air.prefs.blockPopups),
      change: (on: boolean) => {
        Air.prefs.blockPopups = on;
      } })
    Flip({ title: 'Website notifications', sub: 'Lets open pages ask to send you notifications. Each site still has to ask, and you can block it.',
      on: this.r(Air.prefs.siteNotifications), change: (on: boolean) => applied(() => {
        Air.prefs.siteNotifications = on;
      }) })
    Flip({ title: 'Stop pages opening other apps', sub: 'A page can only open another app after you tap something.', on: this.r(Air.prefs.blockExternal),
      change: (on: boolean) => {
        Air.prefs.blockExternal = on;
      } })
    Flip({ title: 'Remove tracking from links', sub: 'Strips utm_, fbclid, gclid and similar tags from addresses.', on: this.r(Air.prefs.stripTracking),
      change: (on: boolean) => {
        Air.prefs.stripTracking = on;
      } })
    Flip({ title: 'Fingerprinting protection', on: this.r(Air.prefs.fingerprint),
      sub: 'Makes it harder for sites to identify your device. Can affect video and canvas sites, so it is off by default (Aggressive turns it on).',
      change: (on: boolean) => applied(() => {
        Air.prefs.fingerprint = on;
      }) })
    Flip({ title: 'Warn before risky downloads', sub: 'Asks first about programs, scripts and files from insecure links.', on: this.r(Air.prefs.warnDownloads),
      change: (on: boolean) => {
        Air.prefs.warnDownloads = on;
      } })
    Flip({ title: 'Send Global Privacy Control', sub: 'Tells sites not to sell or share your data.', on: this.r(Air.prefs.gpc),
      change: (on: boolean) => applied(() => {
        Air.prefs.gpc = on;
      }) })
    Head({ text: 'Site permissions' })
    Flip({ title: 'Ask before using location', sub: 'Turn off to block every site from your location.', on: this.r(Air.prefs.askLocation), change: (on: boolean) => {
      Air.prefs.askLocation = on;
    } })
    Flip({ title: 'Ask before using camera and microphone', sub: 'Turn off to block every site from both.', on: this.r(Air.prefs.askMedia),
      change: (on: boolean) => {
        Air.prefs.askMedia = on;
      } })
    Head({ text: 'Private tabs' })
    Flip({ title: 'Hide private tabs', sub: 'Keeps private tabs out of screenshots and the recent-apps view.', on: this.r(Air.prefs.secureTabs),
      change: (on: boolean) => {
        Air.prefs.secureTabs = on;
        Sys.toast(on ? 'Private tabs are hidden' : 'Private tabs can be captured');
        Sys.privacy(Air.browser.privateMode && on);
      } })
  }

  private found(): Login[] {
    const q = this.logins.trim().toLowerCase();
    return this.r(Air.vault.logins.list.filter((l: Login) => !q || (l.origin + ' ' + l.username).toLowerCase().includes(q)).slice(0, 150));
  }

  @Builder
  passwords() {
    Head({ text: 'Passwords' })
    if (!this.r(Air.vault.ready)) {
      Note({ text: 'The secure key store isn\'t available right now, so passwords can\'t be saved or read.' })
    }
    Flip({ title: 'Offer to save passwords', sub: 'Passwords are encrypted on this device with a key that never leaves it.', on: this.r(Air.prefs.savePasswords),
      change: (on: boolean) => {
        Air.prefs.savePasswords = on;
      } })
    Goto({ title: 'Add password', sub: 'Save a sign-in by hand', end: '+', act: () => addPassword() })
    Head({ text: `Saved passwords (${this.r(Air.vault.logins.list.length)})` })
    if (this.r(Air.vault.logins.list.length) === 0) {
      Note({ text: 'Sign-ins you save will appear here. You can also import them from Chrome or Brave in Import and export.' }).margin({ top: -10 })
    } else {
      SearchBox({ hint: 'Search passwords', tall: 48, change: (v: string) => {
        this.logins = v;
      } })
      if (this.found().length === 0) {
        Note({ text: 'No passwords match.' })
      }
      ForEach(this.found(), (l: Login) => {
        Goto({ title: trimWww(hostOf(l.origin)), sub: l.username ? l.username : '(no username)', act: () => showLogin(l) })
      }, (l: Login) => `${l.id}|${l.time}|${l.username}`)
      if (this.found().length === 150) {
        Note({ text: 'Showing the first 150. Search to find the others.' })
      }
    }
    Head({ text: 'More' })
    if (this.r(Air.prefs.neverSave.length) > 0) {
      Goto({ title: 'Sites that never save passwords', sub: `${this.r(Air.prefs.neverSave.length)} site(s). Tap to ask again.`, act: () => {
        Air.prefs.neverSave = [];
        Sys.toast('Air will ask again');
        Ui.bump();
      } })
    }
    if (this.r(Air.vault.logins.list.length) > 0) {
      Goto({ title: 'Delete all passwords', sub: 'Removes every saved password from this device', end: '', danger: true, act: () => {
        deletePasswords();
      } })
    }
  }

  @Builder
  downloads() {
    Head({ text: 'Downloads' })
    Goto({ title: 'Location', sub: 'Air\'s own folder. Save to Files puts a copy where other apps can see it.', end: 'Air' })
    Goto({ title: 'Open downloads', sub: 'See, search and open what you have downloaded', act: () => Ui.open('downloads') })
    Goto({ title: 'Clear download list', end: '', sub: 'Takes everything off the list and deletes the files Air keeps. Copies you saved to Files stay.', act: () => {
      clearDownloads();
    } })
    Head({ text: 'Safety' })
    Goto({ title: 'Download safety checks', sub: 'Warnings for programs and insecure links are in Privacy and security', act: () => Ui.open('settings', 'privacy') })
  }

  @Builder
  data() {
    Head({ text: 'Move from another browser' })
    Goto({ title: 'Import from another browser', sub: 'Pick your exported bookmarks, passwords and history files together', act: () => {
      importFiles('');
    } })
    Goto({ title: 'How do I get these files?', sub: 'Steps for Chrome, Brave, Edge and Firefox', act: () => howTo() })
    Head({ text: 'Bookmarks' })
    Goto({ title: 'Import bookmarks', sub: 'From a Chrome, Brave, Edge or Firefox .html file', act: () => {
      importFiles('bookmarks');
    } })
    Goto({ title: 'Export bookmarks', sub: `${this.r(Air.browser.bookmarks.length)} bookmarks, saved as an .html file`, act: () => {
      exportBookmarks();
    } })
    Head({ text: 'Passwords' })
    Goto({ title: 'Import passwords', sub: 'From a .csv file (Chrome, Brave, Edge, Firefox, Bitwarden)', act: () => {
      importFiles('passwords');
    } })
    Goto({ title: 'Export passwords', sub: `${this.r(Air.vault.logins.list.length)} saved. The file is not encrypted.`, act: () => {
      exportPasswords();
    } })
    Note({ text: 'These files use the same formats as Chrome and Brave, so you can move your data in or out of Air. Delete a passwords file as soon as you are ' +
      'done with it. Moving from Air on Android works the same way: export there, import here.' })
  }

  @Builder
  island() {
    Head({ text: 'Air Island' })
    Flip({ title: 'Air Island', on: this.r(Air.prefs.island),
      sub: 'A black pill around the camera that grows for music, downloads, timers and charging. Hold it to open it.', change: (on: boolean) => {
        if (on) {
          islandOn();
        } else {
          Island.setOn(false);
        }
      } })
    if (this.r(Air.prefs.island)) {
      Flip({ title: 'Show it when nothing is going on', on: this.r(Air.prefs.islandAlways), sub: 'Off: it only appears when there is something to show.',
        change: (on: boolean) => {
          Air.prefs.islandAlways = on;
          Ui.bump();
        } })
      Flip({ title: 'Music and video', on: this.r(Air.prefs.islandSound), sub: 'Every tab that plays, and its website', change: (on: boolean) => {
        Air.prefs.islandSound = on;
        Ui.bump();
      } })
      Flip({ title: 'Downloads', on: this.r(Air.prefs.islandDownloads), sub: 'All of them, and how far they are', change: (on: boolean) => {
        Air.prefs.islandDownloads = on;
        Ui.bump();
      } })
      Flip({ title: 'Short news', on: this.r(Air.prefs.islandAlerts), sub: 'Charging, low battery, silent mode, headphones and unlocking', change: (on: boolean) => {
        Air.prefs.islandAlerts = on;
        Ui.bump();
      } })
      Goto({ title: 'How it works', sub: 'The guide to the island', act: () => this.show('help') })
    }
  }

  @Builder
  help() {
    ForEach(GUIDE, (g: string[]) => {
      Head({ text: g[0] })
      ForEach(g.slice(1), (line: string) => {
        Goto({ title: line.split('|')[0], sub: line.split('|')[1], end: '' })
      }, (line: string) => line)
    }, (g: string[]) => g[0])
    Column().height(12)
    Goto({ title: 'Island settings', sub: 'Turn it on or off and choose what it shows', act: () => this.show('themes') })
  }

  @Builder
  about() {
    Head({ text: 'About' })
    Goto({ title: 'Air 2.0', sub: `Engine: ArkWeb. System API level ${Sys.api}.`, end: '' })
    Goto({ title: 'Licences', end: '', sub: 'Air\'s code: MIT. The Air logo: all rights reserved. Engine: ArkWeb, part of HarmonyOS. See LICENSE, LOGO-LICENSE.md and ' +
      'NOTICE.md in the source.' })
    Goto({ title: 'Ad and tracker lists', end: '', sub: 'Built from EasyList and EasyPrivacy (CC BY-SA 3.0 / GPLv3) plus a short hand-picked list. ' +
      `${Air.ads.size.toLocaleString()} servers blocked.` })
  }

  @Builder
  section() {
    Text(sectionName(this.r(Ui.section))).fontSize(26).fontColor(this.pal.ink).width('100%').padding({ left: 8, right: 8, top: 14, bottom: 4 })
      .margin({ bottom: -10 })
    if (this.r(Ui.section) === 'privacy') {
      this.privacy()
    } else if (this.r(Ui.section) === 'news') {
      this.news()
    } else if (this.r(Ui.section) === 'passwords') {
      this.passwords()
    } else if (this.r(Ui.section) === 'memory') {
      this.memory()
    } else if (this.r(Ui.section) === 'themes') {
      this.themes()
    } else if (this.r(Ui.section) === 'downloads') {
      this.downloads()
    } else if (this.r(Ui.section) === 'data') {
      this.data()
    } else if (this.r(Ui.section) === 'about') {
      this.about()
    } else if (this.r(Ui.section) === 'help') {
      this.help()
    } else {
      this.general()
    }
  }

  @Builder
  results() {
    if (this.hits().length === 0) {
      Note({ text: `No setting matches "${this.query.trim()}".` })
    } else {
      Head({ text: this.hits().length === 1 ? '1 result' : `${this.hits().length} results` }).margin({ top: -10 })
    }
    ForEach(this.hits(), (e: string[]) => {
      Goto({ title: e[0], sub: sectionName(e[2]), act: () => this.show(e[2]) })
    }, (e: string[]) => e[0])
  }

  @Builder
  search() {
    ForEach([this.turn], () => {
      SearchBox({ hint: 'Search settings', tall: 48, letters: 16, side: 16, lens: true, change: (v: string) => {
        this.query = v;
      } })
    }, (n: number) => String(n))
  }

  @Builder
  content() {
    Scroll(this.body) {
      Column() {
        if (this.query.trim()) {
          this.results()
        } else {
          this.section()
        }
      }.width('100%').constraintSize({ maxWidth: this.wide >= 600 ? 1100 : 760 })
      .padding({ left: this.wide >= 600 ? 24 : 16, right: this.wide >= 600 ? 24 : 16, top: 4, bottom: 40 })
    }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
  }

  build() {
    Column() {
      if (this.wide >= 600) {
        // The arrow and "Settings" on the left, the search box on the right, all on one row.
        Row() {
          Row({ space: 14 }) {
            IcBtn({ src: $r('app.media.ic_back'), label: 'Back', sz: 48, icon: 24, act: () => {
              Ui.page = '';
              Ui.bump();
            } })
            Text('Settings').fontSize(26).fontColor(this.pal.ink)
          }.width(290).padding({ left: 14 })

          Column() {
            this.search()
          }.layoutWeight(1).padding({ right: 24 })
        }.width('100%').padding({ top: 14, bottom: 6 })

        Row() {
          Scroll() {
            Column() {
              this.nav()
            }.width('100%').padding({ left: 12, right: 12, top: 8, bottom: 8 })
          }.width(290).height('100%').align(Alignment.Top).scrollBar(BarState.Off)

          this.content()
        }.width('100%').layoutWeight(1).alignItems(VerticalAlign.Top)
      } else {
        Column() {
          this.search()
        }.padding({ left: 16, right: 16, top: 10, bottom: 6 })
        this.chips()
        this.content()
      }
    }.width('100%').height('100%')
  }
}
