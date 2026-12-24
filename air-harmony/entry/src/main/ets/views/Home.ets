// The start page: wallpaper, sponsor and news (buildHome, News.kt, ThemeBg).
import { ago } from '../core/Text';
import { NEWS_SOURCES, NewsSource, Story } from '../core/Feed';
import { Air } from '../model/Air';
import { News, Sponsor, Sponsors } from '../model/Feeds';
import { Pal, Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Sys } from '../native/Sys';
import { open } from './Chrome';
import { Pill } from './Kit';

const GLASS = '#CC2E3140';
const GLASS_TEXT = '#FFFFFF';
const GLASS_MUTED = '#B9BDCB';
const LIGHT: string[] = ['', '#FFF1CC', '#FBE0E8', '#DDEBD8', '#D8ECFA'];
const LIGHT_END: string[] = ['', '#FBFAF4', '#FBF6F7', '#F4F6EF', '#F3F8FC'];
const DARK: string[] = ['', '#2A2306', '#2C1A20', '#1F2A22', '#182534'];

export function picturePath(): string {
  return `${Files.root}/theme_bg.jpg`;
}

/** Behind the start page and the tab view. */
@Component
export struct Wallpaper {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private colors(): [string, number][] {
    const i = this.r(Air.prefs.bgPreset);
    if (i === 0) {
      return [[this.pal.bg, 0], [this.pal.bg, 1]];
    }
    return this.pal.dark ? [[DARK[i], 0], ['#161618', 1]] : [[LIGHT[i], 0], [LIGHT_END[i], 1]];
  }

  private fit(): ImageFit {
    const f = this.r(Air.prefs.bgFit);
    return f === 0 ? ImageFit.Contain : f === 1 ? ImageFit.Cover : f === 2 ? ImageFit.Fill : ImageFit.None;
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').linearGradient({ angle: 180, colors: this.colors() })
      if (this.r(Air.prefs.bgPicture)) {
        // The number makes a newly picked picture replace the old one of the same name.
        Image(`file://${picturePath()}?${this.r(Ui.picture)}`).width('100%').height('100%').objectFit(this.fit()).syncLoad(false)
        Column().width('100%').height('100%').backgroundColor('#000000').opacity(this.r(Air.prefs.bgDim) / 100)
      } else if (this.r(Air.prefs.sponsored && Sponsors.shown)) {
        Image(this.r(Sponsors.shown?.image)).width('100%').height('100%').objectFit(ImageFit.Cover)
      }
    }.width('100%').height('100%').clip(true).hitTestBehavior(HitTestMode.None)
  }
}

