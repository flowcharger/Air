// Everything that lies over the page: questions, permission requests, lists, bars and an extension's pop-up (PromptUi.kt, SitePrompt.kt, ExtensionPrompt.kt, Translate.kt).
import { findLang, LANGS, Lang } from '../core/Engines';
import { Login } from '../core/Logins';
import { hostOf, trimWww } from '../core/Urls';
import { Air } from '../model/Air';
import { ExtView } from '../model/Extensions';
import { Tab } from '../model/Tab';
import { Ask, Bar, Check, Drop, Field, MenuEntry, Pal, Sheet, SiteAsk, Ui } from '../model/Ui';
import { Sys } from '../native/Sys';
import { ExtWeb } from '../web/TabWeb';
import { arrive, Ic, IcBtn, Pill, Radio1, Tick } from './Kit';

/** How dialogs come in: up a little, and growing into place. */
function rise(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY.animation({ duration: 240, curve: Curve.LinearOutSlowIn })
      .combine(TransitionEffect.translate({ y: '7%' })).combine(TransitionEffect.scale({ x: 0.95, y: 0.95 })),
    TransitionEffect.OPACITY.animation({ duration: 150 }));
}

/** A line of text to fill in: no box, only a line under it. */
@Component
struct Fill {
  field: Field = new Field('');
  @State on: boolean = false;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Column() {
      TextInput({ text: this.field.value, placeholder: this.field.hint })
        .type(this.field.secret ? InputType.Password : InputType.Normal)
        .fontSize(18).height(43).fontColor(this.pal.ink).placeholderColor(this.pal.hint).placeholderFont({ size: 18 }).backgroundColor('#00000000').borderRadius(0)
        .padding({ left: 4, right: 4 }).caretColor(this.pal.link)
        .onFocus(() => {
          this.on = true;
        })
        .onBlur(() => {
          this.on = false;
        })
        .onChange((v: string) => {
          this.field.value = v;
        })
      Row().width('100%').height(this.on ? 2 : 1).backgroundColor(this.on ? this.pal.link : this.pal.muted)
    }.width('100%').padding({ left: 4, right: 4 }).height(47)
  }
}

/** A plain question, the way the system's own dialogs look. */
@Component
export struct AskBox {
  ask: Ask = new Ask('');
  @State chip: number = 0;
  @State ticks: boolean[] = [];
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;

  aboutToAppear(): void {
    this.chip = this.ask.chip;
    this.ticks = this.ask.checks.map((c: Check): boolean => c.on);
  }

  @Builder
  word(text: string, v: number) {
    Text(text).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).textAlign(TextAlign.Center).height(48)
      .constraintSize({ minWidth: 72 }).padding({ left: 12, right: 12 }).onClick(() => Ui.answer(this.ask, v))
  }

  build() {
    Column() {
      Text(this.ask.title).fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.pal.dark ? '#F0F0F2' : '#111827').width('100%')
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).padding({ left: 24, right: 24, top: 18 })
      Scroll() {
        Column() {
          if (this.ask.message) {
            Text(this.ask.message).fontSize(16).fontColor(this.pal.ink).width('100%').padding({ left: 24, right: 24, top: 12, bottom: 4 })
          }
          if (this.ask.fields.length > 0) {
            Column() {
              ForEach(this.ask.fields, (f: Field) => {
                Fill({ field: f })
              }, (f: Field, i: number) => `${i}${f.hint}`)
            }.padding({ left: 22, right: 22, top: 8 })
          }
          if (this.ask.chips.length > 0) {
            Row({ space: 8 }) {
              ForEach(this.ask.chips, (c: string, i: number) => {
                Text(c).fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.chip === i ? this.pal.onInk : this.pal.ink).height(36).layoutWeight(1)
                  .textAlign(TextAlign.Center).backgroundColor(this.chip === i ? this.pal.ink : this.pal.soft).borderRadius(18).onClick(() => {
                    this.chip = i;
                    this.ask.chip = i;
                  })
              }, (c: string) => c)
            }.width('100%').padding({ left: 20, right: 28, top: 8, bottom: 6 })
          }
          if (this.ask.checks.length > 0) {
            Column() {
              ForEach(this.ask.checks, (c: Check, i: number) => {
                Tick({ on: this.ticks[i], text: c.label, tint: this.pal.dark ? '#80CBC4' : '#00897B', act: () => {
                  c.on = !c.on;
                  this.ticks[i] = c.on;
                } })
              }, (c: Check) => c.label)
            }.padding({ left: 20, right: 20 })
          }
        }.width('100%')
      }.scrollBar(BarState.Off).flexShrink(1)

      Row() {
        if (this.ask.extra) {
          this.word(this.ask.extra, 2)
        }
        Blank()
        if (this.ask.cancel) {
          this.word(this.ask.cancel, 0)
        }
        this.word(this.ask.ok, 1)
      }.width('100%').height(56).padding({ left: 12, right: 12 })
    }
    .width(this.wide >= 600 ? this.wide * 0.55 - 28 : this.wide * 0.95 - 28).constraintSize({ maxHeight: this.high * 0.9 }).borderRadius(24)
    .backgroundColor(this.pal.white).transition(rise())
  }
}

