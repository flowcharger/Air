// Extensions: what is built in, what you added, and where to get more (ExtensionsPage.kt), plus the Chrome Web Store.
import { Ext } from '../ext/ExtHost';
import { Air } from '../model/Air';
import { EXPLORE_PAGE, Found, Meta } from '../model/Extensions';
import { Ask, Field, MenuEntry, Pal, Ui } from '../model/Ui';
import { Sys } from '../native/Sys';
import { arrive, Ic, IcBtn, Pill, Segment, Sw } from './Kit';
import { SearchBox } from './Library';

const STORE = 'https://chromewebstore.google.com/category/extensions';

const SORTS: string[] = ['Popular', 'Recommended', 'Top rated', 'New'];

function short(n: number): string {
  return n >= 1000000 ? (n / 1000000).toFixed(1) + 'M' : n >= 1000 ? Math.floor(n / 1000) + 'K' : String(n);
}

function stats(f: Found): string {
  return (f.rating > 0 ? `★ ${f.rating.toFixed(1)} (${short(f.votes)})  ·  ` : '') + short(f.users) + ' users';
}

/** Asked-for abilities that ArkWeb or HarmonyOS has no way to give. */
function limits(x: Ext): string[] {
  const l: string[] = [];
  const has = (p: string): boolean => x.manifest.permissions.includes(p) || x.manifest.optional.includes(p);
  if (has('nativeMessaging')) {
    l.push('It wants to talk to a program on a computer. That program doesn\'t exist on HarmonyOS.');
  }
  if (has('webRequestBlocking')) {
    l.push('It decides about each request while it is being made. ArkWeb doesn\'t wait for that, so Air remembers its answer and applies it from the next time on.');
  }
  if (has('proxy') || has('privacy')) {
    l.push('It wants to change network or privacy settings. ArkWeb has no such settings for apps.');
  }
  if (has('identity')) {
    l.push('Signing in through the browser\'s own account isn\'t possible.');
  }
  if (has('debugger') || has('devtools')) {
    l.push('Developer tools aren\'t available to extensions.');
  }
  return l;
}

/** "Add", "Adding..." or "✓ Installed". */
@Component
struct AddPill {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @Prop found: Found;
  sheet: boolean = false;
  act: () => void = () => {};

  private have(): boolean {
    return this.rev >= 0 && Air.ext.has(this.found);
  }

  private busy(): boolean {
    return this.rev >= 0 && Air.ext.adding === this.found.id;
  }

  build() {
    Text(this.have() ? '✓ Installed' : this.busy() ? 'Adding...' : this.sheet ? 'Add to Air' : 'Add').fontSize(14).fontWeight(FontWeight.Bold)
      .fontColor(this.have() || this.busy() ? this.pal.muted : this.pal.onInk).padding({ left: 18, right: 18, top: 9, bottom: 9 }).borderRadius(20)
      .backgroundColor(this.have() || this.busy() ? this.pal.shade : this.pal.link).onClick(() => {
        if (!this.have() && !this.busy()) {
          this.act();
        }
      })
  }
}

/** One extension from the catalogue, up close. */
@Component
export struct ListingBox {
  ask: Ask = new Ask('');
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;

  private item(): Found {
    return this.ask.about as Found;
  }

