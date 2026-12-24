// The tab strip, toolbar, bookmarks bar, find bar, zoom and the list under the address bar (MainActivity.kt, Suggestions.kt).
import { display, encode, hostOf, isWeb, trimWww } from '../core/Urls';
import { engineName } from '../core/Engines';
import { Saved } from '../core/Library';
import { Ext } from '../ext/ExtHost';
import { Air } from '../model/Air';
import { Suggest } from '../model/Feeds';
import { Tab, TabGroup } from '../model/Tab';
import { Pal, Ui } from '../model/Ui';
import { Sys } from '../native/Sys';
import { Act } from './Actions';
import { arrive, Ic, IcBtn, std } from './Kit';

/** One pill in the strip: a tab, or the name of a group in front of its tabs. */
class Pip {
  readonly tab: Tab | null;
  readonly group: TabGroup | null;

  constructor(tab: Tab | null, group: TabGroup | null) {
    this.tab = tab;
    this.group = group;
  }

  key(): string {
    return this.tab ? `t${this.tab.id}` : `g${this.group ? this.group.id : 0}`;
  }
}

/** The shape of the open tab: rounded on top, and flowing into the toolbar at its foot (ChromeTabDrawable). */
function tabShape(w: number, h: number): string {
  const f = vp2px(15);
  const x = vp2px(w);
  const y = vp2px(h);
  return `M0 ${y} Q${f} ${y} ${f} ${y - f} L${f} ${f} Q${f} 0 ${2 * f} 0 L${x - 2 * f} 0 Q${x - f} 0 ${x - f} ${f} L${x - f} ${y - f} Q${x - f} ${y} ${x} ${y} Z`;
}

@Component
export struct Strip {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 600;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  /** A group's tabs sit together, right after the group's coloured name. */
  private pips(): Pip[] {
    const b = Air.browser;
    const l: Pip[] = [];
    const all = b.modeTabs();
    const done = new Set<number>();
    all.forEach((t: Tab) => {
      const g = b.groupOf(t);
      if (!g) {
        l.push(new Pip(t, null));
      } else if (!done.has(g.id)) {
        done.add(g.id);
        l.push(new Pip(null, g));
        all.forEach((x: Tab) => {
          if (x.group === g.id && (!g.collapsed || x.id === b.activeId)) {
            l.push(new Pip(x, null));
          }
        });
      }
    });
    return l;
  }

  /** Tabs share the room: wide when there are few, narrower as they fill the strip. */
  private room(): number {
    return this.r(this.wide - 104 - Air.browser.groups.length * 70);
  }

  private tabWide(): number {
    return Math.floor(Math.min(320, Math.max(150, this.room() / Math.max(1, this.r(Air.browser.modeTabs().length)))));
  }

  @Builder
  chip(g: TabGroup) {
    Text(this.r(Act.groupLabel(g)))
      .fontSize(13)
      .fontWeight(FontWeight.Bold)
      .fontColor('#1F1F23')
      .backgroundColor(this.r(g.color))
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .constraintSize({ maxWidth: 150 })
      .height(26)
      .padding({ left: 11, right: 11 })
      .borderRadius(13)
      .opacity(this.r(g.collapsed) ? 0.7 : 1)
      .margin({ left: 4, right: 2, bottom: 7 })
      .onClick(() => {
        g.collapsed = !g.collapsed;
        Ui.bump();
      })
      .gesture(LongPressGesture().onAction(() => Act.editGroup(g)))
  }

  private open(t: Tab): boolean {
    return this.r(t.id === Air.browser.activeId);
  }

