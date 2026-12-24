// The small pieces every screen is made of (UiKit.kt).
import curves from '@ohos.curves';
import { Pal, Ui } from '../model/Ui';

/** Fast start, long soft landing: for things that arrive or change place (Motion.STD). */
export function std(): ICurve {
  return curves.cubicBezierCurve(0.2, 0, 0, 1);
}

/** Slides and fades a view in, the way pages and menus arrive. Leaves with a short fade. */
export function arrive(dx: number, dy: number, scale: number, ms: number): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY.animation({ duration: ms, curve: std() })
      .combine(TransitionEffect.translate({ x: dx, y: dy }))
      .combine(TransitionEffect.scale({ x: scale, y: scale })),
    TransitionEffect.OPACITY.animation({ duration: 120 }));
}

@Component
export struct Ic {
  @Prop src: Resource;
  @Prop tint: string = '';
  sz: number = 22;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Image(this.src)
      .width(this.sz)
      .height(this.sz)
      .objectFit(ImageFit.Contain)
      .fillColor(this.tint ? this.tint : this.pal.ink)
      .draggable(false)
  }
}

/** An icon to press: no circle behind it, and it shrinks a little under the finger. */
@Component
export struct IcBtn {
  @Prop src: Resource;
  @Prop label: string = '';
  @Prop tint: string = '';
  @Prop on: boolean = true;
  @Prop fill: string = '#00000000';
  sz: number = 40;
  tall: number = 0;
  icon: number = 22;
  round: number = 14;
  act: () => void = () => {};
  /** For buttons that open a list under themselves: where the button is. */
  at: (a: Area) => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Ic({ src: this.src, tint: this.tint, sz: this.icon })
    }
    .width(this.sz)
    .height(this.tall ? this.tall : this.sz)
    .borderRadius(this.round)
    .backgroundColor(this.fill)
    .opacity(this.on ? 1 : 0.3)
    .accessibilityText(this.label)
    .onClick((e: ClickEvent) => {
      this.at(e.target.area);
      this.act();
    })
  }
}

/** The switch: a filled track with a big thumb, or an outline with a small one. Only shows; the row around it takes the tap. */
@Component
export struct Sw {
  @Prop on: boolean = false;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row().width(46).height(20).borderRadius(10).backgroundColor(this.on ? this.pal.link : '#00000000')
        .border({ width: 2, color: this.on ? this.pal.link : this.pal.muted }).animation({ duration: 180, curve: Curve.EaseInOut })
      Row().width(this.on ? 15.2 : 9.6).height(this.on ? 15.2 : 9.6).borderRadius(7.6)
        .backgroundColor(this.on ? (this.pal.dark ? '#1F2147' : '#FFFFFF') : this.pal.muted)
        .margin({ left: this.on ? 28.3 : 4.9 }).animation({ duration: 180, curve: Curve.EaseInOut })
    }.width(46).height(28).hitTestBehavior(HitTestMode.None)
  }
}

/** A square tick box and its words. */
@Component
export struct Tick {
  @Prop on: boolean = false;
  @Prop text: string = '';
  @Prop tint: string = '';
  letters: number = 14;
  tall: number = 44;
  act: () => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Row({ space: 7 }) {
      Stack() {
        if (this.on) {
          Path().width(18).height(18).commands(this.mark()).fillOpacity(0).stroke(this.pal.dark ? '#101012' : '#FFFFFF').strokeWidth(2.2)
        }
      }.width(18).height(18).margin({ left: 7 }).borderRadius(2.5).backgroundColor(this.on ? this.color() : '#00000000')
      .border({ width: this.on ? 0 : 2, radius: 2.5, color: this.on ? this.color() : this.pal.muted })
      Text(this.text).fontSize(this.letters).fontColor(this.pal.ink).layoutWeight(1)
    }.width('100%').height(this.tall).accessibilityText(this.text + (this.on ? ', ticked' : ', not ticked')).onClick(() => this.act())
  }

  private mark(): string {
    const p = (x: number, y: number): string => `${vp2px(x)} ${vp2px(y)}`;
    return `M${p(2.8, 8.4)} L${p(7.4, 13)} L${p(15.4, 4.6)}`;
  }

  private color(): string {
    return this.tint ? this.tint : this.pal.link;
  }
}

/** The mark at the end of one choice out of a few. */
@Component
export struct Radio1 {
  @Prop on: boolean = false;
  sz: number = 22;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Stack() {
      if (this.on) {
        Row().width(10).height(10).borderRadius(5).backgroundColor(this.pal.ink)
      }
    }.width(this.sz).height(this.sz).borderRadius(this.sz / 2).border({ width: 2, color: this.on ? this.pal.ink : this.pal.muted })
  }
}

@Component
export struct Head {
  @Prop text: string = '';
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Text(this.text)
      .fontSize(14.5)
      .fontColor(this.pal.muted)
      .width('100%')
      .padding({ left: 12, right: 6, top: 34, bottom: 10 })
  }
}

@Component
export struct Note {
  @Prop text: string = '';
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Text(this.text)
      .fontSize(12.5)
      .fontColor(this.pal.muted)
      .width('100%')
      .padding({ left: 8, right: 8, top: 20 })
      .margin({ bottom: -10 })
  }
}