/** What an extension wants to be able to do, before it is added. */
@Component
export struct ExtensionBox {
  ask: Ask = new Ask('');
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;

  build() {
    Column() {
      Row({ space: 16 }) {
        Stack() {
          if (this.ask.icon) {
            Image(this.ask.icon).width('100%').height('100%').objectFit(ImageFit.Contain).alt($r('app.media.ic_extension'))
          } else {
            Ic({ src: $r('app.media.ic_extension'), sz: 36 })
          }
        }.width(64).height(64).padding(8).borderRadius(18).backgroundColor(this.pal.shade)

        Column({ space: 3 }) {
          Text(this.ask.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
          if (this.ask.message) {
            Text(this.ask.message).fontSize(12.5).fontColor(this.pal.muted)
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%')

      Text(this.ask.tag).fontSize(12.5).fontWeight(FontWeight.Bold).fontColor(this.ask.danger ? (this.pal.dark ? '#FFC46B' : '#9A5B00') :
        (this.pal.dark ? '#7FD6A8' : '#1F7A4D')).backgroundColor(this.ask.danger ? '#33FFB020' : '#3330C080').borderRadius(14)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 }).margin({ top: 16 }).alignSelf(ItemAlign.Start)

      if (this.ask.lines.length > 0) {
        Text('It will be able to').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).width('100%').margin({ top: 16, bottom: 4 })
        Scroll() {
          Column() {
            ForEach(this.ask.lines, (l: string, i: number) => {
              Row({ space: 12 }) {
                Row().width(9).height(9).borderRadius(4.5).backgroundColor(this.ask.strong[i] ? '#E59A1A' : '#2E9E6B')
                Text(l).fontSize(14.5).fontColor(this.pal.ink).layoutWeight(1)
              }.width('100%').padding({ top: 7, bottom: 7 })
            }, (l: string) => l)
          }
        }.scrollBar(BarState.Off).flexShrink(1)
      }
      Text('Only add extensions you trust. You can remove or switch it off any time in Extensions.').fontSize(12).fontColor(this.pal.muted)
        .width('100%').margin({ top: 14 })
      Row({ space: 8 }) {
        Blank()
        Pill({ text: 'Cancel', face: 'plain', side: 18, tall: 41, act: () => Ui.answer(this.ask, 0) })
        Pill({ text: this.ask.ok, tall: 41, act: () => Ui.answer(this.ask, 1) })
      }.width('100%').margin({ top: 16 })
    }
    .width(this.wide >= 600 ? 480 : this.wide * 0.92).constraintSize({ maxHeight: this.high * 0.9 })
    .padding({ left: 24, right: 24, top: 24, bottom: 18 }).borderRadius(30).backgroundColor(this.pal.white).transition(rise())
  }
}

/** Name and colour of a tab group. */
@Component
export struct GroupBox {
  ask: Ask = new Ask('');
  @State chip: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;

  aboutToAppear(): void {
    this.chip = this.ask.chip;
  }