  @Builder
  pill(t: Tab) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.open(t)) {
        Path().width(this.tabWide()).height(40).commands(tabShape(this.tabWide(), 40)).fill(this.pal.white).strokeWidth(0)
      } else {
        Row().width(1).height(16).backgroundColor(this.pal.line).position({ x: this.tabWide() - 1, y: 12 })
      }
      if (this.r(Air.browser.groupOf(t))) {
        Row().height(3).width(this.open(t) ? this.tabWide() - 24 : '100%').backgroundColor(this.r(Air.browser.groupOf(t)?.color ?? ''))
          .position({ x: this.open(t) ? 12 : 0, y: this.open(t) ? 0 : 37 })
      }
      Row() {
        Stack() {
          if (this.r(t.isPrivate)) {
            Ic({ src: $r('app.media.ic_eye_off'), sz: 16 })
          } else if (this.r(!t.home && t.icon)) {
            Image(this.r(t.icon)).width(18).height(18).objectFit(ImageFit.Contain)
          } else {
            Image($r('app.media.ic_logo')).width(18).height(18)
          }
        }.width(20).height(20)

        Text(this.r(t.label())).fontSize(13).fontColor(this.open(t) ? this.pal.ink : this.pal.muted).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).margin({ left: 8, right: 4 })
        if (this.r(t.audible || t.muted)) {
          IcBtn({
            src: this.r(t.muted) ? $r('app.media.ic_volume_off') : $r('app.media.ic_volume'), label: this.r(t.muted) ? 'Unmute tab' : 'Mute tab', sz: 28, tall: 30,
            icon: 16, act: () => Air.browser.mute(t, !t.muted)
          })
        }
        IcBtn({ src: $r('app.media.ic_close'), label: 'Close tab', sz: 30, icon: 14, act: () => Air.browser.close(t) })
      }.width('100%').height(40).padding({ left: 24, right: 22 })
    }
    .width(this.tabWide())
    .height(40)
    .animation({ duration: 260, curve: std() })
    .transition(TransitionEffect.OPACITY.animation({ duration: 260, curve: std() }).combine(TransitionEffect.scale({ x: 0.72, y: 1 })))
    .onClick(() => Air.browser.select(t))
    .gesture(LongPressGesture().onAction(() => Act.groupMenu(t)))
  }

  build() {
    Row() {
      Scroll() {
        Row() {
          ForEach(this.r(this.pips()), (p: Pip) => {
            if (p.group) {
              this.chip(p.group)
            }
            if (p.tab) {
              this.pill(p.tab)
            }
          }, (p: Pip) => p.key())
        }.alignItems(VerticalAlign.Bottom).height(40)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .constraintSize({ maxWidth: this.room() })
      .margin({ left: 8 })

      IcBtn({ src: $r('app.media.ic_plus'), label: 'New tab', sz: 36, icon: 20, act: () => {
        Air.browser.newTab('', Air.browser.privateMode);
      } }).margin({ left: 4, bottom: 2 })
      Blank()
      if (this.r(Air.browser.privateMode)) {
        IcBtn({ src: $r('app.media.ic_eye_off'), label: 'Leave InPrivate', sz: 40, tall: 36, icon: 20, round: 18, fill: this.pal.mint, tint: this.pal.link,
          act: () => Act.privateMode(false) })
      }
    }.width('100%').height(46).padding({ left: 8, right: 8, top: 6 }).backgroundColor(this.pal.strip)
  }
}

@Component
export struct Toolbar {
  @StorageProp('rev') @Watch('changed') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @State text: string = '';
  @State spin: number = 0;
  @State focused: boolean = false;
  private box: TextInputController = new TextInputController();

  aboutToAppear(): void {
    this.changed();
  }

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private t(): Tab | undefined {
    return this.r(Air.browser.active());
  }

  private changed(): void {
    if (!this.focused) {
      const t = Air.browser.active();
      const shown = !t || t.home ? '' : display(t.url);
      if (shown !== this.text) {
        this.text = shown;
      }
      if (Ui.editing) {
        focusControl.requestFocus('address');
      }
    } else if (!Ui.editing) {
      focusControl.requestFocus('rest');
    }
  }

  private isWeb(): boolean {
    const t = this.t();
    return !!t && !t.home && isWeb(t.url);
  }

  private shielded(): boolean {
    const t = this.t();
    return this.r(!t || (Air.prefs.adBlock && Air.sites.ads(hostOf(t.url))));
  }

  private badge(): string {
    const t = this.t();
    const n = t && this.isWeb() ? t.blocked + Air.ext.host.enabledExts().reduce((s: number, x: Ext): number => {
      const v = x.blocked.get(t.id);
      return s + (v ? v : 0);
    }, 0) : 0;
    return n > 99 ? '99+' : n > 0 ? String(n) : '';
  }

