// The main menu (showMenu) and the panel about the site you are on (SitePanel.kt).
import { blockerOffFor, fragile, hostOf, trimWww } from '../core/Urls';
import { Air } from '../model/Air';
import { Tab } from '../model/Tab';
import { Pal, Ui } from '../model/Ui';
import { Choice, SiteKind } from '../native/Prefs';
import { Sys } from '../native/Sys';
import { Act } from './Actions';
import { arrive, Ic, IcBtn, std, Sw } from './Kit';

@Component
export struct MainMenu {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private go(run: () => void): void {
    Ui.menu = false;
    run();
    Ui.bump();
  }

  private withTab(run: (t: Tab) => void): void {
    const t = Air.browser.active();
    if (t) {
      run(t);
    }
  }

  private page(): Tab | null {
    return this.r(Act.web());
  }

  @Builder
  tile(icon: Resource, label: string, run: () => void) {
    Column({ space: 6 }) {
      Ic({ src: icon, sz: 24 })
      Text(label).fontSize(12).fontColor(this.pal.muted).maxLines(1)
    }.layoutWeight(1).padding({ left: 2, right: 2, top: 10, bottom: 10 }).margin({ left: 3, right: 3 }).borderRadius(16).backgroundColor(this.pal.soft)
    .onClick(() => this.go(run))
  }

  @Builder
  item(icon: Resource, label: string, run: () => void) {
    Row({ space: 16 }) {
      Ic({ src: icon, sz: 22 })
      Text(label).fontSize(15.5).fontColor(this.pal.ink)
    }.width('100%').height(48).padding({ left: 14, right: 12 }).borderRadius(14).onClick(() => this.go(run))
  }

  @Builder
  line() {
    Row().height(1).width('96%').backgroundColor(this.pal.line).margin({ top: 6, bottom: 6 })
  }

  @Builder
  step(label: string, by: number) {
    Button({ type: ButtonType.Normal }) {
      Text(label).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
    }.width(34).height(34).borderRadius(16).backgroundColor(this.pal.soft).onClick(() => Air.browser.setZoom(Air.prefs.zoom + by))
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          this.tile($r('app.media.ic_newtab'), 'New tab', () => {
            Air.browser.newTab('', false);
          })
          this.tile($r('app.media.ic_eye_off'), 'Private', () => {
            Air.browser.newTab('', true);
          })
          this.tile($r('app.media.ic_bookmark'), 'Bookmarks', () => Ui.open('bookmarks'))
          this.tile($r('app.media.ic_history'), 'History', () => Ui.open('history'))
        }.width('100%').margin({ bottom: 6 })

        if (this.wide < 600) {
          if (this.r(Air.browser.active()?.canForward)) {
            this.item($r('app.media.ic_forward'), 'Forward', () => this.withTab((t: Tab) => Air.browser.forward(t)))
          }
          this.item($r('app.media.ic_reload'), 'Reload', () => this.withTab((t: Tab) => Air.browser.reload(t)))
          this.item($r('app.media.ic_home'), 'Home', () => this.withTab((t: Tab) => Air.browser.goHome(t)))
        }
        this.item($r('app.media.ic_extension'), 'Extensions', () => Ui.open('extensions'))
        this.item($r('app.media.ic_group'), this.r(Air.browser.active() && Air.browser.groupOf(Air.browser.active() as Tab)) ? 'Tab group...' : 'Add tab to group...', () => this.withTab((t: Tab) => Act.groupMenu(t)))
        this.item($r('app.media.ic_copy'), 'Duplicate tab', () => Act.duplicate())
        this.item($r('app.media.ic_close'), 'Close other tabs', () => Act.closeOthers())
        this.line()
        this.item($r('app.media.ic_download'), 'Downloads', () => Ui.open('downloads'))
        this.item($r('app.media.ic_recent'), 'Recent tabs', () => Ui.open('recent'))
        this.item($r('app.media.ic_trash'), 'Clear browsing data', () => Ui.open('settings', 'privacy'))
        if (this.r(Air.browser.closed.length) > 0) {
          this.item($r('app.media.ic_newtab'), 'Reopen closed tab', () => Air.browser.reopenClosed())
        }
        this.item($r('app.media.ic_install'), 'Add to home screen', () => Act.addToHome())
        this.line()
        this.item($r('app.media.ic_bookmark'), this.page() && this.r(Air.browser.isBookmarked(this.page()?.url ?? '')) ? 'Remove bookmark' : 'Bookmark page',
          () => Act.bookmark())
        this.item($r('app.media.ic_camera'), 'Save screenshot', () => {
          Act.screenshot();
        })
        this.item($r('app.media.ic_file'), 'Save as PDF', () => {
          Act.pdf();
        })
        if (this.page()) {
          if (this.page()?.translated) {
            this.item($r('app.media.ic_globe'), 'Show original page', () => this.withTab((t: Tab) => Air.browser.untranslate(t)))
          } else {
            this.item($r('app.media.ic_globe'), 'Translate page', () => this.withTab((t: Tab) => {
              Act.translate(t);
            }))
          }
        }
        this.item($r('app.media.ic_search'), 'Find in page', () => Act.find())
        this.item($r('app.media.ic_copy'), 'Copy link', () => Act.copyLink())
        this.item($r('app.media.ic_share'), 'Share page', () => Act.share())
        this.item($r('app.media.ic_desktop'), this.r(Air.prefs.desktop) ? 'Mobile mode' : 'Desktop mode', () => Act.desktop())
        Row() {
          Ic({ src: $r('app.media.ic_zoom'), sz: 22 })
          Text('Zoom').fontSize(15.5).fontColor(this.pal.ink).layoutWeight(1).margin({ left: 16 })
          this.step('−', -10)
          Text(`${this.r(Air.prefs.zoom)}%`).fontSize(13).fontColor(this.pal.ink).width(46).textAlign(TextAlign.Center)
          this.step('+', 10)
        }.width('100%').height(48).padding({ left: 14, right: 4 })
        this.line()
        this.item($r('app.media.ic_tune'), 'Settings', () => Ui.open('settings'))
      }.padding(8)
    }
    .scrollBar(BarState.Off)
    .width(Math.min(330, this.wide - 16))
    .constraintSize({ maxHeight: this.high - 130 })
    .borderRadius(24)
    .backgroundColor(this.pal.white)
    .border({ width: 1, color: this.pal.line })
    .shadow({ radius: 24, color: '#40000000', offsetY: 8 })
    .transition(arrive(0, -5, 0.98, 160))
  }
}