  build() {
    Column() {
      Row({ space: 16 }) {
        Image(this.item().icon).objectFit(ImageFit.Contain).alt($r('app.media.ic_extension')).width(68).height(68).padding(8).borderRadius(18)
          .backgroundColor(this.pal.shade)
        Column({ space: 2 }) {
          Text(this.item().name).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.item().author) {
            Text('by ' + this.item().author).fontSize(13).fontColor(this.pal.muted)
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%')

      Text(stats(this.item())).fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.pal.link).width('100%').margin({ top: 14 })
      Scroll() {
        Text(this.item().summary ? this.item().summary : 'No description.').fontSize(14.5).fontColor(this.pal.ink).width('100%')
      }.scrollBar(BarState.Off).flexShrink(1).margin({ top: 10 })
      Text('Extensions can see the pages you visit. You\'ll see what this one asks for before it\'s added.').fontSize(12).fontColor(this.pal.muted)
        .width('100%').margin({ top: 12 })
      Row({ space: 6 }) {
        Blank()
        if (this.item().page.startsWith('https://')) {
          Text('View on Mozilla').fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.pal.link).padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .onClick(() => {
              Ui.answer(this.ask, 0);
              Ui.page = '';
              Air.browser.newTab(this.item().page, false);
            })
        }
        AddPill({ found: this.item(), sheet: true, act: () => {
          Ui.answer(this.ask, 1);
          Air.ext.addFound(this.item());
        } })
      }.width('100%').margin({ top: 16 })
    }.width(this.wide >= 720 ? 460 : this.wide * 0.92).constraintSize({ maxHeight: this.high * 0.8 })
    .padding({ left: 22, right: 22, top: 22, bottom: 18 }).borderRadius(28).backgroundColor(this.pal.white).transition(arrive(0, 24, 0.97, 240))
  }
}

@Component
export struct ExtensionsPage {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @State part: number = 0;
  @State sort: number = 1;
  @State query: string = '';
  @State found: Found[] = [];
  @State status: string = '';
  @State more: boolean = false;
  @State waiting: boolean = false;
  private at: number = 1;
  private turn: number = 0;
  private timer: number = -1;
  private spot: Area | null = null;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private side(): number {
    return this.wide >= 600 ? 28 : 16;
  }

  private ext(m: Meta): Ext | undefined {
    return Air.ext.host.exts.get(m.id);
  }

  private async look(page: number): Promise<void> {
    const mine = ++this.turn;
    this.at = page;
    this.waiting = page > 1;
    if (page === 1) {
      this.found = [];
      this.more = false;
      this.status = 'Loading...';
    }
    try {
      const l = await Air.ext.explore(this.query, this.sort, page);
      if (mine === this.turn) {
        const old = page === 1 ? [] : this.found;
        this.found = old.concat(l.filter((f: Found) => !old.some((x: Found) => x.id === f.id)));
        this.more = l.length >= EXPLORE_PAGE;
        this.status = this.found.length > 0 ? '' : 'No extensions found.';
      }
    } catch (e) {
      if (mine === this.turn) {
        this.status = 'Couldn\'t reach the add-ons site. Check your connection.';
        this.more = false;
      }
    }
    if (mine === this.turn) {
      this.waiting = false;
    }
  }

  private fromLink(): void {
    const a = new Ask('Add from a link');
    a.message = 'Paste a Chrome Web Store page, an extension\'s 32-letter number, or a link to a .crx, .xpi or .zip file. There is no size limit.';
    a.fields = [new Field('Link or number')];
    a.ok = 'Add';
    a.done = (v: number) => {
      const u = a.fields[0].value.trim();
      if (v !== 1 || !u) {
        return;
      }
      if (/^https:\/\//i.test(u) && !Air.ext.storePage(u)) {
        Air.ext.addFromUrl(u);
      } else {
        Air.ext.addFromStore(u);
      }
    };
    Ui.ask(a);
  }

  private store(): void {
    Ui.page = '';
    Air.browser.newTab(STORE, false);
  }

  private adding(): void {
    if (this.spot) {
      Ui.hang(this.spot, [new MenuEntry('Chrome Web Store', () => this.store()), new MenuEntry('From a link', () => this.fromLink()),
        new MenuEntry('From a file', () => {
          Air.ext.addFromFile();
        })], 0);
    }
  }

  /** What a tap on an added one offers, besides the switch and the bin. */
  private details(m: Meta): void {
    const x = this.ext(m);
    const l: MenuEntry[] = [];
    if (x && m.enabled && x.manifest.options) {
      l.push(new MenuEntry('Its settings', () => {
        Ui.page = '';
        Air.ext.openOptions(x);
      }));
    }
    l.push(new MenuEntry('Check for an update', () => {
      Air.ext.update(m.id);
    }));
    if (x && limits(x).length > 0) {
      l.push(new MenuEntry('What may not work', () => Ui.tell(x.name, limits(x).join('\n\n'))));
    }
    Ui.show(x ? x.name : m.id, l);
  }