  build() {
    Column() {
      Text(this.ask.title).fontSize(22).fontColor(this.pal.ink).width('100%')
      Text(this.ask.message).fontSize(14).fontColor(this.pal.muted).width('100%').margin({ top: 8 })
      Text('Title').fontSize(13).fontColor(this.pal.link).width('100%').margin({ top: 22 })
      TextInput({ text: this.ask.fields[0].value }).fontSize(17).height(39).fontColor(this.pal.ink).backgroundColor('#00000000').borderRadius(0)
        .padding({ left: 0, right: 0 }).caretColor(this.pal.link).maxLength(60).onChange((v: string) => {
          this.ask.fields[0].value = v;
        }).onSubmit(() => Ui.answer(this.ask, 1))
      Row().width('100%').height(2).backgroundColor(this.pal.link)
      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.ask.swatches, (c: string, i: number) => {
            Row().width(32).height(32).borderRadius(16).backgroundColor(c).border({ width: this.chip === i ? 3 : 0, color: this.pal.ink })
              .scale({ x: this.chip === i ? 0.92 : 1, y: this.chip === i ? 0.92 : 1 }).onClick(() => {
                this.chip = i;
                this.ask.chip = i;
              })
          }, (c: string) => c)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start).margin({ top: 26 })

      Row() {
        if (this.ask.extra) {
          Text(this.ask.extra).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).padding({ top: 10, bottom: 10, right: 10 })
            .onClick(() => Ui.answer(this.ask, 2))
        }
        if (this.ask.more) {
          Text(this.ask.more).fontSize(15).fontWeight(FontWeight.Bold).fontColor(Pal.RED).padding(10).onClick(() => Ui.answer(this.ask, 3))
        }
        Blank()
        Text(this.ask.ok).fontSize(15.5).fontColor(this.pal.ink).height(44).padding({ left: 24, right: 24 }).borderRadius(22)
          .textAlign(TextAlign.Center).backgroundColor('#55' + this.pal.link.substring(1)).onClick(() => Ui.answer(this.ask, 1))
      }.width('100%').margin({ top: 24 })
    }.width(Math.min(420, this.wide * 0.92)).padding({ left: 26, right: 26, top: 24, bottom: 20 }).borderRadius(28).backgroundColor(this.pal.white)
    .transition(rise())
  }
}

/** One saved sign-in. */
@Component
export struct LoginBox {
  ask: Ask = new Ask('');
  @State open: boolean = false;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;

  private login(): Login {
    return this.ask.about as Login;
  }

  private copy(text: string): void {
    Sys.copy(text, true);
    Sys.toast('Copied');
  }

  @Builder
  word(text: string, act: () => void) {
    Text(text).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Pal.SKY).padding({ left: 10, right: 10, top: 8, bottom: 8 }).onClick(() => act())
  }

  @Builder
  line(label: string, value: string) {
    Text(label).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).width('100%').margin({ top: 14 })
    Row() {
      Text(value).fontSize(16).fontColor(this.pal.ink).layoutWeight(1)
      if (label === 'Username' && this.login().username) {
        this.word('Copy', () => this.copy(this.login().username))
      }
      if (label === 'Password') {
        this.word(this.open ? 'Hide' : 'Show', async () => {
          if (this.open || await Sys.unlock('Show this saved password')) {
            this.open = !this.open;
          }
        })
        this.word('Copy', async () => {
          if (await Sys.unlock('Copy this saved password')) {
            this.copy(this.login().password);
          }
        })
      }
    }.width('100%').constraintSize({ minHeight: 35 })
  }

  build() {
    Column() {
      Text(this.ask.title).fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.pal.ink).width('100%').padding({ left: 24, right: 24, top: 18 })
      Column() {
        this.line('Website', this.login().origin)
        this.line('Username', this.login().username ? this.login().username : '(no username)')
        this.line('Password', this.open ? this.login().password : '••••••••••')
      }.width('100%').padding({ left: 24, right: 14 })

      Row() {
        Text('Delete').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).height(48).padding({ left: 12, right: 12 })
          .onClick(() => Ui.answer(this.ask, 2))
        Blank()
        Text('Done').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).height(48).padding({ left: 12, right: 12 })
          .onClick(() => Ui.answer(this.ask, 1))
      }.width('100%').height(56).padding({ left: 12, right: 12 }).margin({ top: 6 })
    }.width(this.wide >= 600 ? this.wide * 0.55 - 28 : this.wide * 0.95 - 28).borderRadius(24).backgroundColor(this.pal.white).transition(rise())
  }
}

