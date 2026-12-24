// The island: a black pill around the camera that grows when something is going on.
import curves from '@ohos.curves';
import image from '@ohos.multimedia.image';
import { BIG_MAX, BIG_ROUND, clock, COMPACT_W, FLASH_W, GAP, LINE_H, linesRoom, MARGIN, outline, PILL_H, PILL_W } from '../core/Island';
import { bytesText } from '../core/Text';
import { Air } from '../model/Air';
import { DlRecord } from '../model/Downloads';
import { Flash, Island, LiveItem } from '../model/Island';
import { Tab } from '../model/Tab';
import { Cast } from './Cast';
import { Ic } from './Kit';

const ORANGE = '#FF9F0A';
const GREEN = '#30D158';
const BLUE = '#0A84FF';
const GREY = '#8E8E93';
const QUICK: number[] = [1, 5, 10, 15, 30, 60];

/** Room around the outline, so its swing past the end is never cut off. */
const SLACK = 40;
const ART = 59;

/** Swings past the end a little and settles, like the iPhone's. */
function spring(): ICurve {
  return curves.springMotion(0.5, 0.78);
}

/** What was there leaves at once; what comes waits for the shape. */
function swap(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY.animation({ duration: 280, delay: 110, curve: Curve.EaseOut }).combine(TransitionEffect.scale({ x: 0.86, y: 0.86, centerY: '20%' })),
    TransitionEffect.OPACITY.animation({ duration: 130, curve: Curve.EaseOut }).combine(TransitionEffect.scale({ x: 0.94, y: 0.94 })));
}

/** The black shape, redrawn on every frame while it grows. */
class Body implements AnimatableArithmetic<Body> {
  w: number;
  h: number;
  r: number;

  constructor(w: number, h: number, r: number) {
    this.w = w;
    this.h = h;
    this.r = r;
  }

  plus(o: Body): Body {
    return new Body(this.w + o.w, this.h + o.h, this.r + o.r);
  }

  subtract(o: Body): Body {
    return new Body(this.w - o.w, this.h - o.h, this.r - o.r);
  }

  multiply(k: number): Body {
    return new Body(this.w * k, this.h * k, this.r * k);
  }

  equals(o: Body): boolean {
    return this.w === o.w && this.h === o.h && this.r === o.r;
  }
}

@AnimatableExtend(Path)
function shape(b: Body) {
  .commands(outline((BIG_MAX + SLACK - b.w) / 2, b.w, b.h, b.r, vp2px(1)))
}

/** A button without a box: it gives way under the finger and a soft light shows behind it. */
@Component
struct Tapper {
  sz: number = 52;
  say: string = '';
  back: string = '#00000000';
  act: () => void = () => {};
  @State down: boolean = false;
  @BuilderParam inside: () => void;

  build() {
    Stack() {
      Circle().width('100%').height('100%').fill('#FFFFFF').opacity(this.down ? 0.16 : 0).scale({ x: this.down ? 1 : 0.7, y: this.down ? 1 : 0.7 })
        .animation({ curve: curves.springMotion(0.3, 0.8) })
      this.inside()
    }.width(this.sz).height(this.sz).borderRadius(this.sz / 2).backgroundColor(this.back)
    .scale({ x: this.down ? 0.86 : 1, y: this.down ? 0.86 : 1 }).animation({ curve: curves.springMotion(0.3, 0.62) })
    .accessibilityText(this.say).onClick(() => this.act()).onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.down = true;
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        this.down = false;
      }
    })
  }
}