class Perm {
  readonly kind: string;
  readonly title: string;
  readonly icon: Resource;

  constructor(kind: string, title: string, icon: Resource) {
    this.kind = kind;
    this.title = title;
    this.icon = icon;
  }
}

function perms(): Perm[] {
  return [
    new Perm(SiteKind.LOCATION, 'Location', $r('app.media.ic_pin')),
    new Perm(SiteKind.CAMERA, 'Camera', $r('app.media.ic_camera')),
    new Perm(SiteKind.MIC, 'Microphone', $r('app.media.ic_mic')),
    new Perm(SiteKind.NOTIFY, 'Notifications', $r('app.media.ic_bell')),
    new Perm(SiteKind.DRM, 'Protected content', $r('app.media.ic_lock')),
    new Perm(SiteKind.POPUPS, 'Pop-ups and redirects', $r('app.media.ic_desktop'))
  ];
}

const COOKIES: string[] = ['Allow all cookies', 'Block cross-site cookies', 'Block third-party cookies', 'Block all cookies'];
const LEVELS: string[] = ['Light', 'Standard  (recommended)', 'Strong', 'Aggressive'];

@Component
export struct SitePanel {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  /** Something was changed that only a fresh load shows. */
  private dirty: boolean = false;
  @StorageProp('height') high: number = 780;
  /** Which way the next page slides in. */
  @State ahead: boolean = true;
  private tab: Tab | undefined = Air.browser.active();

  aboutToDisappear(): void {
    const t = this.tab;
    if (this.dirty && t && t.live && !t.home) {
      Air.browser.applyTo(t);
      Air.browser.reload(t);
    }
  }

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private host(): string {
    return this.r(this.tab ? hostOf(this.tab.url) : '');
  }

  private secure(): boolean {
    return this.r(this.tab ? this.tab.url.startsWith('https://') : false);
  }

  private get(kind: string): number {
    return this.r(Air.sites.get(kind, this.host()));
  }

  private word(kind: string): string {
    const v = this.get(kind);
    return v === Choice.ALLOW ? 'Allow' : v === Choice.BLOCK ? 'Block' : kind === SiteKind.POPUPS ? 'Default' : 'Ask';
  }

  private summary(): string {
    const l = perms().filter((p: Perm) => this.get(p.kind) !== Choice.ASK).map((p: Perm) => p.title + ' ' + this.word(p.kind).toLowerCase());
    if (this.get(SiteKind.AUTOPLAY) === Choice.BLOCK) {
      l.push('Autoplay blocked');
    }
    if (this.get(SiteKind.CROSS_SITE) === Choice.BLOCK) {
      l.push('Cross-site cookies blocked');
    }
    return l.length > 0 ? l.join('  ·  ') : 'Location, camera, microphone, autoplay, protected content and more';
  }