/** From which language, into which. */
@Component
export struct TranslateBox {
  ask: Ask = new Ask('');
  @State from: string = '';
  @State into: string = 'en';
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;

  private tab(): Tab {
    return this.ask.about as Tab;
  }

  private found(): string {
    return this.tab().lang.split('-')[0].toLowerCase();
  }

  aboutToAppear(): void {
    this.from = LANGS.some((l: Lang) => l.code === this.found()) ? this.found() : '';
    this.into = Air.prefs.language ? Air.prefs.language : Air.browser.systemLanguage();
  }

  private list(from: boolean): void {
    const l: MenuEntry[] = from ? [new MenuEntry('Detect language', () => {
      this.from = '';
    }, '', '', this.from === '')] : [];
    LANGS.forEach((x: Lang) => {
      l.push(new MenuEntry(x.english, () => {
        if (from) {
          this.from = x.code;
        } else {
          this.into = x.code;
        }
      }, '', '', (from ? this.from : this.into) === x.code));
    });
    Ui.show(from ? 'From' : 'To', l);
  }

  @Builder
  side(label: string, value: string, act: () => void) {
    Column({ space: 2 }) {
      Text(label).fontSize(11.5).fontColor(this.pal.muted)
      Text(value).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding({ left: 14, right: 14, top: 10, bottom: 11 }).borderRadius(18)
    .backgroundColor(this.pal.soft).onClick(() => act())
  }

  build() {
    Column() {
      Row({ space: 14 }) {
        Stack() {
          Ic({ src: $r('app.media.ic_globe'), sz: 22 })
        }.width(44).height(44).borderRadius(22).backgroundColor(this.pal.mint)

        Column({ space: 2 }) {
          Text(this.ask.title).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.pal.ink)
          Text(trimWww(hostOf(this.tab().url))).fontSize(13).fontColor(this.pal.muted)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%')

      Row({ space: 8 }) {
        this.side('From', findLang(this.from)?.english ?? 'Detect', () => this.list(true))
        Text('⇄').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.link).width(40).height(40).borderRadius(20).textAlign(TextAlign.Center)
          .backgroundColor(this.pal.soft).accessibilityText('Swap').onClick(() => {
            if (this.from) {
              const x = this.from;
              this.from = this.into;
              this.into = x;
            }
          })
        this.side('To', findLang(this.into)?.english ?? this.into, () => this.list(false))
      }.width('100%').margin({ top: 20 })

      Row({ space: 6 }) {
        Blank()
        Pill({ text: 'Cancel', face: 'plain', tall: 40, act: () => Ui.answer(this.ask, 0) })
        Pill({ text: 'Translate', tall: 40, act: () => {
          const t = this.tab();
          t.from = this.from;
          t.into = this.into;
          Ui.answer(this.ask, 1);
          Air.browser.translate(t);
        } })
      }.width('100%').margin({ top: 18 })
      Text('Uses Google Translate: the text of the page is sent to Google.').fontSize(12.5).fontColor(this.pal.muted).textAlign(TextAlign.Center).width('100%').margin({ top: 10 })
    }.width(this.wide >= 600 ? 440 : this.wide * 0.92).padding({ left: 22, right: 22, top: 22, bottom: 18 }).borderRadius(28)
    .backgroundColor(this.pal.white).transition(rise())
  }
}

/** The first start: the language websites are asked for. Always dark. */
@Component
export struct FirstRun {
  ask: Ask = new Ask('');
  @State chosen: string = 'en';
  @State turn: number = 0;
  @StorageProp('top') top: number = 0;
  @StorageProp('bottom') bottom: number = 0;
  @StorageProp('width') wide: number = 360;

  aboutToAppear(): void {
    this.chosen = Air.prefs.language ? Air.prefs.language : Air.browser.systemLanguage();
  }

