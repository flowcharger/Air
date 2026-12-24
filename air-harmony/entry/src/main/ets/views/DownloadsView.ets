// Downloads: search, All/Images/Pages/Other, grouped by day (DownloadsPage.kt).
import statvfs from '@ohos.file.statvfs';
import { bytesText, dayText } from '../core/Text';
import { extOf, hostOf, trimWww } from '../core/Urls';
import { Air } from '../model/Air';
import { DlRecord, DlState } from '../model/Downloads';
import { Ask, Field, MenuEntry, Pal, Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Sys } from '../native/Sys';
import { Empty, Ic, IcBtn } from './Kit';
import { SearchBox } from './Library';
import { clearDownloads } from './Settings';

class Day {
  readonly name: string;
  readonly list: DlRecord[] = [];

  constructor(name: string) {
    this.name = name;
  }
}

function kindOf(d: DlRecord): number {
  const e = extOf(d.name);
  if (d.mime.startsWith('image/') || ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic', 'svg', 'avif'].includes(e)) {
    return 1;
  }
  return ['html', 'htm', 'mht', 'mhtml', 'pdf'].includes(e) ? 2 : 3;
}

@Component
export struct DownloadsPage {
  @StorageProp('rev') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  @State query: string = '';
  @State kind: number = 0;
  private spot: Area | null = null;

  private r<T>(v: T): T {
    return this.rev >= 0 ? v : v;
  }

  private days(): Day[] {
    const q = this.query.trim().toLowerCase();
    const l: Day[] = [];
    Air.downloads.list.forEach((d: DlRecord) => {
      if ((this.kind === 0 || kindOf(d) === this.kind) && (!q || (d.name + ' ' + hostOf(d.url)).toLowerCase().includes(q))) {
        const name = dayText(d.time, Date.now());
        if (l.length === 0 || l[l.length - 1].name !== name) {
          l.push(new Day(name));
        }
        l[l.length - 1].list.push(d);
      }
    });
    return this.r(l);
  }

  private used(): number {
    return this.r(Air.downloads.list.reduce((n: number, d: DlRecord): number => n + d.received, 0));
  }

  private state(d: DlRecord): string {
    const host = d.isPrivate ? '' : trimWww(hostOf(d.url));
    const tail = host ? ' • ' + host : '';
    if (d.danger) {
      return 'Air Sentinel: ' + d.danger;
    }
    if (d.state === DlState.FAILED) {
      return (d.error ? d.error : 'Failed') + tail;
    }
    if (d.state === DlState.DONE) {
      return bytesText(d.received) + tail;
    }
    const size = d.total > 0 ? `${bytesText(d.received)} of ${bytesText(d.total)}` : d.received > 0 ? bytesText(d.received) : 'Waiting to download';
    return (d.state === DlState.PAUSED ? 'Paused • ' : '') + size + tail;
  }

  private more(d: DlRecord): void {
    const m = Air.downloads;
    const l: MenuEntry[] = [];
    const copy = new MenuEntry('Copy download link', () => {
      Sys.copy(d.url);
      Sys.toast('Copied');
    });
    if (d.state === DlState.DONE) {
      l.push(new MenuEntry('Open', () => {
        m.open(d);
      }), new MenuEntry('Share', () => {
        m.share(d);
      }), new MenuEntry('Save to Files', () => {
        m.saveTo(d);
      }), copy, new MenuEntry('Delete file', () => {
        m.remove(d, true);
        Ui.bump();
      }));
    } else if (d.state === DlState.FAILED) {
      l.push(new MenuEntry('Try again', () => m.resume(d)), copy, new MenuEntry('Remove from list', () => {
        m.remove(d, true);
        Ui.bump();
      }));
    } else {
      l.push(d.state === DlState.PAUSED ? new MenuEntry('Go on', () => m.resume(d)) : new MenuEntry('Pause', () => m.pause(d)),
        new MenuEntry('Cancel download', () => m.cancel(d)), copy);
    }
    if (this.spot) {
      Ui.hang(this.spot, l, 0);
    }
  }