/** A row that opens or does something. */
@Component
export struct Goto {
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop end: string = '›';
  @Prop strong: boolean = false;
  @Prop danger: boolean = false;
  act: () => void = () => {};
  /** For rows that open a list under themselves: where the row is. */
  at: (a: Area) => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Row() {
      Column({ space: 3 }) {
        Text(this.title).fontSize(16).fontColor(this.danger ? Pal.RED : this.pal.ink)
        if (this.sub) {
          Text(this.sub).fontSize(13).fontColor(this.pal.muted)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (this.end) {
        Text(this.end).fontSize(this.end.length === 1 ? 22 : 14).fontColor(this.strong ? this.pal.link : this.pal.muted)
          .fontWeight(this.strong ? FontWeight.Bold : FontWeight.Normal).maxLines(1).constraintSize({ maxWidth: '45%' })
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 18, right: 16, top: 13, bottom: 13 })
    .margin({ bottom: 3 })
    .borderRadius(10)
    .backgroundColor(this.pal.soft)
    .onClick((e: ClickEvent) => {
      this.at(e.target.area);
      this.act();
    })
  }
}

/** A row with a switch. */
@Component
export struct Flip {
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop on: boolean = false;
  change: (on: boolean) => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Row() {
      Column({ space: 3 }) {
        Text(this.title).fontSize(16).fontColor(this.pal.ink)
        if (this.sub) {
          Text(this.sub).fontSize(13).fontColor(this.pal.muted)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      Sw({ on: this.on })
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 18, right: 16, top: 13, bottom: 13 })
    .margin({ bottom: 3 })
    .borderRadius(10)
    .backgroundColor(this.pal.soft)
    .accessibilityGroup(true)
    .accessibilityText(this.title + (this.on ? ', on' : ', off'))
    .onClick(() => {
      // What the switch shows follows from what was really kept.
      this.change(!this.on);
      Ui.bump();
    })
  }
}

/** One choice out of a few. */
@Component
export struct Choose {
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop on: boolean = false;
  act: () => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Row() {
      Column({ space: 3 }) {
        Text(this.title).fontSize(16).fontColor(this.pal.ink)
        if (this.sub) {
          Text(this.sub).fontSize(13).fontColor(this.pal.muted)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      Radio1({ on: this.on })
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 18, right: 16, top: 13, bottom: 13 })
    .margin({ bottom: 3 })
    .borderRadius(10)
    .backgroundColor(this.pal.soft)
    .accessibilityGroup(true)
    .accessibilityText(this.title + (this.on ? ', chosen' : ''))
    .onClick(() => this.act())
  }
}

/** A round button with words. `face` is what it says about itself: main, soft or plain. */
@Component
export struct Pill {
  @Prop text: string = '';
  @Prop face: string = 'main';
  @Prop tall: number = 40;
  @Prop letters: number = 15;
  @Prop side: number = 22;
  @Prop dim: boolean = false;
  act: () => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(this.text)
        .fontSize(this.letters)
        .fontWeight(FontWeight.Bold)
        .maxLines(1)
        .fontColor(this.face === 'main' ? this.pal.onInk : this.face === 'plain' ? this.pal.link : this.face === 'done' ? this.pal.muted : this.pal.ink)
        .padding({ left: this.side, right: this.side })
    }
    .height(this.tall)
    .opacity(this.dim ? 0.5 : 1)
    .backgroundColor(this.face === 'main' ? this.pal.link : this.face === 'plain' ? '#00000000' : this.face === 'done' ? this.pal.shade : this.pal.soft)
    .onClick(() => this.act())
  }
}

@Component
export struct Empty {
  @Prop text: string = '';
  gap: number = 40;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Text(this.text).fontSize(15).fontColor(this.pal.muted).textAlign(TextAlign.Center).width('100%')
      .padding({ top: this.gap, bottom: this.gap, left: 16, right: 16 })
  }
}

/** A page's own icon, or a disc with its first letter. */
@Component
export struct SiteIcon {
  @Prop icon: string = '';
  @Prop name: string = '';
  sz: number = 22;
  font: number = 11;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Stack() {
      if (this.icon) {
        Image(this.icon).width('100%').height('100%').objectFit(ImageFit.Contain)
      } else {
        Text(this.name ? this.name.substring(0, 1).toUpperCase() : 'A').fontSize(this.font).fontColor(this.pal.ink)
          .width('100%').height('100%').textAlign(TextAlign.Center).backgroundColor(this.pal.shade).borderRadius(this.sz / 2)
      }
    }.width(this.sz).height(this.sz)
  }
}

/** Two or more words with a pill that slides to the chosen one. */
@Component
export struct Segment {
  words: string[] = [];
  @Prop now: number = 0;
  /** How wide each word's place is. */
  wide: number[] = [];
  pick: (i: number) => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row().width(this.wide[this.now]).height(38).borderRadius(20).backgroundColor(this.pal.link)
        .margin({ left: this.wide.slice(0, this.now).reduce((n: number, x: number): number => n + x, 0) })
        .animation({ duration: 260, curve: std() })
      Row() {
        ForEach(this.words, (w: string, i: number) => {
          Text(w).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.now === i ? this.pal.onInk : this.pal.ink).width(this.wide[i]).height(38)
            .textAlign(TextAlign.Center).onClick(() => this.pick(i))
        }, (w: string) => w)
      }
    }.padding(4).borderRadius(24).backgroundColor(this.pal.soft)
  }
}