  build() {
    Column() {
      Row() {
        if (this.wide >= 600) {
          IcBtn({ src: $r('app.media.ic_home'), sz: 38, tall: 40, icon: 25, label: 'Home', on: !this.t()?.home, act: () => {
            const t = Air.browser.active();
            if (t) {
              Air.browser.goHome(t);
            }
          } })
          IcBtn({ src: $r('app.media.ic_back'), sz: 38, tall: 40, icon: 25, label: 'Back', on: !!this.t()?.canBack, act: () => {
            const t = Air.browser.active();
            if (t && Air.browser.canGoBack(t)) {
              Air.browser.back(t);
            }
          } })
          IcBtn({ src: $r('app.media.ic_forward'), sz: 38, tall: 40, icon: 25, label: 'Forward', on: !!this.t()?.canForward, act: () => {
            const t = Air.browser.active();
            if (t && Air.browser.canGoForward(t)) {
              Air.browser.forward(t);
            }
          } })
          IcBtn({ src: this.t()?.loading ? $r('app.media.ic_stop') : $r('app.media.ic_reload'), label: this.t()?.loading ? 'Stop' : 'Reload', sz: 38,
            tall: 40, icon: 25, act: () => {
            const t = Air.browser.active();
            if (t) {
              Air.browser.reload(t);
              this.spin += 360;
            }
          } }).rotate({ angle: this.spin }).animation({ duration: 600, curve: Curve.EaseOut })
        }
        Row() {
          Stack({ alignContent: Alignment.TopStart }) {
            Button({ type: ButtonType.Circle }) {
              if (this.isWeb() && this.t()?.icon && !this.r(Air.browser.privateMode)) {
                Image(this.t()?.icon).width(22).height(22).objectFit(ImageFit.Contain).borderRadius(4)
              } else {
                Ic({ src: $r('app.media.ic_gear'), sz: 22 })
              }
            }.width(36).height(36).backgroundColor(this.r(Ui.site) ? this.pal.shade : '#00000000').opacity(this.isWeb() ? (this.shielded() ? 1 : 0.45) : 0.4)
            .accessibilityText('Site settings and permissions')
            .onClick(() => {
              if (this.isWeb()) {
                const open = Ui.site === '';
                Ui.closeLayers();
                Ui.site = open ? 'main' : '';
              } else {
                Sys.toast('Open a website to see its status');
              }
            })

            if (this.badge()) {
              Text(this.badge()).fontSize(9).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').backgroundColor('#2D7FE8').borderRadius(8)
                .padding({ left: 4, right: 4 }).height(14).constraintSize({ minWidth: 14 }).textAlign(TextAlign.Center).hitTestBehavior(HitTestMode.None)
                .position({ x: 22, y: 19 })
            }
          }.width(36).height(36).margin({ left: 2 })

          TextInput({ text: this.text, placeholder: 'Search or URL', controller: this.box })
            .id('address')
            .layoutWeight(1)
            .height(38)
            .fontSize(14.5)
            .fontColor(this.pal.ink)
            .placeholderColor(this.pal.hint)
            .backgroundColor(Color.Transparent)
            .padding({ left: 4, right: 4, top: 0, bottom: 0 })
            .enterKeyType(EnterKeyType.Go)
            .maxLines(1)
            .onChange((v: string) => {
              if (this.focused && v !== this.text) {
                this.text = v;
                Suggest.typed = v;
                Suggest.ask(v);
                Ui.bump();
              }
            })
            .onFocus(() => {
              this.focused = true;
              const t = Air.browser.active();
              this.text = t && !t.home ? t.url : '';
              Suggest.typed = '';
              Ui.menu = false;
              Ui.site = '';
              Ui.editing = true;
              Ui.bump();
              setTimeout(() => this.box.setTextSelection(0, this.text.length), 60);
            })
            .onBlur(() => {
              this.focused = false;
              Suggest.typed = '';
              // A tap on a suggestion comes right after the field lets go.
              setTimeout(() => {
                if (!this.focused) {
                  Ui.editing = false;
                  Ui.bump();
                }
              }, 200);
            })
            .onSubmit(() => {
              const v = this.text;
              focusControl.requestFocus('rest');
              Act.submit(v);
            })

          if (this.isWeb() && this.wide >= 600) {
            IcBtn({ src: $r('app.media.ic_zoom'), label: 'Zoom', sz: 36, icon: 20, act: () => {
              const open = !Ui.zooming;
              Ui.closeLayers();
              Ui.zooming = open;
            } }).opacity(this.r(Air.prefs.zoom) === 100 ? 0.7 : 1)
            if (this.r(this.t()?.isApp)) {
              IcBtn({ src: $r('app.media.ic_install'), label: 'Install app', sz: 36, icon: 20, act: () => Act.addToHome() })
            }
          }
          IcBtn({ src: this.r(Air.browser.isBookmarked(this.t()?.url ?? '')) ? $r('app.media.ic_bookmark_fill') : $r('app.media.ic_bookmark'),
            label: 'Bookmark page', sz: 36, icon: 20, act: () => Act.bookmark() })
            .opacity(this.isWeb() ? 1 : 0.4).margin({ right: 2 })
        }
        .layoutWeight(1)
        .height(40)
        .margin({ left: 2, right: 6 })
        .borderRadius(20)
        .border({ width: this.focused ? 2 : 1, color: this.focused ? this.pal.link : this.pal.line })
        .backgroundColor(this.pal.field)

        Button({ type: ButtonType.Normal }) {
          Text(this.r(String(Air.browser.modeTabs().length))).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
        }.width(24).height(24).border({ width: 2, color: this.pal.ink, radius: 6 }).backgroundColor(Color.Transparent).margin({ left: 8, right: 10 })
        .responseRegion({ x: -8, y: -8, width: 40, height: 40 })
        .accessibilityText('Tabs')
        .onClick(async () => {
          const t = Air.browser.active();
          if (t) {
            await Air.browser.snap(t);
          }
          Ui.closeLayers();
          Ui.overview = true;
        })

        IcBtn({ src: $r('app.media.ic_tune'), label: 'Settings menu', sz: 38, tall: 40, icon: 24, act: () => {
          const open = !Ui.menu;
          Ui.closeLayers();
          Ui.menu = open;
        } })
      }.width('100%').height(this.wide >= 600 ? 52 : 56).padding({ left: 6, right: 6 })
    }.width('100%').backgroundColor(this.pal.toolbar)
  }
}