  @Builder
  orb() {
    Stack() {
      Circle({ width: 104, height: 104 }).fillOpacity(0).stroke('#8A8FFF').strokeWidth(2).strokeDashArray([7, 9]).rotate({ angle: this.turn * 360 })
        .animation({ duration: 14000, iterations: -1, curve: Curve.Linear })
      Circle({ width: 84, height: 84 }).fillOpacity(0).stroke('#8A8FFF').strokeWidth(2).strokeDashArray([3, 12]).rotate({ angle: this.turn * -360 })
        .animation({ duration: 9000, iterations: -1, curve: Curve.Linear })
      Stack() {
        Ic({ src: $r('app.media.ic_globe'), sz: 28, tint: '#FFFFFF' })
      }.width(58).height(58).borderRadius(29).backgroundColor('#6C71F5')
    }.width(112).height(112).onAppear(() => {
      this.turn = 1;
    })
  }

  @Builder
  card(l: Lang) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text(l.native).fontSize(18).fontWeight(FontWeight.Bold).fontColor('#EAF0FF').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(l.english).fontSize(12.5).fontColor('#8D9BB8').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (this.chosen === l.code) {
        Stack() {
          Ic({ src: $r('app.media.ic_check'), sz: 14, tint: '#FFFFFF' })
        }.width(22).height(22).borderRadius(11).backgroundColor('#6C71F5')
      }
    }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).borderRadius(18)
    .backgroundColor(this.chosen === l.code ? '#22233A' : '#1B1B1E')
    .border({ width: this.chosen === l.code ? 2 : 1, color: this.chosen === l.code ? '#8A8FFF' : '#2AFFFFFF' }).onClick(() => {
      this.chosen = l.code;
    })
  }

  build() {
    Scroll() {
      Column() {
        this.orb()
        Text(this.ask.title).fontSize(28).fontWeight(FontWeight.Bold).fontColor('#EAF0FF').margin({ top: 20 })
        Text('Websites will be asked for this language, so they stop guessing from where you are. Pages that are still in another language ' +
          'can be translated by Air.').fontSize(14).fontColor('#8D9BB8').textAlign(TextAlign.Center).margin({ top: 8, bottom: 22 })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(LANGS, (l: Lang) => {
            Column() {
              this.card(l)
            }.width(this.wide >= 700 ? '33.33%' : '50%').padding(5)
          }, (l: Lang) => l.code)
        }.width(Math.min(640, this.wide - 32) + 10).margin({ top: -5 })

        Button({ type: ButtonType.Capsule }) {
          Text('Continue').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        }.width('100%').height(51).margin({ top: 12 }).backgroundColor('#6C71F5').onClick(() => {
          Air.prefs.language = this.chosen;
          Air.browser.applySettings();
          Ui.answer(this.ask, 1);
        })
        if (!this.ask.must) {
          Text('Cancel').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#8D9BB8').padding(14).onClick(() => Ui.answer(this.ask, 0))
        }
      }.width('100%').constraintSize({ maxWidth: 672 }).padding({ left: 16, right: 16, top: 36 + this.top, bottom: 28 + this.bottom })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).backgroundColor('#101012')
  }
}

export function askLanguage(first: boolean): void {
  const a = new Ask(first ? 'Choose your language' : 'Language');
  a.must = first;
  a.kind = 'language';
  Ui.ask(a);
}

/** A site wants something. Under the address bar, so it is clear who asks. */
@Component
export struct SiteAskBox {
  ask: SiteAsk | null = null;
  @State remember: boolean = true;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;

  @Builder
  button(text: string, main: boolean) {
    Text(text).fontSize(14.5).fontWeight(FontWeight.Bold).fontColor(main ? '#FFFFFF' : this.pal.ink).height(38).padding({ left: 20, right: 20 })
      .borderRadius(19).backgroundColor(main ? this.pal.link : this.pal.soft)
      .onClick(() => Ui.answerSite(this.ask as SiteAsk, main, this.remember))
  }