  private paste(): void {
    const a = new Ask('Download from a link');
    a.fields = [new Field('https://…')];
    a.ok = 'Download';
    a.done = (v: number) => {
      const u = a.fields[0].value.trim();
      if (v === 1 && u) {
        Air.downloads.start(/^https?:\/\//i.test(u) ? u : 'https://' + u);
      }
    };
    Ui.ask(a);
  }

  @Builder
  filter(i: number, label: string, icon: Resource) {
    Row({ space: 8 }) {
      Ic({ src: this.kind === i ? $r('app.media.ic_check') : icon, sz: 18 })
      Text(label).fontSize(15).fontColor(this.pal.ink).fontWeight(this.kind === i ? FontWeight.Bold : FontWeight.Normal)
    }.height(40).padding({ left: 12, right: 16 }).borderRadius(12).backgroundColor(this.kind === i ? this.pal.mint : '#00000000')
    .border({ width: this.kind === i ? 0 : 1, color: this.pal.dark ? '#33FFFFFF' : '#33000000' }).onClick(() => {
      this.kind = i;
    })
  }

  private press(d: DlRecord): void {
    if (d.state === DlState.DONE) {
      Air.downloads.open(d);
    } else if (d.state !== DlState.RUNNING) {
      Air.downloads.resume(d);
    }
  }

  @Builder
  row(d: DlRecord) {
    Row({ space: 14 }) {
      Stack() {
        Ic({ src: kindOf(d) === 2 ? $r('app.media.ic_globe') : $r('app.media.ic_file'), sz: 22 })
      }.width(44).height(44).borderRadius(22).backgroundColor(this.pal.soft)

      Column() {
        Text(this.r(d.name)).fontSize(16).fontColor(this.pal.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.r(this.state(d))).fontSize(13).fontColor(this.r(d.danger) ? Pal.RED : this.pal.muted).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 3 })
        if (this.r(d.state === DlState.RUNNING || d.state === DlState.PAUSED)) {
          Stack({ alignContent: Alignment.Start }) {
            Row().width('100%').height(5).borderRadius(3).backgroundColor(this.pal.line)
            Row().width(this.r(`${d.total > 0 ? Math.min(100, d.received / d.total * 100) : 0}%`)).height(5).borderRadius(3).backgroundColor(Pal.SKY)
          }.width('100%').margin({ top: 8 })
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)

      IcBtn({ src: $r('app.media.ic_more'), label: 'More actions', sz: 44, icon: 22, at: (a: Area) => {
        this.spot = a;
      }, act: () => this.more(d) })
    }.width('100%').padding({ left: 2, top: 8, bottom: 8 }).onClick(() => this.press(d))
  }

  /** Pictures that have arrived show themselves. */
  @Builder
  picture(d: DlRecord) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image('file://' + d.file).width('100%').height(170).objectFit(ImageFit.Cover).autoResize(true)
        Stack() {
          IcBtn({ src: $r('app.media.ic_more'), label: 'More actions', sz: 36, icon: 18, tint: '#FFFFFF', at: (a: Area) => {
            this.spot = a;
          }, act: () => this.more(d) })
        }.borderRadius(18).backgroundColor('#66000000').margin({ top: 6, right: 6 })
      }.width('100%').height(170).borderRadius(16).clip(true).backgroundColor(this.pal.soft)

      Text(this.r(d.name)).fontSize(13).fontColor(this.pal.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: 6 })
      Text(this.r(bytesText(d.received))).fontSize(12).fontColor(this.pal.muted).margin({ top: 2 })
    }.alignItems(HorizontalAlign.Start).padding({ left: 4, right: 4, bottom: 10 }).width('50%').onClick(() => this.press(d))
  }

  private tiles(l: DlRecord[]): DlRecord[] {
    return this.r(l.filter((d: DlRecord) => kindOf(d) === 1 && d.state === DlState.DONE));
  }

  private lines(l: DlRecord[]): DlRecord[] {
    return this.r(l.filter((d: DlRecord) => kindOf(d) !== 1 || d.state !== DlState.DONE));
  }

  private room(): string {
    try {
      return bytesText(statvfs.getTotalSizeSync(Files.root));
    } catch (e) {
      return '';
    }
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          Text('Downloads').fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).layoutWeight(1)
          IcBtn({ src: $r('app.media.ic_plus'), label: 'Download from a link', sz: 44, icon: 22, act: () => this.paste() })
          IcBtn({ src: $r('app.media.ic_tune'), label: 'Download settings', sz: 44, icon: 22, act: () => Ui.open('settings', 'downloads') })
        }.width('100%').padding({ top: 4, bottom: 10 })

        SearchBox({ hint: 'Search your downloads', tall: 54, letters: 16, side: 22, change: (v: string) => {
          this.query = v;
        } })
        Row() {
          Text(`Using ${bytesText(this.used())}` + (this.room() ? ` of ${this.room()}` : '')).fontSize(13).fontColor(this.pal.muted).layoutWeight(1)
          Text('Clear all').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .onClick(() => {
              clearDownloads();
            })
        }.width('100%').margin({ top: 12 })

        Scroll() {
          Row({ space: 8 }) {
            this.filter(0, 'All', $r('app.media.ic_download'))
            this.filter(1, 'Images', $r('app.media.ic_image'))
            this.filter(2, 'Pages', $r('app.media.ic_globe'))
            this.filter(3, 'Other', $r('app.media.ic_file'))
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start).margin({ top: 10, bottom: 6 })

        if (this.days().length === 0) {
          Empty({ gap: 48, text: this.r(Air.downloads.list.length) === 0 ? 'Files you download will appear here.' : 'No downloads match.' })
        }
        ForEach(this.days(), (g: Day) => {
          Text(g.name).fontSize(16).fontColor(this.pal.ink).width('100%').padding({ left: 2, right: 2, top: 22, bottom: 8 })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.tiles(g.list), (d: DlRecord) => {
              this.picture(d)
            }, (d: DlRecord) => String(d.id))
          }.width('100%')
          ForEach(this.lines(g.list), (d: DlRecord) => {
            this.row(d)
          }, (d: DlRecord) => String(d.id))
        }, (g: Day) => g.name + g.list.map((d: DlRecord): string => `${d.id}:${d.state === DlState.DONE}`).join(','))
      }.width('100%').constraintSize({ maxWidth: 640 }).padding({ left: 16, right: 16, top: 4, bottom: 32 })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
  }
}