/** How far the page has got. Its room is always there, so nothing jumps. */
@Component
export struct LoadBar {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  private t(): Tab | undefined {
    return this.rev >= 0 ? Air.browser.active() : undefined;
  }

  build() {
    Column() {
      Row().height(3).alignSelf(ItemAlign.Start).backgroundColor(Pal.SKY)
        .width(this.t()?.loading && !this.t()?.home ? `${Math.max(6, this.t()?.progress ?? 0)}%` : '0%')
        .opacity(this.t()?.loading && !this.t()?.home ? 1 : 0)
        .animation({ duration: 120 })
    }.width('100%').height(3).alignItems(HorizontalAlign.Start).backgroundColor(this.pal.toolbar)
  }
}

@Component
export struct BookmarkBar {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  build() {
    Scroll() {
      Row({ space: 4 }) {
        ForEach(this.r(Air.browser.bookmarks.slice(0, 60)), (b: Saved) => {
          Row({ space: 7 }) {
            Text(trimWww(hostOf(b.url)).substring(0, 1).toUpperCase()).fontSize(10).fontColor(this.pal.ink).width(18).height(18).borderRadius(9)
              .textAlign(TextAlign.Center).backgroundColor(this.pal.shade)
            Text(b.title ? b.title : trimWww(hostOf(b.url))).fontSize(13).fontColor(this.pal.ink).maxLines(1).constraintSize({ maxWidth: 150 })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.height(30).padding({ left: 10, right: 12 }).borderRadius(16)
          .onClick(() => open(b.url))
          .gesture(LongPressGesture().onAction(() => Act.removeBookmark(b.title, b.url)))
        }, (b: Saved) => b.url + '\n' + b.title)
        if (this.r(Air.browser.bookmarks.length) === 0) {
          Text('Bookmarks you save show up here').fontSize(13).fontColor(this.pal.muted).padding({ left: 10, right: 10 })
        }
        Row({ space: 6 }) {
          Ic({ src: $r('app.media.ic_bookmark'), sz: 16 })
          Text('All bookmarks').fontSize(13).fontColor(this.pal.ink)
        }.height(30).padding({ left: 10, right: 12 }).margin({ left: 6 }).borderRadius(16).onClick(() => Ui.open('bookmarks'))
      }.height(38).padding({ left: 8, right: 8 })
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').height(38).align(Alignment.Start).backgroundColor(this.pal.toolbar)
  }
}

/** A saved page: into the start page if that is what is open, otherwise a tab of its own. */
export function openSaved(url: string): void {
  const t = Air.browser.active();
  Ui.overview = false;
  if (t && t.home) {
    open(url);
  } else {
    Ui.closeLayers();
    Ui.page = '';
    Air.browser.newTab(url, false);
  }
}

export function open(url: string): void {
  const t = Air.browser.active();
  Ui.closeLayers();
  Ui.page = '';
  if (t) {
    Air.browser.load(t, url);
  }
  Ui.bump();
}

@Component
export struct FindBar {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  aboutToAppear(): void {
    setTimeout(() => focusControl.requestFocus('find'), 60);
  }

