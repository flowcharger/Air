// All open tabs as cards, with their groups (buildOverview).
import { Air } from '../model/Air';
import { Tab, TabGroup } from '../model/Tab';
import { Pal, Ui } from '../model/Ui';
import { Act } from './Actions';
import { Wallpaper } from './Home';
import { arrive, IcBtn, SiteIcon, std } from './Kit';

@Component
export struct TabGrid {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('top') top: number = 0;
  @StorageProp('bottom') bottom: number = 0;
  /** The cards on their way out, after the bin was pressed. */
  @State going: boolean = false;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private groups(): TabGroup[] {
    return this.r(Air.browser.groups.filter((g: TabGroup) => this.members(g).length > 0));
  }

  private members(g: TabGroup | null): Tab[] {
    return this.r(Air.browser.modeTabs().filter((t: Tab) => g ? t.group === g.id : !Air.browser.groupOf(t)));
  }

  private close(): void {
    Act.leaveTabs();
  }

  @Builder
  card(t: Tab, g: TabGroup | null) {
    Stack() {
      Column() {
        Row({ space: 10 }) {
          SiteIcon({ icon: this.r(t.home || t.isPrivate ? '' : t.icon), name: this.r(t.label()), sz: 22 })
          Text(this.r(t.label())).fontSize(14).fontColor(this.pal.ink).fontWeight(this.r(t.id === Air.browser.activeId) ? FontWeight.Bold : FontWeight.Normal)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          if (g) {
            IcBtn({ src: $r('app.media.ic_tune'), label: 'Tab group settings', sz: 42, icon: 20, act: () => Act.editGroup(g) })
          } else {
            IcBtn({ src: $r('app.media.ic_close'), label: 'Close tab', sz: 42, icon: 18, act: () => Air.browser.close(t) })
          }
        }.width('100%').height(44).padding({ left: 12, right: 2 })

        Column() {
          Stack() {
            if (this.r(t.thumb)) {
              Image(this.r(t.thumb)).width('100%').height('100%').objectFit(ImageFit.Cover).objectRepeat(ImageRepeat.NoRepeat)
            }
          }.width('100%').height(168).borderRadius(13).clip(true).backgroundColor(this.pal.shade)
        }.width('100%').padding({ left: 6, right: 6, bottom: 6 })
      }.width('100%').height(218)
      if (this.r(t.id === Air.browser.activeId)) {
        Row().width('100%').height(218).border({ width: 3, color: this.pal.link, radius: 18 }).hitTestBehavior(HitTestMode.None)
      }
    }
    .height(218)
    .borderRadius(18)
    .backgroundColor(this.pal.dark ? '#2B2C30' : '#F1F3F4')
    .onClick(() => {
      Air.browser.select(t);
      this.close();
    })
    .gesture(LongPressGesture().onAction(() => Act.groupMenu(t)))
    .transition(TransitionEffect.OPACITY.animation({ duration: 200 }).combine(TransitionEffect.scale({ x: 0.88, y: 0.88 })))
  }

