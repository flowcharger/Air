// History, bookmarks and closed tabs (renderHistory, renderBookmarks, renderRecent).
import { Saved } from '../core/Library';
import { display } from '../core/Urls';
import { Air } from '../model/Air';
import { Pal, Ui } from '../model/Ui';
import { Act } from './Actions';
import { Sys } from '../native/Sys';
import { openSaved } from './Chrome';
import { Empty, IcBtn, Tick } from './Kit';

/** A list row: a heading, or a page. */
class Row1 {
  readonly head: string;
  readonly item: Saved | null;

  constructor(head: string, item: Saved | null) {
    this.head = head;
    this.item = item;
  }
}

class Rows implements IDataSource {
  private l: Row1[] = [];
  private listeners: DataChangeListener[] = [];

  set(l: Row1[]): void {
    this.l = l;
    this.listeners.forEach((x: DataChangeListener) => x.onDataReloaded());
  }

  totalCount(): number {
    return this.l.length;
  }

  getData(i: number): Row1 {
    return this.l[i];
  }

  registerDataChangeListener(x: DataChangeListener): void {
    if (this.listeners.indexOf(x) < 0) {
      this.listeners.push(x);
    }
  }

  unregisterDataChangeListener(x: DataChangeListener): void {
    this.listeners = this.listeners.filter((y: DataChangeListener) => y !== x);
  }
}

/** A round field to search in. */
@Component
export struct SearchBox {
  hint: string = '';
  tall: number = 44;
  letters: number = 15;
  side: number = 18;
  lens: boolean = false;
  text: string = '';
  change: (text: string) => void = () => {};
  @StorageProp('pal') pal: Pal = Pal.LIGHT;

  build() {
    Row({ space: 12 }) {
      if (this.lens) {
        Image($r('app.media.ic_search')).width(20).height(20).fillColor(this.pal.ink)
      }
      TextInput({ text: this.text, placeholder: this.hint }).layoutWeight(1).height(this.tall).fontSize(this.letters).fontColor(this.pal.ink)
        .placeholderColor(this.pal.hint).placeholderFont({ size: this.letters }).backgroundColor('#00000000').borderRadius(0).padding({ left: 0, right: 4 }).enterKeyType(EnterKeyType.Search)
        .onChange((v: string) => this.change(v))
    }.width('100%').height(this.tall).padding({ left: this.side, right: this.side }).borderRadius(this.tall / 2).backgroundColor(this.pal.soft)
  }
}

@Component
export struct LibraryPage {
  @StorageProp('rev') @Watch('refresh') rev: number = 0;
  @StorageProp('pal') pal: Pal = Pal.LIGHT;
  kind: string = 'history';
  @State range: number = 2;
  @State what: boolean[] = [true, true, true];
  @State count: number = 0;
  @State query: string = '';
  private rows: Rows = new Rows();
  private seen: string = '';

  aboutToAppear(): void {
    this.refresh();
  }

  private source(): Saved[] {
    const b = Air.browser;
    return this.kind === 'history' ? b.history : this.kind === 'bookmarks' ? b.bookmarks : b.closed;
  }

  private refresh(): void {
    const all = this.source();
    const mark = `${all.length}|${all.length > 0 ? all[0].url + all[0].time : ''}|${this.query}`;
    if (mark === this.seen) {
      return;
    }
    this.seen = mark;
    const q = this.query.trim().toLowerCase();
    const hits = q ? all.filter((s: Saved) => (s.title + ' ' + s.url).toLowerCase().includes(q)) : all;
    const l: Row1[] = [];
    const day = new Date();
    day.setHours(0, 0, 0, 0);
    const today = day.getTime();
    let last = '';
    hits.forEach((s: Saved) => {
      if (this.kind === 'history') {
        const h = q ? '' : s.time <= 0 ? 'Earlier' : s.time >= today ? 'Today' : s.time >= today - 86400000 ? 'Yesterday' : 'Earlier';
        if (h !== last) {
          l.push(new Row1(h, null));
          last = h;
        }
      }
      l.push(new Row1('', s));
    });
    this.count = hits.length;
    this.rows.set(l);
  }

  private press(s: Saved): void {
    if (this.kind === 'recent') {
      Ui.page = '';
      Ui.overview = false;
      Air.browser.reopenClosed(s);
    } else {
      Ui.overview = false;
      openSaved(s.url);
    }
  }

  private remove(s: Saved): void {
    if (this.kind === 'history') {
      Air.browser.removeHistory(s.url);
    } else {
      Air.browser.removeBookmark(s.url);
    }
    Ui.bump();
  }