  @Builder
  word(sign: string, label: string, run: () => void) {
    Text(sign).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width(40).height(40).textAlign(TextAlign.Center).accessibilityText(label)
      .onClick(() => run())
  }

  private step(on: boolean): void {
    const t = Air.browser.active();
    if (t && t.attached) {
      t.controller.searchNext(on);
    }
  }

  build() {
    Row() {
      TextInput({ placeholder: 'Find in page' }).id('find').layoutWeight(1).height(42).fontSize(15).fontColor(this.pal.ink).placeholderColor(this.pal.hint).placeholderFont({ size: 15 })
        .backgroundColor(Color.Transparent).padding({ left: 0, right: 4 }).enterKeyType(EnterKeyType.Next)
        .onChange((v: string) => {
          const t = Air.browser.active();
          if (t && t.attached) {
            if (v) {
              t.controller.searchAllAsync(v);
            } else {
              t.controller.clearMatches();
              Ui.findCount = '';
              Ui.bump();
            }
          }
        })
        .onSubmit(() => this.step(true))
      Text(this.rev >= 0 ? Ui.findCount : '').fontSize(13).fontColor(this.pal.muted).margin({ right: 4 })
      this.word('‹', 'Previous', () => this.step(false))
      this.word('›', 'Next', () => this.step(true))
      this.word('✕', 'Close', () => Act.endFind())
    }.width('100%').height(46).padding({ left: 14, right: 4 }).borderRadius(23).backgroundColor(this.pal.white)
    .shadow({ radius: 12, color: '#33000000', offsetY: 3 })
  }
}

@Component
export struct ZoomBar {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  @Builder
  step(label: string, by: number) {
    Button({ type: ButtonType.Normal }) {
      Text(label).fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
    }.width(40).height(40).borderRadius(18).backgroundColor(this.pal.soft).onClick(() => Air.browser.setZoom(Air.prefs.zoom + by))
  }

  build() {
    Row() {
      this.step('−', -10)
      Text(`${this.rev >= 0 ? Air.prefs.zoom : 0}%`).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width(60).textAlign(TextAlign.Center)
      this.step('+', 10)
      Text('Reset').fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.pal.link).padding({ left: 12, right: 8, top: 8, bottom: 8 })
        .onClick(() => Air.browser.setZoom(100))
    }.padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(16).backgroundColor(this.pal.white)
    .shadow({ radius: 16, color: '#40000000', offsetY: 4 })
  }
}

class Hint {
  readonly icon: Resource;
  readonly title: string;
  readonly sub: string;
  readonly run: () => void;