  private count(m: Meta): string {
    const x = this.ext(m);
    const n = x ? Air.ext.host.badgeFor(x, Air.browser.activeId) : '';
    return n ? `Open · ${n}` : 'Open';
  }

  @Builder
  caps(text: string) {
    Text(text.toUpperCase()).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).letterSpacing(1).width('100%')
      .padding({ left: 4, right: 4, top: 10, bottom: 10 })
  }

  @Builder
  builtIn(icon: Resource, name: string, about: string, on: boolean, c1: string, c2: string, flip: (on: boolean) => void) {
    Row() {
      Stack() {
        Ic({ src: icon, sz: 24, tint: '#FFFFFF' })
      }.width(50).height(50).borderRadius(15).linearGradient({ angle: 135, colors: [[c1, 0], [c2, 1]] }).margin({ right: 14 })

      Column() {
        Row({ space: 8 }) {
          Text(name).fontSize(16.5).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
          Text('BUILT IN').fontSize(10).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(8).backgroundColor(this.pal.shade)
        }
        Text(about).fontSize(12.5).fontColor(this.pal.muted).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 3 })
        Text(on ? 'On' : 'Off').fontSize(12).fontWeight(FontWeight.Bold).fontColor(on ? this.pal.link : this.pal.muted).margin({ top: 5 })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      Row() {
        Sw({ on: on })
      }.margin({ left: 8 }).accessibilityText(name + (on ? ', on' : ', off')).onClick(() => flip(!on))
    }.width('100%').padding(16).borderRadius(22).backgroundColor(this.pal.soft)
  }

  /** One column on phones, two on tablets. */
  private cell(): string {
    return this.wide >= 720 ? '50%' : '100%';
  }

  private gap(i: number): Padding {
    return this.wide < 720 ? { bottom: 10 } : i % 2 === 0 ? { right: 5, bottom: 10 } : { left: 5, bottom: 10 };
  }

  @Builder
  added(m: Meta) {
    Row() {
      Stack() {
        if (this.r(Air.ext.icon(m.id))) {
          Image(this.r(Air.ext.icon(m.id))).width(38).height(38).objectFit(ImageFit.Contain)
        } else {
          Ic({ src: $r('app.media.ic_extension'), sz: 30 })
        }
      }.width(50).height(50).borderRadius(14).backgroundColor(this.pal.shade).margin({ right: 14 })

      Column({ space: 3 }) {
        Text(this.r(this.ext(m)?.name ?? m.id)).fontSize(16.5).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.r(`Version ${m.version}` + (this.ext(m)?.manifest.description ? `  ·  ${this.ext(m)?.manifest.description}` : ''))).fontSize(12.5)
          .fontColor(this.pal.muted).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (this.r(m.enabled && this.ext(m)?.manifest.hasAction)) {
        Text(this.r(this.count(m))).fontSize(13.5).fontWeight(FontWeight.Bold).fontColor(this.pal.onInk).padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16).backgroundColor(this.pal.ink).margin({ left: 8 }).onClick(() => {
            Ui.page = '';
            Air.ext.host.press(m.id);
          })
      }
      Row() {
        Sw({ on: this.r(m.enabled) })
      }.margin({ left: 8 }).accessibilityText('On or off').onClick(() => {
        Air.ext.setEnabled(m.id, !m.enabled);
      })
      IcBtn({ src: $r('app.media.ic_trash'), label: 'Remove', sz: 40, icon: 20, act: () => {
        Air.ext.askRemove(m.id);
      } })
    }.width('100%').padding(16).borderRadius(22).backgroundColor(this.pal.soft).onClick(() => this.details(m))
  }

  @Builder
  installed() {
    this.caps('Built in')
    Flex({ wrap: FlexWrap.Wrap }) {
      Column() {
        this.builtIn($r('app.media.ic_shield'), 'Air Block', 'Stops ads and trackers before they load, then hides the empty spaces they leave.',
          this.r(Air.prefs.extAdBlock), Pal.SKY, '#6C71F5', (on: boolean) => {
          Air.prefs.extAdBlock = on;
          Air.browser.applySettings();
          Sys.toast(on ? 'Air Block is on' : 'Air Block is off');
          Ui.bump();
        })
      }.width(this.cell()).padding(this.gap(0))
      Column() {
        this.builtIn($r('app.media.ic_lock'), 'Air Sentinel',
          'Scans downloads, warns about fake addresses and dangerous sites, and refuses permission requests from look-alike or pushy sites.',
          this.r(Air.prefs.extSentinel), '#2E9E6B', '#7FD6A8', (on: boolean) => {
          Air.prefs.extSentinel = on;
          Air.browser.applySettings();
          Sys.toast(on ? 'Air Sentinel is on' : 'Air Sentinel is off');
          Ui.bump();
        })
      }.width(this.cell()).padding(this.gap(1))
    }.width('100%')

    this.caps(this.r(Air.ext.metas.length) === 0 ? 'Added by you' : `Added by you  ·  ${this.r(Air.ext.metas.length)}`)
    if (this.r(Air.ext.metas.length) === 0) {
      Column() {
        Stack() {
          Ic({ src: $r('app.media.ic_extension'), sz: 32 })
        }.width(72).height(72).borderRadius(36).backgroundColor(this.pal.mint)
        Text('Nothing added yet').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).margin({ top: 14 })
        Text('Block more, translate, change how pages look and more. Thousands of free extensions are waiting.').fontSize(13.5).fontColor(this.pal.muted)
          .textAlign(TextAlign.Center).margin({ top: 6 })
        Pill({ text: 'Explore extensions', side: 24, act: () => this.show(1) }).margin({ top: 16 })
      }.width('100%').padding({ left: 20, right: 20, top: 26, bottom: 26 }).borderRadius(22).backgroundColor(this.pal.soft)
    }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.r(Air.ext.metas), (m: Meta, i: number) => {
        Column() {
          this.added(m)
        }.width(this.cell()).padding(this.gap(i))
      }, (m: Meta, i: number) => `${i}|${m.id}|${m.version}`)
    }.width('100%')
  }

  @Builder
  hero(title: string, about: string, c1: string, c2: string) {
    Column({ space: 4 }) {
      Text(title).fontSize(20).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
      Text(about).fontSize(13.5).fontColor('#E6FFFFFF')
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 22, right: 22, top: 20, bottom: 20 }).borderRadius(24)
    .linearGradient({ angle: 135, colors: [[c1, 0], [c2, 1]] }).margin({ bottom: 14 })
  }

  @Builder
  result(f: Found) {
    Column() {
      Row({ space: 14 }) {
        Image(f.icon).objectFit(ImageFit.Contain).alt($r('app.media.ic_extension')).width(52).height(52).padding(6).borderRadius(14)
          .backgroundColor(this.pal.shade)
        Column({ space: 2 }) {
          Text(f.name).fontSize(16.5).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (f.author) {
            Text('by ' + f.author).fontSize(12).fontColor(this.pal.muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%')

      Text(f.summary).fontSize(13.5).fontColor(this.pal.ink).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').margin({ top: 10 })
      Row() {
        Text(stats(f)).fontSize(12).fontColor(this.pal.muted).layoutWeight(1)
        AddPill({ found: f, act: () => {
          Air.ext.addFound(f);
        } })
      }.width('100%').margin({ top: 12 })
    }.width('100%').padding(16).borderRadius(22).backgroundColor(this.pal.soft).onClick(() => {
      const a = new Ask(f.name);
      a.kind = 'listing';
      a.about = f;
      Ui.ask(a);
    })
  }

  @Builder
  catalogue() {
    Text('Not every extension works in Air. Recommended ones are the most likely to.').fontSize(12.5).fontColor(this.pal.muted).width('100%')
      .margin({ bottom: 10 })
    if (!this.query && this.sort === 1) {
      this.hero('Recommended by Mozilla', 'Each of these is reviewed for safety, quality and privacy.', Pal.SKY, '#6C71F5')
    }
    if (this.status) {
      Text(this.status).fontSize(14).fontColor(this.pal.muted).width('100%').padding({ left: 6, right: 6, top: 14, bottom: 14 })
    }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.found, (f: Found, i: number) => {
        Column() {
          this.result(f)
        }.width(this.cell()).padding(this.gap(i))
      }, (f: Found) => f.id)
    }.width('100%')
    if (this.more && !this.status) {
      Text(this.waiting ? 'Loading...' : 'Show more').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).textAlign(TextAlign.Center)
        .width('100%').padding({ left: 24, right: 24, top: 12, bottom: 12 }).borderRadius(22).backgroundColor(this.pal.soft).margin({ top: 6 })
        .onClick(() => {
          if (!this.waiting) {
            this.look(this.at + 1);
          }
        })
    }
  }

  private show(part: number): void {
    this.part = part;
    if (part === 1 && this.found.length === 0) {
      this.look(1);
    }
  }

  @Builder
  tools() {
    Column() {
      SearchBox({ hint: 'Search extensions', tall: 48, letters: 16, side: 16, lens: true, text: this.query, change: (v: string) => {
        if (v.trim() === this.query) {
          return;
        }
        this.query = v.trim();
        clearTimeout(this.timer);
        this.timer = setTimeout(() => {
          this.look(1);
        }, 350);
      } })
      Scroll() {
        Row({ space: 8 }) {
          ForEach(SORTS, (w: string, i: number) => {
            Text(w).fontSize(14).fontWeight(this.sort === i ? FontWeight.Bold : FontWeight.Normal).fontColor(this.sort === i ? this.pal.onInk : this.pal.ink)
              .padding({ left: 16, right: 16, top: 8, bottom: 8 }).borderRadius(18).backgroundColor(this.sort === i ? this.pal.link : this.pal.soft)
              .onClick(() => {
                if (this.sort !== i) {
                  this.sort = i;
                  this.look(1);
                }
              })
          }, (w: string) => w)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start).margin({ top: 10 })
    }.width('100%').padding({ left: this.side(), right: this.side(), bottom: 4 })
  }

  build() {
    Column() {
      Row() {
        Column({ space: 2 }) {
          Text('Extensions').fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
          Text('Make Air yours with tools and helpers.').fontSize(14).fontColor(this.pal.muted)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)

        IcBtn({ src: $r('app.media.ic_plus'), label: 'Add from somewhere else', sz: 44, icon: 22, at: (a: Area) => {
          this.spot = a;
        }, act: () => this.adding() })
      }.width('100%').padding({ left: this.side(), right: this.side(), top: 18 })

      Segment({ words: ['Installed', 'Explore'], now: this.part, wide: [107, 100], pick: (i: number) => this.show(i) })
        .alignSelf(ItemAlign.Start).margin({ left: this.side(), top: 14, bottom: 10 })
      if (this.part === 1) {
        this.tools()
      }
      Scroll() {
        Column() {
          if (this.r(Air.ext.busy)) {
            Row({ space: 12 }) {
              LoadingProgress().width(26).height(26).color(this.pal.link)
              Text(this.r(Air.ext.busy)).fontSize(14).fontColor(this.pal.ink).layoutWeight(1)
            }.width('100%').padding(14).margin({ bottom: 10 }).borderRadius(22).backgroundColor(this.pal.mint)
          }
          if (this.part === 1) {
            this.catalogue()
          } else {
            this.installed()
          }
        }.width('100%').constraintSize({ maxWidth: 980 }).padding({ left: this.side(), right: this.side(), top: 8, bottom: 48 })
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
    }.width('100%').height('100%')
  }
}