  private wipe(): void {
    if (!this.what.includes(true)) {
      Sys.toast('Choose what to delete.');
      return;
    }
    if (this.what[0]) {
      const day = new Date();
      day.setHours(0, 0, 0, 0);
      Air.browser.clearHistory(this.range === 0 ? Date.now() - 3600000 : this.range === 1 ? day.getTime() : 0);
    }
    if (this.what[1] || this.what[2]) {
      Air.browser.clearSiteData(this.what[1], this.what[2]);
    }
    Sys.toast('Browsing data deleted.');
    Ui.bump();
  }

  @Builder
  panel() {
    Column() {
      Text('Delete browsing data').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width('100%')
      Row({ space: 8 }) {
        ForEach(['Last hour', 'Today', 'All time'], (c: string, i: number) => {
          Text(c).fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.range === i ? this.pal.onInk : this.pal.ink).height(36).layoutWeight(1)
            .textAlign(TextAlign.Center).borderRadius(18).backgroundColor(this.range === i ? this.pal.ink : this.pal.card).onClick(() => {
              this.range = i;
            })
        }, (c: string) => c)
      }.width('100%').margin({ top: 10 }).padding({ right: 8 })
      ForEach(['Browsing history', 'Cookies and site data', 'Cached images and files'], (c: string, i: number) => {
        Tick({ on: this.what[i], text: c, letters: 15, tint: this.pal.dark ? '#80CBC4' : '#00897B', act: () => {
          this.what[i] = !this.what[i];
        } })
      }, (c: string) => c)
      Text('Delete data').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).height(44).padding({ left: 26, right: 26 }).borderRadius(22)
        .backgroundColor(this.pal.card).border({ width: 1, color: this.pal.dark ? '#33FFFFFF' : '#33000000' }).alignSelf(ItemAlign.Start)
        .margin({ top: 8 }).onClick(() => this.wipe())
    }.width('100%').padding({ left: 16, right: 16, top: 14, bottom: 16 }).borderRadius(22).backgroundColor(this.pal.soft).margin({ bottom: 16 })
  }

  build() {
    List() {
      if (this.kind === 'history') {
        ListItem() {
          this.panel()
        }
        if (this.count > 0 || this.query) {
          ListItem() {
            SearchBox({ hint: 'Search history', change: (v: string) => {
              this.query = v;
              this.refresh();
            } })
          }.margin({ bottom: 6 })
        }
      }
      if (this.kind === 'bookmarks' && this.rev >= 0 && Act.web() && !Act.web()?.isPrivate) {
        ListItem() {
          Text('+ Bookmark this page').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).width('100%').height(46).borderRadius(22)
            .textAlign(TextAlign.Center).backgroundColor(this.pal.soft).margin({ bottom: 10 }).onClick(() => {
              if (!Air.browser.isBookmarked(Act.web()?.url ?? '')) {
                Act.bookmark();
              }
            })
        }
      }
      if (this.count === 0 && !this.query) {
        ListItem() {
          Empty({
            text: this.kind === 'history' ? 'Your browsing history will appear here.' : this.kind === 'bookmarks' ? 'Your bookmarks will appear here.' :
              'Tabs you close will appear here.'
          })
        }
      }
      LazyForEach(this.rows, (r: Row1) => {
        ListItem() {
          if (r.item) {
            Column() {
              Row() {
                Column({ space: 4 }) {
                  Text(r.item.title ? r.item.title : display(r.item.url)).fontSize(15.5).fontWeight(FontWeight.Bold).fontColor(this.pal.ink).maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(display(r.item.url)).fontSize(12.5).fontColor(this.pal.muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)

                if (this.kind !== 'recent') {
                  IcBtn({ src: $r('app.media.ic_close'), label: 'Remove', icon: 20, act: () => this.remove(r.item as Saved) })
                }
              }.width('100%').constraintSize({ minHeight: 60 }).padding({ left: 6, right: 6, top: 10, bottom: 10 })
              .onClick(() => this.press(r.item as Saved))
              Row().width('100%').height(1).backgroundColor(this.pal.line)
            }
          } else {
            Text(r.head.toUpperCase()).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.pal.muted).width('100%')
              .padding({ left: 6, right: 6, top: 14, bottom: 2 })
          }
        }
      }, (r: Row1) => r.item ? `${r.item.url}|${r.item.time}|${r.item.title}` : r.head)
    }.width('100%').height('100%').padding({ left: 16, right: 16, top: 8, bottom: 32 }).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
  }
}
