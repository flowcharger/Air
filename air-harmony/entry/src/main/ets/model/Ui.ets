// What is on screen, and the questions waiting for an answer. Views read this and redraw when `rev` changes.
export class Pal {
  readonly dark: boolean;
  readonly ink: string;
  readonly onInk: string;
  readonly muted: string;
  readonly line: string;
  readonly white: string;
  readonly soft: string;
  readonly bg: string;
  readonly mint: string;
  readonly field: string;
  readonly hint: string;
  readonly card: string;
  readonly strip: string;
  readonly toolbar: string;
  readonly link: string;
  readonly shade: string;

  constructor(dark: boolean, ink: string, onInk: string, muted: string, line: string, white: string, soft: string, bg: string, mint: string,
    field: string, hint: string, card: string, strip: string, toolbar: string, link: string, shade: string) {
    this.dark = dark;
    this.ink = ink;
    this.onInk = onInk;
    this.muted = muted;
    this.line = line;
    this.white = white;
    this.soft = soft;
    this.bg = bg;
    this.mint = mint;
    this.field = field;
    this.hint = hint;
    this.card = card;
    this.strip = strip;
    this.toolbar = toolbar;
    this.link = link;
    this.shade = shade;
  }

  static readonly LIGHT: Pal = new Pal(false, '#1C1D21', '#FFFFFF', '#5E606B', '#E1E2E7', '#FFFFFF', '#F1F2F5', '#FFFFFF', '#E6E8EE', '#F1F2F5',
    '#7C7E8A', '#F7F8FA', '#E8E9ED', '#FFFFFF', '#4C54D2', '#14000000');
  static readonly DARK: Pal = new Pal(true, '#F0F0F2', '#101012', '#A0A1A8', '#303136', '#161618', '#26272B', '#101012', '#303136', '#26272B',
    '#868790', '#1C1C1F', '#2B2C30', '#161618', '#A0A5FF', '#1FFFFFFF');
  static readonly RED: string = '#D93025';
  static readonly SKY: string = '#6C71F5';
}

export class Field {
  value: string;

  readonly hint: string;
  readonly secret: boolean;

  constructor(hint: string, value: string = '', secret: boolean = false) {
    this.hint = hint;
    this.secret = secret;
    this.value = value;
  }
}

export class Check {
  readonly label: string;
  on: boolean;

  constructor(label: string, on: boolean) {
    this.label = label;
    this.on = on;
  }
}

/** A question in the middle of the screen. */
export class Ask {
  id: number = 0;
  message: string = '';
  fields: Field[] = [];
  checks: Check[] = [];
  chips: string[] = [];
  chip: number = 0;
  lines: string[] = [];
  /** Which of the lines are about something powerful. */
  strong: boolean[] = [];
  icon: string = '';
  tag: string = '';
  ok: string = 'OK';
  cancel: string = 'Cancel';
  extra: string = '';
  /** A fourth button, answer 3. */
  more: string = '';
  swatches: string[] = [];
  /** Has to be answered (the first start). */
  must: boolean = false;
  danger: boolean = false;
  /** What it looks like: '' a plain question, or 'language', 'extension', 'group', 'login', 'translate', 'listing'. */
  kind: string = '';
  /** What the special ones are about. */
  about: Object | null = null;
  /** 1 yes, 0 no, 2 the extra button, 3 the one after it. */
  done: (answer: number) => void = () => {};

  readonly title: string;

  constructor(title: string) {
    this.title = title;
  }
}

/** A site asking for a permission. */
export class SiteAsk {
  id: number = 0;

  readonly tab: number;
  readonly host: string;
  readonly what: string;
  readonly icon: Resource;
  readonly done: (allow: boolean, remember: boolean) => void;

  constructor(tab: number, host: string, what: string, icon: Resource, done: (allow: boolean, remember: boolean) => void) {
    this.tab = tab;
    this.host = host;
    this.what = what;
    this.icon = icon;
    this.done = done;
  }
}

export class MenuEntry {
  readonly label: string;
  readonly run: () => void;
  readonly icon: Resource | string;
  readonly sub: string;
  readonly checked: boolean;
  readonly danger: boolean;

  constructor(label: string, run: () => void, icon: Resource | string = '', sub: string = '', checked: boolean = false, danger: boolean = false) {
    this.label = label;
    this.run = run;
    this.icon = icon;
    this.sub = sub;
    this.checked = checked;
    this.danger = danger;
  }
}

export class Sheet {
  id: number = 0;

  readonly title: string;
  readonly entries: MenuEntry[];
  /** Tab groups have a look of their own: a coloured dot in front of each name. */
  readonly groups: boolean;

  constructor(title: string, entries: MenuEntry[], groups: boolean = false) {
    this.title = title;
    this.entries = entries;
    this.groups = groups;
  }
}

/** A small list that hangs under what was pressed. */
export class Drop {
  readonly x: number;
  readonly y: number;
  readonly entries: MenuEntry[];

  constructor(x: number, y: number, entries: MenuEntry[]) {
    this.x = x;
    this.y = y;
    this.entries = entries;
  }
}

