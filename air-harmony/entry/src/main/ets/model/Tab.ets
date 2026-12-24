import webview from '@ohos.web.webview';
import image from '@ohos.multimedia.image';
import { hostOf, searchQuery } from '../core/Urls';

export const GROUP_COLORS: string[] = ['#DADCE0', '#8AB4F8', '#F28B82', '#FDD663', '#81C995', '#FF8BCB', '#C58AF9', '#78D9EC', '#FCAD70'];

export class TabGroup {
  name: string = '';
  color: string = GROUP_COLORS[6];
  collapsed: boolean = false;

  readonly id: number;

  constructor(id: number) {
    this.id = id;
  }
}

/** One tab. `live` tabs have a web view; the others are asleep and load again when opened. */
@Observed
export class Tab {
  controller: webview.WebviewController = new webview.WebviewController();
  /** Goes up when the web view must be made again (after a crash, or on waking). */
  generation: number = 1;
  live: boolean = false;
  attached: boolean = false;
  /** Opened by a page: the engine loads it, not Air. */
  popup: boolean = false;
  pending: string = '';
  url: string = '';
  title: string = '';
  home: boolean = true;
  parkedHome: boolean = false;
  group: number = 0;
  blocked: number = 0;
  audible: boolean = false;
  /** Paused from the lock screen: the controls stay so it can go on. */
  held: boolean = false;
  muted: boolean = false;
  progress: number = 0;
  loading: boolean = false;
  canBack: boolean = false;
  canForward: boolean = false;
  desktop: boolean = false;
  js: boolean = true;
  gesture: boolean = false;
  icon: string = '';
  thumb: image.PixelMap | null = null;
  manifest: string = '';
  /** The site can be installed: its manifest asks to run as an app of its own. */
  isApp: boolean = false;
  lang: string = '';
  translated: boolean = false;
  /** Languages for translating this page; '' is found out, and yours. */
  from: string = '';
  into: string = '';
  offered: string = '';
  landedHost: string = '';
  lookingUp: boolean = false;
  failed: string = '';
  /** The address HTTPS-only mode changed. */
  upgraded: string = '';
  lastUsed: number = Date.now();

  readonly id: number;
  readonly isPrivate: boolean;

  constructor(id: number, isPrivate: boolean) {
    this.id = id;
    this.isPrivate = isPrivate;
  }

  get host(): string {
    return hostOf(this.url);
  }

  label(): string {
    if (this.isPrivate) {
      return 'Private tab';
    }
    if (this.home) {
      return 'New tab';
    }
    const q = searchQuery(this.url);
    if (q) {
      return q.replace(/^\\+/, '') + ' – Air';
    }
    if (this.title && this.title !== this.url) {
      return this.title;
    }
    return this.host ? this.host : this.url;
  }
}