  @Builder
  cards(g: TabGroup | null) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.members(g), (t: Tab) => {
        Column() {
          this.card(t, g)
        }.width(this.wide >= 900 ? '33.33%' : '50%').padding(6)
      }, (t: Tab) => String(t.id))
    }.width('100%')
  }

  /** Three cards fanned out, the front one with Air's logo and a "+" (TabsArtDrawable). */
  @Builder
  fan(turn: number, dx: number, dy: number, fill: string, edge: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      Row().width(44).height(6.6).borderRadius(3.3).backgroundColor(edge).margin({ left: 13, top: 15 })
    }.width(114).height(136).borderRadius(20).backgroundColor(fill).border({ width: 2.6, color: edge }).offset({ x: dx, y: dy }).rotate({ angle: turn })
  }

  @Builder
  art() {
    Stack() {
      this.fan(-12, -26, 9, this.pal.card, this.pal.line)
      this.fan(11, 26, 9, this.pal.card, this.pal.line)
      this.fan(0, 0, 0, this.pal.soft, this.pal.muted)
      Image($r('app.media.ic_logo')).width(114).height(114).offset({ y: 12.6 })
      Stack() {
        Row().width(24).height(4.4).borderRadius(2.2).backgroundColor('#FFFFFF')
        Row().width(4.4).height(24).borderRadius(2.2).backgroundColor('#FFFFFF')
      }.width(48).height(48).borderRadius(24).backgroundColor(Pal.SKY).offset({ x: 57, y: 66 })
    }.width(220).height(220)
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor(this.pal.bg)
      Wallpaper()
      Column() {
        Row() {
          IcBtn({ src: $r('app.media.ic_plus'), label: 'New tab', sz: 50, icon: 24, round: 17, fill: this.pal.dark ? '#C5C9F6' : '#D6DDFF', tint: '#1B1F1D',
            act: () => {
              Air.browser.newTab('', Air.browser.privateMode);
              this.close();
            } })
          Blank()
          Stack({ alignContent: Alignment.Start }) {
            Row().width(58).height(42).borderRadius(19).backgroundColor(this.pal.shade).margin({ left: this.r(Air.browser.privateMode) ? 58 : 0 })
              .animation({ duration: 260, curve: std() })
            Row() {
              IcBtn({ src: $r('app.media.ic_globe'), label: 'Tabs', sz: 58, tall: 42, icon: 22, act: () => this.mode(false) })
              IcBtn({ src: $r('app.media.ic_eye_off'), label: 'Private tabs', sz: 58, tall: 42, icon: 22, act: () => this.mode(true) })
            }
          }.padding(4).borderRadius(24).backgroundColor(this.pal.soft)

          Blank()
          IcBtn({ src: $r('app.media.ic_trash'), label: 'Close all tabs', sz: 46, icon: 22, act: () => this.clear() })
          IcBtn({ src: $r('app.media.ic_close'), label: 'Close', sz: 46, icon: 22, act: () => this.close() })
        }.width('100%').padding({ left: 16, right: 16, top: 14, bottom: 10 })

        Scroll() {
          Column() {
            if (this.r(Air.browser.modeTabs().length) === 0) {
              Column() {
                this.art()
                Text('No tabs open').fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).margin({ top: 18 })
                Text('Open a tab to start browsing').fontSize(15).fontColor(this.pal.muted).margin({ top: 8 })
                Button({ type: ButtonType.Capsule }) {
                  Text('New tab').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').padding({ left: 34, right: 34, top: 14, bottom: 14 })
                }.backgroundColor(Pal.SKY).margin({ top: 26 }).onClick(() => {
                  Air.browser.newTab('', Air.browser.privateMode);
                  this.close();
                })
              }.width('100%').padding({ top: 70 })
            }
            ForEach(this.groups(), (g: TabGroup) => {
              Column() {
                Row({ space: 12 }) {
                  Text(this.r(g.name ? g.name : 'Group')).fontSize(14).fontWeight(FontWeight.Bold).fontColor('#1F1F23').backgroundColor(this.r(g.color))
                    .height(30).padding({ left: 14, right: 14 }).borderRadius(15).constraintSize({ maxWidth: 260 }).maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis }).onClick(() => Act.editGroup(g))
                  Text(this.members(g).length === 1 ? '1 tab' : `${this.members(g).length} tabs`).fontSize(14).fontColor(this.pal.muted)
                }.width('100%').padding({ left: 10, right: 10, top: 10, bottom: 6 })

                this.cards(g)
              }.padding({ left: 8, right: 8, top: 6, bottom: 8 }).margin({ left: 4, right: 4, top: 4, bottom: 14 }).borderRadius(26).border({ width: 2, color: this.r('#66' + g.color.substring(1)) })
              .backgroundColor(this.r('#1F' + g.color.substring(1)))
            }, (g: TabGroup) => String(g.id))
            if (this.members(null).length > 0) {
              this.cards(null)
            }
          }.width('100%').padding({ left: 10, right: 10, top: 4, bottom: 24 + this.bottom })
          .opacity(this.going ? 0 : 1).scale({ x: this.going ? 0.92 : 1, y: this.going ? 0.92 : 1 }).animation({ duration: 420, curve: std() })
        }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
      }.width('100%').height('100%').padding({ top: this.top })
    }.width('100%').height('100%').transition(arrive(0, 20, 1, 260))
  }

  private mode(on: boolean): void {
    Air.browser.setMode(on);
  }

  /** The cards fade away first, then the tabs are really closed. */
  private clear(): void {
    if (this.going) {
      return;
    }
    this.going = true;
    setTimeout(() => {
      Air.browser.closeAllInMode();
      this.going = false;
    }, 480);
  }
}