  private total(): string {
    return this.r(this.tab ? String(this.tab.blocked) : '0');
  }

  private title(): string {
    const s = this.r(Ui.site);
    if (s.startsWith('perm:')) {
      const p = perms().find((x: Perm) => 'perm:' + x.kind === s);
      return p ? p.title : '';
    }
    return s === 'shields' ? 'Air Block' : s === 'conn' ? 'Connection' : s === 'cookies' ? 'Cookies and site data' : 'Permissions';
  }

  private shred(): void {
    const t = this.tab;
    if (!t) {
      return;
    }
    const name = trimWww(this.host());
    Ui.confirm(`Shred data for ${name}?`, 'Cookies, local storage, cached files and your permission choices for this site are deleted. You\'ll be signed out of it.',
      'Shred', 'Cancel', true).then(async (ok: boolean) => {
      if (ok) {
        this.dirty = false;
        Ui.site = '';
        await Air.browser.shred(t);
        Sys.toast(`Shredded data for ${name}`);
      }
    });
  }

  private to(page: string, ahead: boolean = true): void {
    this.ahead = ahead;
    animateTo({ duration: 340, curve: std() }, () => {
      Ui.site = page;
    });
    Ui.bump();
  }

  private reload(): void {
    const t = this.tab;
    if (t && t.live && !t.home) {
      Air.browser.applyTo(t);
      Air.browser.reload(t);
    }
    Ui.bump();
  }

  private set(kind: string, v: number): void {
    Air.sites.set(kind, this.host(), v);
    this.dirty = true;
    Ui.bump();
  }

  @Builder
  divider(left: number) {
    Row() {
      Row().width('100%').height(0.5).backgroundColor(this.pal.dark ? '#33FFFFFF' : '#26000000')
    }.width('100%').height(0.5).padding({ left: left })
  }