/** The dancing bars, in the colour of the cover. They glide from height to height and lie down when it is paused. */
@Component
struct Wave {
  @Prop on: boolean = true;
  @Prop tint: string = '#D9C2CF';
  @Prop tall: number = 18;
  @State beat: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.timer = setInterval(() => {
      if (this.on) {
        this.beat++;
      }
    }, 150);
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
  }

  /** Two slow waves over each other, higher in the middle: never the same twice, never a jump. */
  private bar(i: number, n: number): number {
    if (!this.on) {
      return 3;
    }
    const v = 0.5 + 0.28 * Math.sin(n * 0.93 + i * 1.9) + 0.22 * Math.sin(n * 1.61 + i * 3.1);
    return Math.max(3, this.tall * v * [0.55, 0.9, 1, 0.8, 0.95, 0.6][i]);
  }

  build() {
    Row({ space: this.tall * 0.115 }) {
      ForEach([0, 1, 2, 3, 4, 5], (i: number) => {
        Row().width(this.tall * 0.12).height(this.bar(i, this.beat)).borderRadius(this.tall * 0.06).backgroundColor(this.tint)
          .opacity([0.7, 0.85, 1, 1, 0.85, 0.7][i]).animation({ duration: 300, curve: Curve.EaseInOut })
      }, (i: number) => String(i))
    }.height(this.tall).alignItems(VerticalAlign.Center)
  }
}

/** Where the song is. Put a finger on it and it swells, so it can be dragged. */
@Component
struct Scrub {
  @Prop part: number = 0;
  @State held: boolean = false;
  @State to: number = 0;
  private wide: number = 1;

  private set(x: number): void {
    this.to = Math.max(0, Math.min(1, x / this.wide));
    Island.stay();
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Stack({ alignContent: Alignment.Start }) {
        Row().height('100%').width(`${(this.held ? this.to : this.part) * 100}%`).backgroundColor('#FFFFFF')
          .animation({ duration: this.held ? 0 : 500, curve: Curve.Linear })
      }.width('100%').height(this.held ? 12 : 6.5).borderRadius(6).clip(true).backgroundColor('#3A3A3C').animation({ curve: curves.springMotion(0.35, 0.75) })
    }.layoutWeight(1).height(34).accessibilityText('Position')
    .onAreaChange((_old: Area, now: Area) => {
      this.wide = Math.max(1, Number(now.width));
    })
    .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 2 }).onActionStart((e: GestureEvent) => {
      this.held = true;
      this.set(e.fingerList[0].localX);
    }).onActionUpdate((e: GestureEvent) => this.set(e.fingerList[0].localX)).onActionEnd(() => {
      Island.seek(this.to);
      this.held = false;
    }).onActionCancel(() => {
      this.held = false;
    }))
  }
}

@Component
export struct IslandPill {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('islandTick') tick: number = 0;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;
  @State pressed: boolean = false;

  private r<T>(v: T): T {
    return this.rev >= 0 && this.tick >= 0 ? v : v;
  }

  private items(): LiveItem[] {
    return this.r(Island.items());
  }

  private first(): LiveItem | undefined {
    return this.items()[0];
  }

  private k(): number {
    return this.r(Island.spot.k);
  }

  /** 'big', 'flash', 'one', 'two', 'idle' or 'none'. */
  private look(): string {
    if (this.r(Island.big)) {
      return 'big';
    }
    if (this.r(Island.flash)) {
      return 'flash';
    }
    const n = this.items().length;
    return n > 1 ? 'two' : n === 1 ? 'one' : this.r(Air.prefs.islandAlways) ? 'idle' : 'none';
  }

  private bigW(): number {
    return Math.min(BIG_MAX, this.wide - MARGIN * 2);
  }

  private w(): number {
    const l = this.look();
    return l === 'big' ? this.bigW() :
      (l === 'flash' ? FLASH_W : l === 'one' || l === 'two' ? COMPACT_W : PILL_W) * this.k();
  }

  private h(): number {
    if (this.look() !== 'big') {
      return PILL_H * this.k();
    }
    return this.mainH() + this.linesH();
  }

  private mainH(): number {
    return this.bigH(this.first());
  }

  /** What is under the big one: everything else that is going on. */
  private lines(): LiveItem[] {
    const i = this.first();
    return this.look() === 'big' ? this.r(Island.all()).filter((x: LiveItem) => i !== undefined && x.id !== i.id) : [];
  }

  private linesH(): number {
    const n = this.lines().length;
    return n > 0 ? linesRoom(n, this.high - this.r(Island.spot.y) - this.mainH() - 40) + 12 : 0;
  }