@Component
export struct Home {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @State room: number = 600;
  @State offer: boolean = false;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.news()) {
      News.load();
    }
  }

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private isPrivate(): boolean {
    return this.r(Air.browser.privateMode);
  }

  private news(): boolean {
    return this.r(Air.prefs.newsOn) && !this.isPrivate();
  }

  private stories(): Story[] {
    return this.r(News.stories);
  }

  private sources(): NewsSource[] {
    return this.r(NEWS_SOURCES.filter((s: NewsSource) => Air.prefs.newsSources.includes(s.id)));
  }

  @Builder
  chip(id: string, label: string) {
    Text(label).fontSize(14).fontWeight(this.r(News.only) === id ? FontWeight.Bold : FontWeight.Normal).fontColor(GLASS_TEXT)
      .backgroundColor(this.r(News.only) === id ? '#3B6FE0' : GLASS).borderRadius(17).padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .onClick(() => {
        News.only = id;
        News.mix();
      })
  }

  @Builder
  sponsor(s: Sponsor) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('SPONSORED · ' + s.name.toUpperCase()).fontSize(10.5).fontWeight(FontWeight.Bold).fontColor(this.pal.muted)
        Text(s.headline ? s.headline : s.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text(s.cta ? s.cta : 'Open').fontSize(14).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').backgroundColor(Pal.SKY).borderRadius(20)
        .padding({ left: 18, right: 18, top: 10, bottom: 10 }).onClick(() => {
          Air.browser.newTab(s.link, false);
        })
    }.width('92%').constraintSize({ maxWidth: 580 }).padding({ left: 18, right: 12, top: 12, bottom: 12 }).borderRadius(20)
    .backgroundColor(this.pal.white).border({ width: 1, color: this.pal.line }).margin({ bottom: 20 })
  }

  @Builder
  card(s: Story) {
    Column() {
      if (s.image) {
        Image(s.image).width('100%').aspectRatio(16 / 9).objectFit(ImageFit.Cover).backgroundColor('#33FFFFFF')
      }
      Column() {
        Text(s.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(GLASS_TEXT).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (s.time > 0) {
          Text(this.r(ago(s.time, Date.now()))).fontSize(13).fontColor(GLASS_MUTED).margin({ top: 6 })
        }
        Text(NEWS_SOURCES.find((x: NewsSource) => x.id === s.source)?.name ?? '').fontSize(14).fontColor(GLASS_TEXT).margin({ top: 8 })
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 18, right: 18, top: 14, bottom: 16 })
    }.width('100%').borderRadius(18).clip(true).backgroundColor(GLASS).margin({ bottom: 16 }).onClick(() => open(s.link))
  }

  @Builder
  newsList() {
    Column() {
      Row({ space: 10 }) {
        Row().width(3).height(30).borderRadius(2).backgroundColor(GLASS_TEXT)
        Text('NEWS').fontSize(28).fontWeight(FontWeight.Bold).fontColor(GLASS_TEXT)
          .textShadow({ radius: 8, color: '#99000000', offsetX: 0, offsetY: 2 })
      }.alignSelf(ItemAlign.Start).padding({ left: 2, right: 18, top: 8, bottom: 8 }).margin({ bottom: 12 })

      Scroll() {
        Row({ space: 8 }) {
          this.chip('', 'All')
          ForEach(this.sources(), (s: NewsSource) => {
            this.chip(s.id, s.name)
          }, (s: NewsSource) => s.id)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start).margin({ bottom: 12 })

      if (this.stories().length === 0) {
        Text(this.sources().length === 0 ? 'No news channels chosen. Pick some in Settings > General > News.' :
          this.r(News.loading) ? 'Loading news...' : 'Couldn\'t load the news. Check your connection.')
          .fontSize(14).fontColor(GLASS_TEXT).width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 }).borderRadius(14).backgroundColor(GLASS)
          .onClick(() => {
            News.load(true);
          })
      }
      ForEach(this.stories(), (s: Story) => {
        this.card(s)
      }, (s: Story) => s.link)
    }.width('100%').constraintSize({ maxWidth: 660 }).padding({ left: 16, right: 16, top: 8, bottom: 40 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Wallpaper()
      Scroll(this.scroller) {
        Column() {
          Column() {
            if (this.isPrivate() && Sys.api < 11) {
              Text('Private tabs keep no history. This version of HarmonyOS can\'t give them cookies of their own: they share them with your other tabs. ' +
                  'From HarmonyOS NEXT they are kept apart.')
                .fontSize(13).fontColor(this.pal.muted).textAlign(TextAlign.Center).width('84%').constraintSize({ maxWidth: 480 }).margin({ top: 24 })
            }
            Blank()
            if (this.r(Air.prefs.sponsored && !Air.prefs.bgPicture && Sponsors.shown)) {
              this.sponsor(this.r(Sponsors.shown) as Sponsor)
            }
          }.width('100%').constraintSize({ minHeight: this.room })

          if (this.news()) {
            this.newsList()
          }
        }.width('100%')
      }
      .width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
      .onAreaChange((_a: Area, b: Area) => {
        this.room = Math.max(200, Number(b.height));
      })
      .onScrollStop(() => {
        this.offer = this.scroller.currentOffset().yOffset > this.room * 0.6 && News.stale() && this.news();
      })

      if (this.offer) {
        Pill({ text: 'Load new content', letters: 14, side: 18, tall: 37, act: () => {
          this.offer = false;
          News.load(true);
          this.scroller.scrollEdge(Edge.Top);
        } }).margin({ top: 12 })
      }
    }.width('100%').height('100%')
  }
}
