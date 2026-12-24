// What buttons, menu rows and keys do.
import { encode, isWeb } from '../core/Urls';
import { Saved } from '../core/Library';
import { Air } from '../model/Air';
import { Suggest } from '../model/Feeds';
import { GROUP_COLORS, Tab, TabGroup } from '../model/Tab';
import { Ask, Check, Field, MenuEntry, Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Sys } from '../native/Sys';

const PAGES: Record<string, string> = {
  'chrome://downloads': 'downloads', 'chrome-native://downloads': 'downloads', 'about:downloads': 'downloads', 'brave://downloads': 'downloads',
  'chrome://settings': 'settings', 'brave://settings': 'settings', 'about:preferences': 'settings',
  'chrome://history': 'history', 'brave://history': 'history',
  'chrome://bookmarks': 'bookmarks', 'brave://bookmarks': 'bookmarks',
  'chrome://extensions': 'extensions', 'about:addons': 'extensions'
};

export class Act {
  static web(): Tab | null {
    const t = Air.browser.active();
    return t && !t.home && isWeb(t.url) ? t : null;
  }

  static submit(text: string): void {
    const t = Air.browser.active();
    const v = text.trim();
    if (!t || !v) {
      return;
    }
    Ui.editing = false;
    Suggest.clear();
    const page = PAGES[v.toLowerCase().replace(/\/+$/, '')];
    if (page) {
      Ui.open(page);
      return;
    }
    Air.browser.load(t, v, true);
    Ui.bump();
  }

  static perplexity(q: string): string {
    return 'https://www.perplexity.ai/search?q=' + encode(q);
  }

  static bookmark(): void {
    const t = Air.browser.active();
    if (t) {
      Air.browser.toggleBookmark(t);
    }
  }

  static duplicate(): void {
    const t = Act.web();
    if (t) {
      Air.browser.newTab(t.url, t.isPrivate);
    } else {
      Sys.toast('Open a page first');
    }
  }

  static closeOthers(): void {
    const b = Air.browser;
    const l = b.modeTabs().filter((t: Tab) => t.id !== b.activeId);
    l.forEach((t: Tab) => b.close(t));
    Sys.toast(l.length === 0 ? 'No other tabs' : `Closed ${l.length} tabs`);
  }

  static find(): void {
    if (Act.web()) {
      Ui.closeLayers();
      Ui.findCount = '';
      Ui.finding = true;
      Ui.bump();
    } else {
      Sys.toast('Open a page first');
    }
  }

  static endFind(): void {
    const t = Air.browser.active();
    Ui.finding = false;
    Ui.findCount = '';
    if (t && t.attached) {
      t.controller.clearMatches();
    }
    Ui.bump();
  }

  static copyLink(): void {
    const t = Act.web();
    if (t) {
      Sys.copy(t.url);
    }
    Sys.toast(t ? 'Link copied' : 'Open a page first');
  }

  static share(): void {
    const t = Act.web();
    if (t) {
      Sys.share(t.url, t.label());
    } else {
      Sys.toast('Open a page first');
    }
  }

  static async screenshot(): Promise<void> {
    const t = Act.web();
    if (!t) {
      Sys.toast('Open a page first');
      return;
    }
    // The menu has to be gone first.
    await new Promise<void>((r: () => void) => {
      setTimeout(r, 350);
    });
    const data = await Air.ext.capture(t.id);
    if (!data) {
      Sys.toast('Couldn\'t take the screenshot');
      return;
    }
    const at = data.indexOf(',');
    const path = `${Files.cache}/screenshot.png`;
    Files.write(path, Files.fromBase64(data.substring(at + 1)).slice().buffer as ArrayBuffer);
    const ok = await Sys.saveCopy(path, `Air-${t.host}-${Date.now()}.png`);
    Files.remove(path);
    if (ok !== undefined) {
      Sys.toast(ok ? 'Screenshot saved' : 'Couldn\'t save the screenshot');
    }
  }

  static async pdf(): Promise<void> {
    const t = Act.web();
    if (!t) {
      Sys.toast('Open a page first');
    } else if (!await Sys.printPage(t.controller, t.label())) {
      Sys.toast('Printing isn\'t available on this device');
    }
  }

  static desktop(): void {
    const on = !Air.prefs.desktop;
    Air.browser.setDesktop(on);
    Sys.toast(on ? 'Desktop mode on' : 'Mobile mode on');
  }

  static translate(t: Tab): void {
    const a = new Ask('Translate this page');
    a.kind = 'translate';
    a.about = t;
    a.ok = 'Translate';
    Ui.ask(a);
  }

  static clearData(): void {
    const a = new Ask('Clear browsing data');
    a.chips = ['Last hour', 'Today', 'All time'];
    a.chip = 2;
    a.checks = [new Check('Browsing history', true), new Check('Cookies and site data', true), new Check('Cached images and files', true)];
    a.ok = 'Delete data';
    a.done = (v: number) => {
      const c = a.checks;
      if (v !== 1) {
        return;
      }
      if (!c.some((x: Check) => x.on)) {
        Sys.toast('Choose what to delete.');
        return;
      }
      if (c[0].on) {
        const day = new Date();
        day.setHours(0, 0, 0, 0);
        Air.browser.clearHistory(a.chip === 0 ? Date.now() - 3600000 : a.chip === 1 ? day.getTime() : 0);
      }
      if (c[1].on || c[2].on) {
        Air.browser.clearSiteData(c[1].on, c[2].on);
      }
      Sys.toast('Browsing data deleted.');
      Ui.bump();
    };
    Ui.ask(a);
  }

  static privateMode(on: boolean): void {
    if (Air.browser.modeTabs().length === 0 || Air.browser.active()?.isPrivate !== on) {
      Air.browser.setMode(on);
    }
    Ui.bump();
  }

