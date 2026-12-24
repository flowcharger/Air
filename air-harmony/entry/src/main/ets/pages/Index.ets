// The one screen. Pages at the bottom, then the start page, then everything that opens over them (MainActivity.buildUi).
import { Air } from '../model/Air';
import { ExtView } from '../model/Extensions';
import { Sponsors } from '../model/Feeds';
import { Island } from '../model/Island';
import { Tab } from '../model/Tab';
import { Ask, Bar, Drop, Pal, Sheet, SiteAsk, Ui } from '../model/Ui';
import { ExtWeb, TabWeb } from '../web/TabWeb';
import { Act } from '../views/Actions';
import { BookmarkBar, FindBar, Hints, LoadBar, Strip, Toolbar, ZoomBar } from '../views/Chrome';
import { DownloadsPage } from '../views/DownloadsView';
import { ExtensionsPage, ListingBox } from '../views/ExtensionsView';
import { Home } from '../views/Home';
import { IslandPill } from '../views/IslandView';
import { arrive, IcBtn, std } from '../views/Kit';
import { AskBox, askLanguage, BarBox, DropBox, ExtensionBox, FirstRun, GroupBox, LoginBox, PopupBox, SheetBox, SiteAskBox, StoreBar, TranslateBox } from '../views/Layers';
import { LibraryPage } from '../views/Library';
import { MainMenu, SitePanel } from '../views/Menu';
import { SettingsPage } from '../views/Settings';
import { TabGrid } from '../views/TabGrid';

@Entry
@Component
struct Index {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('top') top: number = 0;
  @StorageProp('bottom') bottom: number = 0;
  @StorageProp('width') wide: number = 360;
  @StorageProp('toast') toast: string = '';
  @StorageProp('toastTurn') @Watch('said') toastTurn: number = 0;
  @State saying: boolean = false;
  private toastTimer: number = -1;

  aboutToAppear(): void {
    Ui.theme(Air.prefs.theme);
    Sponsors.pick();
    if (!Air.prefs.language) {
      askLanguage(true);
    }
  }

  onBackPress(): boolean {
    return Act.back();
  }

  private said(): void {
    clearTimeout(this.toastTimer);
    this.saying = this.toast !== '';
    this.toastTimer = setTimeout(() => {
      this.saying = false;
    }, 2000);
  }

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private active(): Tab | undefined {
    return this.r(Air.browser.active());
  }

  private live(): Tab[] {
    return this.r(Air.browser.tabs.filter((t: Tab) => t.live));
  }

  private bar(): boolean {
    return this.r(!Ui.full);
  }

  private store(): string {
    const t = this.active();
    return this.r(t && !t.home && !t.isPrivate && !Ui.full ? Air.ext.storePage(t.url) : '');
  }

  private siteAsk(): SiteAsk[] {
    return this.r(Ui.siteAsks.filter((a: SiteAsk) => a.tab === Air.browser.activeId).slice(0, 1));
  }

  /** Where the site button ends, from the top of the screen. */
  private gear(): number {
    return this.top + (this.wide >= 600 ? 90 : 46);
  }

  private pageTitle(): string {
    const p = this.r(Ui.page);
    return p === 'settings' ? 'Settings' : p === 'history' ? 'History' : p === 'bookmarks' ? 'Bookmarks' : p === 'recent' ? 'Recent tabs' : '';
  }

  @Builder
  shade(act: () => void, dim: string = '#99000000') {
    Column().width('100%').height('100%').backgroundColor(dim).onClick(act).transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
  }