  constructor(icon: Resource, title: string, sub: string, run: () => void) {
    this.icon = icon;
    this.title = title;
    this.sub = sub;
    this.run = run;
  }
}

/** What fits what is being typed: search, open tabs, bookmarks, history and the search engine's own words. */
function hints(typed: string): Hint[] {
  const q = typed.trim();
  const l: Hint[] = [];
  if (!q) {
    return l;
  }
  const b = Air.browser;
  const p = Air.prefs;
  const low = q.toLowerCase();
  const t = b.active();
  const address = !q.includes(' ') && (q.includes('.') || /^(https?:|localhost)/i.test(q));
  if (address) {
    l.push(new Hint($r('app.media.ic_globe'), q, 'Go to this address', () => Act.submit(q)));
  } else {
    l.push(new Hint($r('app.media.ic_search'), q, 'Search with ' + engineName(p.searchEngine, p.customEngine), () => Act.submit(q)));
    l.push(new Hint($r('app.media.ic_sparkle'), q, 'Ask Perplexity', () => Act.submit(Act.perplexity(q))));
    l.push(new Hint($r('app.media.ic_globe'), q, 'Open Wikipedia page',
      () => Act.submit(`https://en.wikipedia.org/wiki/Special:Search?search=${encode(q)}&go=Go`)));
  }
  b.modeTabs().filter((x: Tab) => x !== t && !x.home && (x.label() + ' ' + x.url).toLowerCase().includes(low)).slice(0, 3).forEach((x: Tab) => {
    l.push(new Hint($r('app.media.ic_swap'), x.label(), 'Switch to this tab  ·  ' + display(x.url), () => {
      b.select(x);
      // The empty tab the address was typed into has done its work.
      if (t && t.home) {
        b.close(t);
      }
    }));
  });
  if (!t || !t.isPrivate) {
    const seen = new Set<string>();
    const add = (list: Saved[], icon: Resource, label: string): void => {
      for (const s of list) {
        if (seen.size >= 4) {
          return;
        }
        if (!seen.has(s.url) && (s.title + ' ' + s.url).toLowerCase().includes(low)) {
          seen.add(s.url);
          l.push(new Hint(icon, s.title ? s.title : display(s.url), label + '  ·  ' + display(s.url), () => Act.submit(s.url)));
        }
      }
    };
    add(b.bookmarks, $r('app.media.ic_star'), 'Bookmark');
    add(b.history, $r('app.media.ic_history'), 'History');
    Suggest.words.filter((w: string) => w.toLowerCase() !== low).slice(0, 5).forEach((w: string) => {
      l.push(new Hint($r('app.media.ic_search'), w, '', () => Act.submit(w)));
    });
  }
  return l;
}

@Component
export struct Hints {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  private list(): Hint[] {
    return this.rev >= 0 ? hints(Suggest.typed) : [];
  }

  build() {
    Column() {
      if (this.list().length > 0) {
        Scroll() {
          Column() {
            ForEach(this.list(), (h: Hint) => {
              Row({ space: 16 }) {
                Ic({ src: h.icon, sz: 20 })
                Column({ space: 2 }) {
                  Text(h.title).fontSize(15.5).fontColor(this.pal.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (h.sub) {
                    Text(h.sub).fontSize(12.5).fontColor(this.pal.muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%').constraintSize({ minHeight: 54 }).padding({ left: 16, right: 14, top: 6, bottom: 6 }).onClick(() => {
                focusControl.requestFocus('rest');
                h.run();
                Ui.closeLayers();
              })
            }, (h: Hint, i: number) => i + h.title + h.sub)
          }
        }.scrollBar(BarState.Off).constraintSize({ maxHeight: '100%' }).borderRadius(16).backgroundColor(this.pal.white)
        .shadow({ radius: 16, color: '#40000000', offsetY: 4 }).transition(arrive(0, -6, 0.98, 160))
      }
    }.width('100%').height('100%').padding({ left: 8, right: 8, top: 8, bottom: 8 }).hitTestBehavior(HitTestMode.Transparent)
  }
}