  build() {
    Column() {
      if (this.ask) {
        Text((this.ask.host ? trimWww(this.ask.host) : 'This site') + ' wants to').fontSize(14).fontColor(this.pal.muted).width('100%')
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 12 }) {
          Ic({ src: this.ask.icon, sz: 22 })
          Text(this.ask.what).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).layoutWeight(1)
        }.width('100%').margin({ top: 12 })
        Tick({ on: this.remember, text: 'Remember my choice', letters: 13.5, tall: 32, act: () => {
          this.remember = !this.remember;
        } }).margin({ top: 6 })
        Row({ space: 8 }) {
          Blank()
          this.button('Block', false)
          this.button('Allow', true)
        }.width('100%').margin({ top: 10 })
      }
    }.width(Math.min(340, this.wide - 8)).padding({ left: 18, right: 18, top: 16, bottom: 12 }).borderRadius(14).backgroundColor(this.pal.white)
    .border({ width: 1, color: this.pal.line }).shadow({ radius: 16, color: '#40000000', offsetY: 4 }).transition(arrive(0, -5, 0.98, 160))
  }
}

/** A list in the middle of the screen: a link's menu, choices, tab groups. */
@Component
export struct SheetBox {
  sheet: Sheet | null = null;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @StorageProp('height') high: number = 780;

  private groups(): boolean {
    return this.sheet !== null && this.sheet.groups;
  }

  private choices(): boolean {
    return this.sheet !== null && this.sheet.entries.some((e: MenuEntry) => e.checked);
  }

  private press(e: MenuEntry): void {
    Ui.sheet = null;
    Ui.bump();
    e.run();
  }