  @Builder
  labels(title: string, sub: string) {
    Column() {
      Text(title).fontSize(15.5).fontColor(this.pal.ink)
      if (sub) {
        Text(sub).fontSize(12.5).fontColor(this.pal.muted)
      }
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  /** `end`: '' nothing, '›' opens a page, 'tune' a permission, 'on' and 'off' a switch. */
  @Builder
  line(icon: Resource, title: string, sub: string, end: string, act: () => void, flip: () => void) {
    Row() {
      Stack() {
        Ic({ src: icon, sz: 20 })
      }.width(36).height(36).borderRadius(12).backgroundColor(this.pal.soft).margin({ right: 14 })
      this.labels(title, sub)
      if (end === '›') {
        Text('›').fontSize(22).fontColor(this.pal.muted)
      } else if (end === 'tune') {
        IcBtn({ src: $r('app.media.ic_tune'), label: 'Change ' + title.toLowerCase(), sz: 40, icon: 22, act: act })
      } else if (end) {
        Row() {
          Sw({ on: end === 'on' })
        }.onClick(() => flip())
      }
    }.width('100%').constraintSize({ minHeight: 62 }).padding({ left: 16, right: 14, top: 8, bottom: 8 }).onClick(() => act())
  }

  @Builder
  pick(label: string, on: boolean, act: () => void) {
    Row() {
      Text(label).fontSize(15).fontColor(this.pal.ink).fontWeight(on ? FontWeight.Bold : FontWeight.Normal).layoutWeight(1)
      if (on) {
        Ic({ src: $r('app.media.ic_check'), sz: 18 })
      }
    }.width('100%').height(44).onClick(() => act())
  }

  @Builder
  flip(title: string, sub: string, on: boolean, act: () => void) {
    Row() {
      this.labels(title, sub)
      Sw({ on: on })
    }.width('100%').constraintSize({ minHeight: 50 }).onClick(() => act())
  }

  @Builder
  info(title: string, body: string) {
    Column({ space: 3 }) {
      if (title) {
        Text(title).fontSize(15.5).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
      }
      Text(body).fontSize(13.5).fontColor(this.pal.muted)
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 20, right: 18, top: 12, bottom: 6 })
  }

  @Builder
  main() {
    Row() {
      Text(trimWww(this.host()).substring(0, 1).toUpperCase()).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width(42).height(42)
        .textAlign(TextAlign.Center).borderRadius(21).backgroundColor(this.pal.soft).margin({ right: 12 })
      Column({ space: 2 }) {
        Text(trimWww(this.host())).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 5 }) {
          Ic({ src: $r('app.media.ic_lock'), sz: 13 }).opacity(0.8)
          Text(this.secure() ? 'Secure connection' : 'Not secure').fontSize(12.5).fontColor(this.secure() ? this.pal.muted : Pal.RED)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).onClick(() => this.to('conn'))

      IcBtn({ src: $r('app.media.ic_close'), label: 'Close', sz: 44, icon: 20, act: () => {
        Ui.site = '';
        Ui.bump();
      } })
    }.width('100%').padding({ left: 16, right: 6, top: 14, bottom: 10 })

    this.divider(66)
    this.line($r('app.media.ic_shield'), 'Air Block', this.r(Air.sites.ads(this.host()) && Air.prefs.adBlock) ?
      `${this.total()} ads and trackers blocked on this page` : 'Off for this site', this.r(Air.sites.ads(this.host()) && Air.prefs.adBlock) ? 'on' : 'off',
      () => this.to('shields'), () => {
      const on = !(Air.sites.ads(this.host()) && Air.prefs.adBlock);
      if (on && !Air.prefs.adBlock && !Air.prefs.extAdBlock) {
        Sys.toast('Air Block is turned off in Extensions. Switch it on there first.');
        return;
      }
      if (on && !Air.prefs.adBlock) {
        Air.prefs.adBlock = true;
        Air.browser.applySettings();
      }
      Air.sites.setAds(this.host(), on);
      this.reload();
    })
    this.divider(66)
    this.line($r('app.media.ic_code'), 'JavaScript', this.r(Air.sites.js(this.host())) ? 'Allowed' : 'Blocked on this site',
      this.r(Air.sites.js(this.host())) ? 'on' : 'off', () => {
    }, () => {
      Air.sites.setJs(this.host(), !Air.sites.js(this.host()));
      this.reload();
    })
    this.divider(66)
    this.line($r('app.media.ic_cookie'), 'Cookies and site data', this.r(COOKIES[Air.prefs.cookieMode]), '›', () => this.to('cookies'), () => {
    })
    this.divider(66)
    this.line($r('app.media.ic_tune'), 'Permissions', this.summary(), '›', () => this.to('perms'), () => {
    })
    this.divider(66)
    this.line($r('app.media.ic_trash'), 'Shred site data', 'Cookies, storage and cache for this site', '', () => this.shred(), () => {
    })
    this.divider(66)
    Row({ space: 16 }) {
      if (this.r(Air.sites.customised(this.host()))) {
        Text('Reset for this site').fontSize(14.5).fontWeight(FontWeight.Bold).fontColor(this.pal.link).padding({ top: 10, bottom: 10 }).onClick(() => {
          Air.sites.reset(this.host());
          this.reload();
        })
      }
      Text('Privacy settings').fontSize(14.5).fontWeight(FontWeight.Bold).fontColor(this.pal.link).padding({ top: 10, bottom: 10 })
        .onClick(() => Ui.open('settings', 'privacy'))
    }.width('100%').padding({ left: 16, right: 12, top: 4, bottom: 2 })
  }