  private bigH(i: LiveItem | undefined): number {
    return !i || i.kind === 'quick' ? 128 : i.kind === 'sound' ? 184 : i.kind === 'download' ? 128 : 84;
  }

  @Builder
  glyph(src: Resource, tint: string, sz: number) {
    Ic({ src: src, tint: tint, sz: sz })
  }

  /** The cover, else the site's icon on a dark tile. */
  @Builder
  art(t: Tab) {
    Stack() {
      if (this.r(Island.cover) && !t.isPrivate) {
        Image(this.r(Island.cover) as image.PixelMap).width('100%').height('100%').objectFit(ImageFit.Cover).draggable(false).transition(TransitionEffect.OPACITY.animation({ duration: 300 }))
      } else if (this.r(t.icon) && !t.isPrivate) {
        Image(this.r(t.icon)).width('62%').height('62%').objectFit(ImageFit.Contain).draggable(false)
      } else {
        Image($r('app.media.ic_volume')).width('52%').height('52%').objectFit(ImageFit.Contain).fillColor('#FFFFFF').draggable(false)
      }
    }.width('100%').height('100%').linearGradient({ angle: 160, colors: [['#48484A', 0], ['#2C2C2E', 1]] })
  }

  @Builder
  round(src: Resource, label: string, ink: string, back: string, sz: number, act: () => void) {
    Tapper({ sz: sz, say: label, back: back, act: act }) {
      Ic({ src: src, tint: ink, sz: sz * 0.44 })
    }
  }

  @Builder
  two(tall: number, tint: string) {
    Row({ space: tall * 0.165 }) {
      Row().width(tall * 0.295).height(tall).borderRadius(tall * 0.085).backgroundColor(tint)
      Row().width(tall * 0.295).height(tall).borderRadius(tall * 0.085).backgroundColor(tint)
    }
  }

  // ---- small

  @Builder
  lead(i: LiveItem) {
    if (i.kind === 'timer') {
      this.glyph($r('app.media.ic_timer'), ORANGE, 22)
    } else if (i.kind === 'download') {
      this.glyph($r('app.media.ic_download'), BLUE, 21)
    } else {
      this.site(this.r(Island.tab(i)), 24, 12)
    }
  }

  /** The website's own icon on a dark tile. */
  @Builder
  site(t: Tab | undefined, sz: number, round: number) {
    Stack() {
      if (t && this.r(t.icon) && !t.isPrivate) {
        Image(this.r(t.icon)).width('62%').height('62%').objectFit(ImageFit.Contain).draggable(false)
      } else {
        Image($r('app.media.ic_volume')).width('56%').height('56%').objectFit(ImageFit.Contain).fillColor('#FFFFFF').draggable(false)
      }
    }.width(sz).height(sz).borderRadius(round).clip(true).linearGradient({ angle: 160, colors: [['#48484A', 0], ['#2C2C2E', 1]] })
  }

  private part(): number {
    return this.r(Island.part());
  }

  @Builder
  ring(v: number, tint: string) {
    Progress({ value: v, total: 100, type: ProgressType.Ring }).width(22).height(22).color(tint).backgroundColor('#40FFFFFF').style({ strokeWidth: 3.4 })
  }

  @Builder
  trail(i: LiveItem) {
    if (i.kind === 'timer') {
      Text(clock(this.r(Island.left()))).fontSize(15).fontWeight(FontWeight.Medium).fontColor(ORANGE).maxLines(1)
    } else if (i.kind === 'download') {
      Row({ space: 6 }) {
        if (this.r(Island.loads().length) > 1) {
          Text(String(this.r(Island.loads().length))).fontSize(15).fontWeight(FontWeight.Medium).fontColor(BLUE)
        }
        this.ring(this.part(), BLUE)
      }
    }
  }

  @Builder
  small(i: LiveItem) {
    Row() {
      if (i.kind !== 'sound') {
        this.lead(i)
        Blank()
        this.trail(i)
      }
    }.width(COMPACT_W).height(PILL_H).padding({ left: 9, right: 11 }).scale({ x: this.k(), y: this.k() }).transition(swap())
  }