  @Builder
  row(e: MenuEntry) {
    Row({ space: 14 }) {
      if (this.groups()) {
        Row().width(16).height(16).borderRadius(8).backgroundColor(typeof e.icon === 'string' && e.icon ? e.icon : '#00000000')
      } else if (this.choices()) {
        Radio1({ on: e.checked, sz: 20 })
      }
      Column({ space: 2 }) {
        Text(e.label).fontSize(16).fontColor(this.groups() ? this.pal.ink : this.pal.dark ? '#FFFFFF' : '#DE000000').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (e.sub) {
          Text(e.sub).fontSize(14).fontColor(this.pal.muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').height(e.sub ? 60 : 48).padding({ left: this.groups() ? 14 : 24, right: this.groups() ? 14 : 24 }).borderRadius(this.groups() ? 14 : 0)
    .onClick(() => this.press(e))
  }

  build() {
    Column() {
      if (this.sheet?.title) {
        Text(this.sheet.title).fontSize(this.groups() ? 21 : 20).fontWeight(this.groups() ? FontWeight.Normal : FontWeight.Medium)
          .fontColor(this.pal.ink).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          .padding({ left: this.groups() ? 14 : 24, right: this.groups() ? 14 : 24, top: this.groups() ? 0 : 10, bottom: this.groups() ? 10 : 8 })
      }
      Scroll() {
        Column() {
          ForEach(this.sheet ? this.sheet.entries : [], (e: MenuEntry) => {
            this.row(e)
          }, (e: MenuEntry, i: number) => i + e.label)
        }
      }.scrollBar(BarState.Off).flexShrink(1)
    }.width(this.groups() ? Math.min(360, this.wide) : this.wide - 28).constraintSize({ maxHeight: this.high - 80 })
    .padding(this.groups() ? { left: 10, right: 10, top: 18, bottom: 12 } : { top: 8, bottom: 8 })
    .borderRadius(this.groups() ? 28 : 24).clip(true).backgroundColor(this.pal.white).transition(rise())
  }
}

/** A small list under the row or button that was pressed. */
@Component
export struct DropBox {
  drop: Drop = new Drop(0, 0, []);
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('height') high: number = 780;

  private tall(): number {
    return Math.min(this.high - 40, this.drop.entries.length * 46 + 12);
  }

  build() {
    Scroll() {
      Column() {
        ForEach(this.drop.entries, (e: MenuEntry) => {
          Row() {
            Text(e.label).fontSize(15).fontWeight(e.checked ? FontWeight.Bold : FontWeight.Normal).fontColor(this.pal.ink).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (e.checked) {
              Text('✓').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.pal.link)
            }
          }.width('100%').height(46).padding({ left: 14, right: 14 }).borderRadius(12).onClick(() => {
            Ui.drop = null;
            Ui.bump();
            e.run();
          })
        }, (e: MenuEntry, i: number) => i + e.label)
      }
    }.width(230).height(this.tall()).padding(6).borderRadius(18).backgroundColor(this.pal.white).border({ width: 1, color: this.pal.line })
    .scrollBar(BarState.Off).shadow({ radius: 24, color: '#40000000', offsetY: 8 })
    .position({ x: this.drop.x, y: Math.max(20, Math.min(this.drop.y, this.high - this.tall() - 20)) }).transition(arrive(0, -5, 0.98, 160))
  }
}

/** Offers to translate. Air on Android does it on the phone and never has to ask; here the text goes out, so it does. */
@Component
export struct BarBox {
  bar: Bar | null = null;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;

  build() {
    Column() {
      Row({ space: 12 }) {
        if (this.bar) {
          Ic({ src: this.bar.icon, sz: 22 })
        }
        Text(this.bar?.text).fontSize(14).fontColor(this.pal.ink).layoutWeight(1).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')

      Row({ space: 8 }) {
        Blank()
        ForEach(this.bar ? this.bar.actions : [], (e: MenuEntry, i: number) => {
          Pill({ text: e.label, face: i === (this.bar ? this.bar.actions.length : 0) - 1 ? 'main' : 'soft', tall: 38, letters: 14.5, side: 18, act: () => e.run() })
        }, (e: MenuEntry, i: number) => i + e.label)
      }.width('100%').margin({ top: 12 })
    }.width(Math.min(420, this.wide - 16)).padding({ left: 18, right: 18, top: 16, bottom: 12 }).borderRadius(14).backgroundColor(this.pal.white)
    .border({ width: 1, color: this.pal.line }).shadow({ radius: 16, color: '#40000000', offsetY: 4 }).transition(arrive(0, 8, 1, 180))
  }
}

/** On a Chrome Web Store page: takes the place of the store's own button, which only works in Chrome. */
@Component
export struct StoreBar {
  id0: string = '';
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  build() {
    Row({ space: 12 }) {
      Ic({ src: $r('app.media.ic_extension'), sz: 24, tint: this.pal.link })
      Text(this.r(Air.ext.busy) ? this.r(Air.ext.busy) : this.r(Air.ext.meta(this.id0)) ? 'This extension is in Air' : 'Use this extension in Air')
        .fontSize(14.5).fontColor(this.pal.ink).layoutWeight(1).maxLines(2)
      if (this.r(Air.ext.busy)) {
        LoadingProgress().width(28).height(28).color(this.pal.link)
      } else if (!this.r(Air.ext.meta(this.id0))) {
        Pill({ text: 'Add to Air', act: () => {
          Air.ext.addFromStore(this.id0);
        } })
      } else {
        Pill({ text: 'Extensions', face: 'soft', act: () => Ui.open('extensions') })
      }
    }.width('100%').height(64).padding({ left: 16, right: 12 }).backgroundColor(this.pal.white).border({ width: { top: 1 }, color: this.pal.line })
  }
}

@Component
export struct PopupBox {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @StorageProp('width') wide: number = 360;
  @ObjectLink view: ExtView;

  build() {
    Column() {
      Row() {
        Text(this.rev >= 0 ? Air.ext.host.exts.get(this.view.ext)?.name : '').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        IcBtn({ src: $r('app.media.ic_close'), label: 'Close', icon: 18, act: () => Air.ext.closePopup() })
      }.width('100%').height(44).padding({ left: 18, right: 4 })

      Column() {
        ExtWeb({ view: this.view, popup: true })
      }.layoutWeight(1).width('100%')
    }.width(this.wide >= 600 ? 420 : '94%').height('72%').borderRadius(14).clip(true).backgroundColor(this.pal.white).border({ width: 1, color: this.pal.line })
    .shadow({ radius: 24, color: '#40000000', offsetY: 8 }).onClick(() => {})
  }
}