  @Builder
  shields() {
    this.info(`${this.total()} blocked on this page`, 'Requests to known ad and tracker servers were stopped before they loaded.')
    if (this.r(this.tab ? fragile(this.host()) || blockerOffFor(this.tab.url) : false)) {
      this.info('Gentle mode', 'This kind of site (video, sign-in, shopping or banking) always uses the lightest blocking so it keeps working.')
    }
    Text('Blocking strength').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).width('100%').padding({ left: 20, right: 16, top: 10, bottom: 2 })
    Column() {
      ForEach([0, 1, 2, 3], (i: number) => {
        this.pick(LEVELS[i], this.r(Air.prefs.adLevel === i), () => {
          Air.prefs.adLevel = i;
          Air.browser.applySettings();
          this.reload();
        })
      }, (i: number) => `${i}|${this.r(Air.prefs.adLevel === i)}`)
    }.padding({ left: 66, right: 14, bottom: 8 })
  }

  @Builder
  conn() {
    this.info(this.secure() ? 'Connection is secure' : 'Connection is not secure',
      this.secure() ? 'Information you send to this site, such as passwords or card numbers, is private.' :
        'Others on the network may be able to see what you send to this site. Don\'t enter passwords or card numbers.')
    Column() {
      this.flip('Upgrade connections to HTTPS', 'All sites', this.r(Air.prefs.httpsOnly), () => {
        Air.prefs.httpsOnly = !Air.prefs.httpsOnly;
        Ui.bump();
      })
    }.padding({ left: 66, right: 14, bottom: 8 })
  }

  @Builder
  cookies() {
    Column() {
      ForEach([0, 1, 2, 3], (i: number) => {
        this.pick(COOKIES[i], this.r(Air.prefs.cookieMode === i), () => {
          Air.prefs.cookieMode = i;
          Air.browser.applySettings();
          Ui.bump();
        })
      }, (i: number) => `${i}|${this.r(Air.prefs.cookieMode === i)}`)
    }.padding({ left: 66, right: 14, bottom: 8 })

    this.divider(16)
    Column() {
      this.flip('Block fingerprinting', 'All sites', this.r(Air.prefs.fingerprint), () => {
        Air.prefs.fingerprint = !Air.prefs.fingerprint;
        Air.browser.applySettings();
        Ui.bump();
      })
    }.padding({ left: 66, right: 14, bottom: 8 })
  }

  @Builder
  permList() {
    ForEach(perms(), (p: Perm) => {
      this.line(p.icon, p.title, this.word(p.kind) + (this.get(p.kind) === Choice.ASK ? ' (default)' : ''), 'tune', () => this.to('perm:' + p.kind), () => {
      })
    }, (p: Perm) => `${p.kind}|${this.get(p.kind)}`)
    this.line($r('app.media.ic_volume'), 'Autoplay with sound', 'Pages that start playing sound by themselves',
      this.get(SiteKind.AUTOPLAY) !== Choice.BLOCK ? 'on' : 'off', () => {
    }, () => this.set(SiteKind.AUTOPLAY, this.get(SiteKind.AUTOPLAY) !== Choice.BLOCK ? Choice.BLOCK : Choice.ALLOW))
    this.line($r('app.media.ic_cookie'), 'Cross-site cookies', 'Other sites using this site\'s storage inside a page',
      this.get(SiteKind.CROSS_SITE) !== Choice.BLOCK ? 'on' : 'off', () => {
    }, () => this.set(SiteKind.CROSS_SITE, this.get(SiteKind.CROSS_SITE) !== Choice.BLOCK ? Choice.BLOCK : Choice.ALLOW))
    this.info('', 'Your choice is remembered for this site only. The page reloads when you close this panel so a change takes effect.')
  }

  @Builder
  perm(kind: string) {
    Column() {
      ForEach([0, 1, 2], (i: number) => {
        this.pick(i === 0 ? (kind === SiteKind.POPUPS ? 'Follow my Settings' : 'Ask every time') : i === 1 ? 'Allow' : 'Block', this.get(kind) === i,
          () => this.set(kind, i))
      }, (i: number) => `${kind}|${i}|${this.get(kind) === i}`)
    }.padding({ left: 66, right: 14, bottom: 8 })
    this.info('', 'Ask means the site has to ask you each time.')
  }

  @Builder
  page(key: string) {
    Column() {
      if (key !== 'main') {
        Row({ space: 6 }) {
          IcBtn({ src: $r('app.media.ic_back'), label: 'Back', sz: 44, icon: 22, act: () => this.to(Ui.site.startsWith('perm:') ? 'perms' : 'main', false) })
          Text(this.title()).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).layoutWeight(1)
        }.width('100%').padding({ left: 4, right: 16, top: 6, bottom: 6 })
        this.divider(0)
      }
      if (key === 'main') {
        this.main()
      } else if (key === 'shields') {
        this.shields()
      } else if (key === 'conn') {
        this.conn()
      } else if (key === 'cookies') {
        this.cookies()
      } else if (key === 'perms') {
        this.permList()
      } else {
        this.perm(key.substring(5))
      }
    }.width('100%').padding({ left: 4, right: 4, top: 4, bottom: 6 }).backgroundColor(this.pal.white)
  }

  build() {
    Scroll() {
      Column() {
        ForEach([this.r(Ui.site)], (k: string) => {
          Column() {
            this.page(k)
          }.transition(TransitionEffect.asymmetric(
            TransitionEffect.translate({ x: this.ahead ? '100%' : '-28%' }).combine(TransitionEffect.OPACITY).animation({ duration: 340, curve: std() }),
            TransitionEffect.IDENTITY))
        }, (k: string) => k)
      }
    }
    .scrollBar(BarState.Off)
    .width(Math.min(364, this.wide - 16))
    .constraintSize({ maxHeight: this.high - 190 })
    .borderRadius(14)
    .clip(true)
    .backgroundColor(this.pal.white)
    .border({ width: 1, color: this.pal.line })
    .shadow({ radius: 16, color: '#40000000', offsetY: 4 })
    .transition(arrive(0, -6, 0.97, 260))
  }
}