  @Builder
  news(f: Flash) {
    Row({ space: 7 }) {
      Ic({ src: f.icon, tint: f.tint, sz: 20 })
      Text(f.left).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      Text(f.right).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(f.tint).maxLines(1)
    }.width(FLASH_W).height(PILL_H).padding({ left: 12, right: 15 }).scale({ x: this.k(), y: this.k() }).transition(swap())
  }

  // ---- big

  /** Everything but the cover and the bars: those are there already and only move (moving()). */
  @Builder
  bigSound(t: Tab) {
    Column() {
      Column({ space: 0 }) {
        Text(this.r(Island.soundName(t))).letterSpacing(-0.3).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.r(Island.soundArtist(t))) {
          Text(this.r(Island.soundArtist(t))).letterSpacing(-0.3).fontSize(15.5).fontColor(GREY).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.r(Island.soundSite(t))) {
          Text(this.r(Island.soundSite(t))).letterSpacing(-0.2).fontSize(this.r(Island.soundArtist(t)) ? 12.5 : 15.5).fontColor(GREY).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.width('100%').height(ART).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: ART + 16, right: 44 })

      Row({ space: 6 }) {
        Text(clock(this.r(Island.at) * 1000)).fontSize(12).fontWeight(FontWeight.Medium).fontColor(GREY).width(this.r(Island.total) >= 3600 ? 46 : 28)
        Scrub({ part: this.r(Island.total) > 0 ? Math.min(1, this.r(Island.at / Island.total)) : 0 })
        Text(this.r(Island.total) > 0 ? '-' + clock(Math.max(0, this.r(Island.total - Island.at)) * 1000) : 'Live').fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(GREY).textAlign(TextAlign.End).width(this.r(Island.total) >= 3600 ? 50 : 32)
      }.width('100%').height(34).margin({ top: 4 })

      Stack() {
        Row({ space: 21 }) {
          Tapper({ say: 'Back 10 seconds', act: () => Island.skip(-10) }) {
            Image($r('app.media.isl_prev')).width(32).height(20).draggable(false)
          }
          Tapper({ say: this.r(t.audible) ? 'Pause' : 'Play', act: () => Island.play(t, !t.audible) }) {
            if (this.r(t.audible)) {
              Stack() {
                this.two(28, '#FFFFFF')
              }.transition(this.flip())
            } else {
              Image($r('app.media.isl_play')).width(28).height(30).draggable(false).transition(this.flip())
            }
          }
          Tapper({ say: 'Forward 10 seconds', act: () => Island.skip(10) }) {
            Image($r('app.media.isl_next')).width(32).height(20).draggable(false)
          }
        }
        Row() {
          Cast()
        }.width('100%').justifyContent(FlexAlign.End).hitTestBehavior(HitTestMode.Transparent)
      }.width('100%').height(52).margin({ top: -1 })
    }.width('100%').height('100%').padding({ left: 22, right: 22, top: 22 })
  }

  private flip(): TransitionEffect {
    return TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.3, 0.75) }).combine(TransitionEffect.scale({ x: 0.5, y: 0.5 }));
  }

  /** The cover and the bars. One of each: they travel from the small island to the big one and back. */
  @Builder
  moving(t: Tab) {
    Stack() {
      this.art(t)
    }.width(this.up() ? ART : 24 * this.k()).height(this.up() ? ART : 24 * this.k()).borderRadius(this.up() ? 14 : 6.5 * this.k()).clip(true)
    .position({ x: this.up() ? 22 : 8 * this.k(), y: this.up() ? 22 : 6.5 * this.k() })
    .animation({ curve: spring() }).transition(swap())

    Stack() {
      Wave({ on: this.r(t.audible), tint: this.r(Island.tint), tall: 20 })
    }.width(26).height(20).scale({ x: this.up() ? 1 : 0.82 * this.k(), y: this.up() ? 1 : 0.82 * this.k() })
    .position({ x: this.up() ? this.w() - 48 : this.w() - 24 * this.k() - 13, y: this.up() ? 27 : this.h() / 2 - 10 })
    .animation({ curve: spring() }).transition(swap()).hitTestBehavior(HitTestMode.None)
  }

  private up(): boolean {
    return this.look() === 'big';
  }

  /** Only while the sound is what the island is about. */
  private stars(): Tab[] {
    const l = this.look();
    return (l === 'big' || l === 'one' || l === 'two') && this.first()?.kind === 'sound' ? this.sounds() : [];
  }

  @Builder
  bigTimer() {
    Row({ space: 10 }) {
      if (this.r(Island.rang)) {
        Button('Stop').height(44).fontSize(16).fontColor(ORANGE).backgroundColor('#4D' + ORANGE.substring(1)).onClick(() => Island.stopTimer())
        Button('Repeat').height(44).fontSize(16).fontColor('#FFFFFF').backgroundColor('#48484A').onClick(() => Island.startTimer(Air.prefs.timerTotal))
      } else {
        Tapper({ sz: 50, say: this.r(Air.prefs.timerEnd) > 0 ? 'Pause' : 'Go on', back: '#4D' + ORANGE.substring(1), act: () => Island.pauseTimer() }) {
          if (this.r(Air.prefs.timerEnd) > 0) {
            Stack() {
              this.two(19, ORANGE)
            }.transition(this.flip())
          } else {
            Image($r('app.media.isl_play_orange')).width(19).height(20).margin({ left: 3 }).draggable(false).transition(this.flip())
          }
        }
        this.round($r('app.media.ic_close'), 'Cancel the timer', '#FFFFFF', '#48484A', 50, () => Island.stopTimer())
      }
      Blank()
      Text('Timer').fontSize(15).fontColor(ORANGE).margin({ top: 12 })
      Text(clock(this.r(Island.left()))).fontSize(38).fontWeight(300).fontColor(ORANGE).maxLines(1)
    }.width('100%').height('100%').padding({ left: 18, right: 22 })
  }

  @Builder
  bigDownload(d: DlRecord) {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        Stack() {
          Ic({ src: $r('app.media.ic_download'), tint: BLUE, sz: 24 })
        }.width(48).height(48).borderRadius(24).backgroundColor('#4D' + BLUE.substring(1))
        Column({ space: 2 }) {
          Text(d.isPrivate ? 'Private download' : d.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.r(bytesText(d.received) + (d.total > 0 ? ' of ' + bytesText(d.total) : ''))).fontSize(14).fontColor(GREY)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        this.round($r('app.media.ic_close'), 'Cancel the download', '#FFFFFF', '#48484A', 44, () => Island.cancel(d))
      }.width('100%')
      Progress({ value: this.share(d), total: 100, type: ProgressType.Linear }).width('100%').height(7).color(BLUE).backgroundColor('#3A3A3C')
        .style({ strokeWidth: 7 })
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding({ left: 20, right: 20 })
  }

  private share(d: DlRecord): number {
    return this.r(d.total) > 0 ? Math.min(100, this.r(d.received) * 100 / d.total) : 0;
  }

  /** One more tab that plays, or one more download. */
  @Builder
  line(i: LiveItem) {
    Row({ space: 11 }) {
      ForEach(this.tabsOf(i), (t: Tab) => {
        this.site(t, 34, 9)
        this.words(this.r(Island.soundName(t)), this.r(Island.soundSite(t) + (t.audible ? '' : t.isPrivate ? 'Paused' : '  ·  Paused')))
        Tapper({ sz: 40, say: this.r(t.audible) ? 'Pause' : 'Play', act: () => Island.play(t, !t.audible) }) {
          if (this.r(t.audible)) {
            Stack() {
              this.two(17, '#FFFFFF')
            }.transition(this.flip())
          } else {
            Image($r('app.media.isl_play')).width(17).height(18).draggable(false).transition(this.flip())
          }
        }
      }, (t: Tab) => String(t.id))
      ForEach(this.loadsOf(i), (d: DlRecord) => {
        Stack() {
          Progress({ value: this.share(d), total: 100, type: ProgressType.Ring }).width(34).height(34).color(BLUE).backgroundColor('#40FFFFFF')
            .style({ strokeWidth: 3.2 })
          Ic({ src: $r('app.media.ic_download'), tint: BLUE, sz: 16 })
        }.width(34).height(34)
        this.words(d.isPrivate ? 'Private download' : d.name, this.r(bytesText(d.received) + (d.total > 0 ? ' of ' + bytesText(d.total) : '')))
        Tapper({ sz: 40, say: 'Cancel the download', act: () => Island.cancel(d) }) {
          Ic({ src: $r('app.media.ic_close'), tint: GREY, sz: 18 })
        }
      }, (d: DlRecord) => String(d.id))
      if (i.kind === 'timer') {
        Stack() {
          Ic({ src: $r('app.media.ic_timer'), tint: ORANGE, sz: 22 })
        }.width(34).height(34)
        this.words('Timer', clock(this.r(Island.left())))
      }
    }.width('100%').height(LINE_H).padding({ left: 22, right: 16 }).onClick(() => {
      if (i.kind !== 'timer') {
        Island.tap(i);
      }
    })
  }

  @Builder
  words(a: string, b: string) {
    Column({ space: 1 }) {
      Text(a).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (b) {
        Text(b).fontSize(12.5).fontColor(GREY).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  private tabsOf(i: LiveItem): Tab[] {
    const t = i.kind === 'sound' ? this.r(Island.tab(i)) : undefined;
    return t ? [t] : [];
  }

  private loadsOf(i: LiveItem): DlRecord[] {
    const d = i.kind === 'download' ? this.r(Island.load(i)) : undefined;
    return d ? [d] : [];
  }

  /** There while it is open and more than one thing is going on. */
  private under(): string[] {
    return this.lines().length > 0 ? ['lines'] : [];
  }

  @Builder
  others() {
    Scroll() {
      Column() {
        ForEach(this.lines(), (i: LiveItem) => {
          this.line(i)
        }, (i: LiveItem) => i.id)
      }.width('100%').padding({ bottom: 12 })
    }.width(this.bigW()).height(this.linesH()).scrollBar(BarState.Off).align(Alignment.Top).edgeEffect(EdgeEffect.Spring)
    .position({ x: 0, y: this.mainH() }).transition(swap())
  }

  /** Held while nothing is going on: a timer, in one press. */
  @Builder
  quick() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Ic({ src: $r('app.media.ic_timer'), tint: ORANGE, sz: 20 })
        Text('Start a timer').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
      }
      Row({ space: 6 }) {
        ForEach(QUICK, (m: number) => {
          Text(m === 60 ? '1 h' : String(m)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(ORANGE).textAlign(TextAlign.Center).layoutWeight(1).height(44)
            .borderRadius(22).backgroundColor('#4D' + ORANGE.substring(1)).accessibilityText(`${m} minutes`).onClick(() => Island.startTimer(m * 60000))
        }, (m: number) => String(m))
      }.width('100%')
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding({ left: 18, right: 18 })
  }

  // Each part hangs on the thing it shows, so it goes away with it and never draws something that is over.

  private sounds(): Tab[] {
    const t = this.r(Island.sounding());
    return t ? [t] : [];
  }

  private flashes(): Flash[] {
    const f = this.r(Island.flash);
    return this.look() === 'flash' && f ? [f] : [];
  }

  private smalls(): LiveItem[] {
    const l = this.look();
    return l === 'one' || l === 'two' ? this.items().slice(0, 1) : [];
  }

  private bigs(): LiveItem[] {
    const l = this.items();
    return this.look() === 'big' ? [l.length > 0 ? l[0] : new LiveItem('quick')] : [];
  }

  private seconds(): LiveItem[] {
    return this.look() === 'two' ? this.items().slice(1, 2) : [];
  }

  @Builder
  large(i: LiveItem) {
    if (i.kind === 'quick') {
      this.quick()
    } else if (i.kind === 'timer') {
      this.bigTimer()
    } else if (i.kind === 'sound') {
      ForEach(this.tabsOf(i), (t: Tab) => {
        this.bigSound(t)
      }, (t: Tab) => String(t.id))
    } else {
      ForEach(this.loadsOf(i), (d: DlRecord) => {
        this.bigDownload(d)
      }, (d: DlRecord) => String(d.id))
    }
  }

  @Builder
  inside() {
    ForEach(this.bigs(), (i: LiveItem) => {
      Stack() {
        this.large(i)
      }.width(this.bigW()).height(this.bigH(i)).transition(swap())
    }, (i: LiveItem) => i.id)
    ForEach(this.under(), () => {
      this.others()
    }, (s: string) => s)
    ForEach(this.flashes(), (f: Flash) => {
      this.news(f)
    }, (f: Flash) => f.left + f.right)
    ForEach(this.smalls(), (i: LiveItem) => {
      this.small(i)
    }, (i: LiveItem) => i.id)
    ForEach(this.stars(), (t: Tab) => {
      this.moving(t)
    }, (t: Tab) => String(t.id))
  }

  private body(): Body {
    return new Body(this.w(), this.h(), this.up() ? Math.min(BIG_ROUND, this.h() / 2) : this.h() / 2);
  }

  build() {
    Row({ space: GAP * this.k() }) {
      Stack({ alignContent: Alignment.Top }) {
        // On a dark page only this thin line shows where it ends.
        Path().width(BIG_MAX + SLACK).height(460).fill('#000000').stroke('#1FFFFFFF').strokeWidth(0.7).shape(this.body())
          .animation({ curve: spring() }).hitTestBehavior(HitTestMode.None)
        Stack() {
          this.inside()
        }.align(Alignment.Top).width(this.w()).height(this.h()).clip(true).backgroundColor('#000000')
        // Black as well, and rounder than the outline so it never shows past it: it keeps up with the content even if the outline is a frame behind.
        .borderRadius(this.up() ? Math.min(56, this.h() / 2) : this.h() / 2).animation({ curve: spring() })
      }
      .width(this.w()).height(this.h()).zIndex(1)
      .scale({ x: this.pressed ? 1.045 : 1, y: this.pressed ? 1.045 : 1, centerY: 0 })
      .opacity(this.look() === 'none' ? 0 : 1).hitTestBehavior(this.look() === 'none' ? HitTestMode.None : HitTestMode.Default)
      .animation({ curve: spring() })
      .accessibilityText('Air Island')
      .onTouch((e: TouchEvent) => {
        if (e.type === TouchType.Down) {
          this.pressed = this.look() !== 'big';
          if (this.up()) {
            Island.stay();
          }
        } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
          this.pressed = false;
        }
      })
      .onClick(() => {
        const i = this.first();
        if (i && this.look() !== 'big') {
          Island.tap(i);
        }
      })
      .gesture(GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ duration: 350 }).onAction(() => Island.open(true)),
        SwipeGesture({ direction: SwipeDirection.All, speed: 80 }).onAction(() => Island.swipe())))

      ForEach(this.seconds(), (i: LiveItem) => {
        // The second one splits off into a bubble of its own.
        Stack() {
          if (i.kind === 'timer') {
            this.ring(Math.round(this.r(Island.left()) * 100 / Math.max(1, this.r(Air.prefs.timerTotal))), ORANGE)
          } else if (i.kind === 'download') {
            this.ring(this.part(), BLUE)
          } else {
            this.lead(i)
          }
        }.width(PILL_H * this.k()).height(PILL_H * this.k()).borderRadius(PILL_H / 2).backgroundColor('#000000')
        .transition(TransitionEffect.OPACITY.animation({ curve: spring() }).combine(TransitionEffect.scale({ x: 0.3, y: 0.3 }))
          .combine(TransitionEffect.translate({ x: -44 })))
        .onClick(() => Island.tap(i))
      }, (i: LiveItem) => i.id)
    }.width(this.w() + (this.look() === 'two' ? (GAP + PILL_H) * this.k() : 0)).alignItems(VerticalAlign.Top).animation({ curve: spring() })
  }
}