  /** Name and colour of a tab group. */
  static editGroup(g: TabGroup, isNew: boolean = false): void {
    const auto = Act.groupLabel(g);
    const a = new Ask(isNew ? 'New tab group' : 'Edit tab group');
    a.kind = 'group';
    a.message = 'Your tab groups automatically save';
    a.fields = [new Field('Title', auto)];
    a.swatches = GROUP_COLORS;
    a.chip = Math.max(0, GROUP_COLORS.indexOf(g.color));
    a.ok = 'Done';
    if (!isNew) {
      a.extra = 'Ungroup';
      a.more = 'Close group';
    }
    a.done = (v: number) => {
      if (v === 2) {
        Air.browser.ungroup(g);
      } else if (v === 3) {
        Air.browser.closeGroup(g);
      } else if (v === 1) {
        // Left as it was suggested: the group stays without a name, and keeps counting its tabs.
        const typed = a.fields[0].value.trim().substring(0, 60);
        g.name = typed === auto ? g.name : typed;
        g.color = GROUP_COLORS[a.chip];
        Air.browser.saveSession();
      }
      Ui.bump();
    };
    Ui.ask(a);
  }

  /** What a group is called until it has a name: how many tabs it holds. */
  static groupLabel(g: TabGroup): string {
    if (g.name) {
      return g.name;
    }
    const n = Air.browser.tabs.filter((t: Tab) => t.group === g.id).length;
    return n === 1 ? '1 tab' : `${n} tabs`;
  }

  static groupMenu(t: Tab): void {
    const b = Air.browser;
    const own = b.groupOf(t);
    const l: MenuEntry[] = [new MenuEntry('New group', () => Act.editGroup(b.newGroup(t), true))];
    b.groups.filter((g: TabGroup) => g !== own && b.modeTabs().some((x: Tab) => x.group === g.id)).forEach((g: TabGroup) => {
      l.push(new MenuEntry(Act.groupLabel(g), () => b.putInGroup(t, g), g.color));
    });
    if (own) {
      l.push(new MenuEntry('Remove from group', () => b.putInGroup(t, null)));
    }
    Ui.show('Add tab to group', l, true);
  }

  /**
   * Only HarmonyOS's own apps may pin web pages to the home screen. Air's widget shows your first four bookmarks instead,
   * so the page goes to the top of them.
   */
  static addToHome(): void {
    const t = Act.web();
    if (!t) {
      Sys.toast('Open a website first');
      return;
    }
    Ui.confirm('Add to home screen', `“${t.label()}” goes to the top of your bookmarks. Air\'s home-screen widget shows the first four: press and hold ` +
      'the Air icon on your home screen and choose the widget to add it.', 'Add').then((ok: boolean) => {
      if (ok) {
        const b = Air.browser;
        const old = b.bookmarks.findIndex((s: Saved) => s.url === t.url);
        const one: Saved = old >= 0 ? b.bookmarks.splice(old, 1)[0] : { title: t.label(), url: t.url, time: Date.now() };
        b.bookmarks.unshift(one);
        b.saveBookmarks();
        Sys.toast('Added');
        Ui.bump();
      }
    });
  }

  static removeBookmark(title: string, url: string): void {
    Ui.confirm('Remove bookmark?', title ? title : url, 'Remove').then((ok: boolean) => {
      if (ok) {
        Air.browser.removeBookmark(url);
        Ui.bump();
      }
    });
  }

  static key(k: string, shift: boolean = false): void {
    const b = Air.browser;
    const t = b.active();
    if (k === 'T') {
      b.newTab('', false);
    } else if (k === 'N') {
      b.newTab('', shift);
    } else if (k === 'W' && t) {
      b.close(t);
    } else if (k === 'L') {
      Ui.closeLayers();
      Ui.page = '';
      Ui.editing = true;
    } else if (k === 'F') {
      Act.find();
    } else if (k === 'R' && t) {
      b.reload(t);
    } else if (k === 'D') {
      Act.bookmark();
    } else if (k === 'Tab' && t) {
      const l = b.modeTabs();
      b.select(l[(l.indexOf(t) + (shift ? -1 : 1) + l.length) % l.length]);
    }
    Ui.bump();
  }

  /** The system's back gesture. False when there is nothing left to go back from: Air steps into the background. */
  /** Out of the tab view; with no tab to go back to, a fresh one. */
  static leaveTabs(): void {
    Ui.overview = false;
    if (!Air.browser.active()) {
      Air.browser.newTab();
    }
    Ui.bump();
  }

  static back(): boolean {
    const b = Air.browser;
    const t = b.active();
    if (Ui.drop) {
      Ui.drop = null;
    } else if (Ui.sheet) {
      Ui.sheet = null;
    } else if (Ui.asks.length > 0) {
      const a = Ui.asks[Ui.asks.length - 1];
      if (a.must) {
        return false;
      }
      Ui.answer(a, 0);
    } else if (Ui.siteAsks.length > 0) {
      Ui.answerSite(Ui.siteAsks[0], false, false);
    } else if (Air.ext.popup) {
      Air.ext.closePopup();
    } else if (Ui.menu || Ui.site || Ui.zooming || Ui.editing) {
      Ui.closeLayers();
      Suggest.clear();
    } else if (Ui.finding) {
      Act.endFind();
    } else if (Ui.page) {
      Ui.page = '';
    } else if (Ui.overview) {
      Act.leaveTabs();
    } else if (Ui.full) {
      b.leaveFull(true);
    } else if (t && b.canGoBack(t)) {
      b.back(t);
    } else if (t && t.popup && !t.home && b.modeTabs().length > 1) {
      b.close(t);
    } else {
      return false;
    }
    Ui.bump();
    return true;
  }
}