  @Builder
  tool() {
    Column() {
      if (this.r(Ui.page) !== 'settings' || this.wide < 600) {
        Row({ space: 16 }) {
          IcBtn({ src: $r('app.media.ic_back'), label: 'Back', sz: 44, icon: 24, round: 22, fill: this.pal.soft, act: () => {
            Ui.page = '';
            Ui.bump();
          } })
          Text(this.pageTitle()).fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
        }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 8 })
      }
      Column() {
        if (this.r(Ui.page) === 'settings') {
          SettingsPage()
        } else if (this.r(Ui.page) === 'history') {
          LibraryPage({ kind: 'history' })
        } else if (this.r(Ui.page) === 'bookmarks') {
          LibraryPage({ kind: 'bookmarks' })
        } else if (this.r(Ui.page) === 'recent') {
          LibraryPage({ kind: 'recent' })
        } else if (this.r(Ui.page) === 'downloads') {
          DownloadsPage()
        } else {
          ExtensionsPage()
        }
      }.layoutWeight(1).width('100%')
    }.width('100%').height('100%').padding({ top: this.top, bottom: this.bottom }).backgroundColor(this.pal.white)
    .transition(TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({ duration: 260, curve: std() }).combine(TransitionEffect.translate({ x: 20 })),
      TransitionEffect.OPACITY.animation({ duration: 260, curve: std() }).combine(TransitionEffect.translate({ x: 24 }))))
  }

  @Builder
  pages() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Extensions' own background pages: running, and out of sight.
      ForEach(this.r(Air.ext.backgrounds), (v: ExtView) => {
        Column() {
          ExtWeb({ view: v })
        }.width(2).height(2).opacity(0.01).hitTestBehavior(HitTestMode.None)
      }, (v: ExtView) => String(v.web))

      ForEach(this.live(), (t: Tab) => {
        Column() {
          TabWeb({ tab: t })
        }.width('100%').height('100%')
        .visibility(this.r(t.id === Air.browser.activeId && !t.home) ? Visibility.Visible : Visibility.Hidden)
      }, (t: Tab) => `${t.id}:${t.generation}`)

      if (this.active()?.home) {
        Home()
      }
      if (this.r(Ui.finding)) {
        Column() {
          FindBar()
        }.width('100%').padding({ left: 8, right: 8, top: 8 })
      }
      if (this.r(Ui.bar) && this.r(Ui.bar?.tab) === this.r(Air.browser.activeId) && !this.r(Ui.editing)) {
        Column() {
          ForEach([this.r(Ui.bar) as Bar], (b: Bar) => {
            BarBox({ bar: b })
          }, (b: Bar) => String(b.id))
        }.width('100%').height('100%').justifyContent(FlexAlign.End).padding({ bottom: 10 }).hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.r(Ui.editing)) {
        // A tap on the page puts the keyboard away.
        Column().width('100%').height('100%').onClick(() => {
          focusControl.requestFocus('rest');
          Ui.closeLayers();
        })
        Hints()
      }
      if (this.r(Ui.site)) {
        this.shade(() => Ui.closeLayers(), '#66000000')
      }
    }.width('100%').layoutWeight(1).clip(true)
  }

  /** On a phone these two sit at the bottom, where the thumb is. */
  private low(kind: string): boolean {
    return (kind === 'translate' && this.wide < 600) || (kind === 'listing' && this.wide < 720);
  }

  /** Keys on a keyboard or tablet: the same ones as before. */
  @Builder
  keys() {
    ForEach(['T', 'N', 'W', 'L', 'F', 'R', 'D'], (k: string) => {
      Button().width(0).height(0).keyboardShortcut(k, [ModifierKey.CTRL], () => Act.key(k))
    }, (k: string) => k)
    Button().width(0).height(0).keyboardShortcut('N', [ModifierKey.CTRL, ModifierKey.SHIFT], () => Act.key('N', true))
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        if (this.bar()) {
          Column().width('100%').height(this.top).backgroundColor(this.wide >= 600 ? this.pal.strip : this.pal.toolbar)
          if (this.wide >= 600) {
            Strip()
          }
          Toolbar()
          if (this.r(Air.prefs.bookmarkBar)) {
            BookmarkBar()
          }
          LoadBar()
        }
        this.pages()
        if (this.store()) {
          StoreBar({ id0: this.store() })
        }
        if (this.bar()) {
          Column().width('100%').height(this.bottom).backgroundColor(this.pal.toolbar)
        }
      }.width('100%').height('100%')

      // Takes the focus when the address bar lets go of it.
      Button().id('rest').width(1).height(1).opacity(0).focusable(true).hitTestBehavior(HitTestMode.None)
      this.keys()

      ForEach(this.siteAsk(), (a: SiteAsk) => {
        Column() {
          SiteAskBox({ ask: a })
        }.position({ x: this.wide >= 600 ? 156 : 4, y: this.r(Ui.full) ? this.top + 8 : this.gear() + 6 })
      }, (a: SiteAsk) => String(a.id))
      if (this.r(Ui.zooming)) {
        Column().width('100%').height('100%').onClick(() => Ui.closeLayers())
        Column() {
          ZoomBar()
        }.width('100%').alignItems(HorizontalAlign.End).padding({ top: this.top + 98, right: 10 }).hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.r(Ui.overview)) {
        TabGrid()
      }
      if (this.r(Ui.page)) {
        this.tool()
      }
      if (this.r(Ui.menu)) {
        Column().width('100%').height('100%').onClick(() => Ui.closeLayers())
        Column() {
          MainMenu()
        }.width('100%').height('100%').alignItems(HorizontalAlign.End).padding({ top: this.top + (this.wide >= 600 ? 104 : 60), right: 8, bottom: this.bottom + 8 })
        .hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.r(Ui.site)) {
        Column().width('100%').height(this.gear() + 6).onClick(() => Ui.closeLayers())
        Column() {
          SitePanel()
        }.width('100%').height('100%').alignItems(HorizontalAlign.Start)
        .padding({ top: this.gear() + 8, left: this.wide >= 600 ? 156 : 8, bottom: this.bottom + 8 }).hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.r(Air.ext.popup)) {
        this.shade(() => Air.ext.closePopup())
        Column() {
          ForEach([this.r(Air.ext.popup) as ExtView], (v: ExtView) => {
            PopupBox({ view: v })
          }, (v: ExtView) => String(v.web))
        }.width('100%').height('100%').padding({ top: this.top + 60 }).hitTestBehavior(HitTestMode.Transparent)
      }
      ForEach(this.r(Ui.asks.slice(-1)), (a: Ask) => {
        if (a.kind === 'language') {
          FirstRun({ ask: a })
        } else {
          Stack({ alignContent: this.low(a.kind) ? Alignment.Bottom : Alignment.Center }) {
            this.shade(() => {
              if (!a.must) {
                Ui.answer(a, 0);
              }
            }, a.kind === 'translate' || a.kind === 'listing' ? '#73000000' : a.kind === 'extension' ? '#80000000' : '#99000000')
            if (a.kind === 'extension') {
              ExtensionBox({ ask: a })
            } else if (a.kind === 'group') {
              GroupBox({ ask: a })
            } else if (a.kind === 'login') {
              LoginBox({ ask: a })
            } else if (a.kind === 'translate') {
              Column() {
                TranslateBox({ ask: a })
              }.padding({ bottom: this.low(a.kind) ? 14 + this.bottom : 0 })
            } else if (a.kind === 'listing') {
              Column() {
                ListingBox({ ask: a })
              }.padding({ bottom: this.low(a.kind) ? 14 + this.bottom : 0 })
            } else {
              AskBox({ ask: a })
            }
          }.width('100%').height('100%')
        }
      }, (a: Ask) => String(a.id))
      if (this.r(Ui.sheet)) {
        Stack() {
          this.shade(() => {
            Ui.sheet = null;
            Ui.bump();
          })
          ForEach([this.r(Ui.sheet) as Sheet], (s: Sheet) => {
            SheetBox({ sheet: s })
          }, (s: Sheet) => String(s.id))
        }.width('100%').height('100%')
      }
      if (this.r(Ui.drop)) {
        Column().width('100%').height('100%').onClick(() => {
          Ui.drop = null;
          Ui.bump();
        })
        DropBox({ drop: this.r(Ui.drop) as Drop })
      }
      if (this.saying) {
        Column() {
          Text(this.toast).fontSize(14).fontColor(this.pal.ink).textAlign(TextAlign.Center).padding({ left: 18, right: 18, top: 11, bottom: 11 })
            .borderRadius(30).backgroundColor(this.pal.dark ? '#E6262B29' : '#E6FFFFFF')
            .border({ width: 1, color: this.pal.dark ? '#33FFFFFF' : '#CCFFFFFF' }).shadow({ radius: 16, color: '#40000000', offsetY: 4 })
        }.width('100%').height('100%').justifyContent(FlexAlign.End).padding({ left: 16, right: 16, bottom: 22 + this.bottom })
        .hitTestBehavior(HitTestMode.None).transition(arrive(0, 8, 1, 180))
      }
      if (this.r(Air.prefs.island && !Ui.full)) {
        Column() {
          IslandPill()
        }.width(this.r(Island.spot.x) * 2).alignItems(HorizontalAlign.Center).padding({ top: this.r(Island.spot.y) }).hitTestBehavior(HitTestMode.Transparent)
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }).combine(TransitionEffect.scale({ x: 0.6, y: 0.6 })))
      }
    }.width('100%').height('100%').backgroundColor(this.pal.bg)
  }
}