/** A bar at the bottom of the page: save a password, translate, fill in a sign-in. */
export class Bar {
  id: number = 0;
  actions: MenuEntry[] = [];

  readonly tab: number;
  readonly kind: string;
  readonly text: string;
  readonly icon: Resource;

  constructor(tab: number, kind: string, text: string, icon: Resource) {
    this.tab = tab;
    this.kind = kind;
    this.text = text;
    this.icon = icon;
  }
}

let counter = 0;

export class Ui {
  static page: string = '';
  static section: string = 'general';
  static asks: Ask[] = [];
  static siteAsks: SiteAsk[] = [];
  static sheet: Sheet | null = null;
  static drop: Drop | null = null;
  static bar: Bar | null = null;
  static menu: boolean = false;
  static site: string = '';
  static editing: boolean = false;
  static finding: boolean = false;
  static findCount: string = '';
  static zooming: boolean = false;
  static full: boolean = false;
  static overview: boolean = false;
  /** Goes up when the wallpaper picture is replaced. */
  static picture: number = 0;
  static systemDark: boolean = false;
  static pal: Pal = Pal.LIGHT;
  private static rev: number = 0;
  private static timer: number = -1;

  /** Redraws everything that changed, at most once per frame or so. */
  static bump(): void {
    if (Ui.timer === -1) {
      Ui.timer = setTimeout(() => {
        Ui.timer = -1;
        Ui.rev++;
        AppStorage.setOrCreate<number>('rev', Ui.rev);
      }, 16);
    }
  }

  static theme(choice: number): void {
    const dark = choice === 2 || (choice === 0 && Ui.systemDark);
    Ui.pal = dark ? Pal.DARK : Pal.LIGHT;
    AppStorage.setOrCreate<Pal>('pal', Ui.pal);
    AppStorage.setOrCreate<boolean>('dark', dark);
    Ui.bump();
  }

  static ask(a: Ask): void {
    a.id = ++counter;
    Ui.asks = Ui.asks.concat([a]);
    Ui.bump();
  }

  static answer(a: Ask, v: number): void {
    if (Ui.asks.indexOf(a) < 0) {
      return;
    }
    Ui.asks = Ui.asks.filter((x: Ask) => x !== a);
    Ui.bump();
    a.done(v);
  }

  static confirm(title: string, message: string, ok: string = 'OK', cancel: string = 'Cancel', danger: boolean = false): Promise<boolean> {
    return new Promise<boolean>((resolve: (v: boolean) => void) => {
      const a = new Ask(title);
      a.message = message;
      a.ok = ok;
      a.cancel = cancel;
      a.danger = danger;
      a.done = (v: number) => resolve(v === 1);
      Ui.ask(a);
    });
  }

  static tell(title: string, message: string): void {
    const a = new Ask(title);
    a.message = message;
    a.cancel = '';
    Ui.ask(a);
  }

  static askSite(a: SiteAsk): void {
    a.id = ++counter;
    Ui.siteAsks = Ui.siteAsks.concat([a]);
    Ui.bump();
  }

  static answerSite(a: SiteAsk, allow: boolean, remember: boolean): void {
    if (Ui.siteAsks.indexOf(a) < 0) {
      return;
    }
    Ui.siteAsks = Ui.siteAsks.filter((x: SiteAsk) => x !== a);
    Ui.bump();
    a.done(allow, remember);
  }

  /** The page left before it got an answer: that is a no. */
  static dropSite(tab: number): void {
    Ui.siteAsks.filter((x: SiteAsk) => x.tab === tab).forEach((x: SiteAsk) => Ui.answerSite(x, false, true));
  }

  static show(title: string, entries: MenuEntry[], groups: boolean = false): void {
    const s = new Sheet(title, entries, groups);
    s.id = ++counter;
    Ui.sheet = s;
    Ui.menu = false;
    Ui.bump();
  }

  /** Under the right end of `a`, 230 wide, as the original's pop-up lists are. */
  static hang(a: Area, entries: MenuEntry[], up: number, right: number = 0): void {
    const x = Number(a.globalPosition.x) + Number(a.width) - right - 230;
    Ui.drop = new Drop(Math.max(8, x), Number(a.globalPosition.y) + Number(a.height) - up, entries);
    Ui.bump();
  }

  static showBar(b: Bar | null): void {
    if (b) {
      b.id = ++counter;
    }
    Ui.bar = b;
    Ui.bump();
  }

  static open(page: string, section: string = ''): void {
    Ui.menu = false;
    Ui.site = '';
    Ui.editing = false;
    Ui.sheet = null;
    Ui.drop = null;
    Ui.page = page;
    if (page === 'settings') {
      Ui.section = section ? section : 'general';
    }
    Ui.bump();
  }

  static closeLayers(): void {
    Ui.menu = false;
    Ui.site = '';
    Ui.editing = false;
    Ui.sheet = null;
    Ui.drop = null;
    Ui.zooming = false;
    Ui.bump();
  }
}
