// Air starts here: links from other apps, the home-screen widget, app shortcuts and moving to another device all arrive in this class.
import UIAbility from '@ohos.app.ability.UIAbility';
import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import Want from '@ohos.app.ability.Want';
import window from '@ohos.window';
import webview from '@ohos.web.webview';
import { Configuration } from '@ohos.app.ability.Configuration';
import ConfigurationConstant from '@ohos.app.ability.ConfigurationConstant';
import { isWeb } from '../core/Urls';
import { Air } from '../model/Air';
import { Island } from '../model/Island';
import { Tab } from '../model/Tab';
import { Ui } from '../model/Ui';
import { Files } from '../native/Files';
import { Sys } from '../native/Sys';

export default class EntryAbility extends UIAbility {
  private first: string = '';
  private shown: boolean = false;

  onCreate(want: Want, _launch: AbilityConstant.LaunchParam): void {
    Files.init(this.context);
    webview.WebviewController.initializeWebEngine();
    Ui.systemDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    Air.start();
    this.first = this.wanted(want);
  }

  /** The address in a request to open Air. Only web addresses and Air's own words are taken. */
  private wanted(want: Want): string {
    const p = want.parameters;
    const given = [want.uri, p ? p['airOpen'] as string : undefined, p ? p['shareUrl'] as string : undefined];
    for (const g of given) {
      if (typeof g === 'string' && (isWeb(g) || /^(air|airnote|chrome):/.test(g))) {
        return g;
      }
    }
    return '';
  }

  onNewWant(want: Want, _launch: AbilityConstant.LaunchParam): void {
    const url = this.wanted(want);
    if (!this.shown) {
      this.first = url;
    } else if (url) {
      EntryAbility.follow(url);
    }
  }

  private static follow(url: string): void {
    const b = Air.browser;
    Ui.closeLayers();
    if (url === 'air://private') {
      b.newTab('', true);
    } else if (url === 'air://new') {
      b.newTab('', false);
    } else if (url === 'air://search') {
      b.newTab('', false);
      Ui.editing = true;
    } else if (url.startsWith('air://bookmarks')) {
      Ui.open('bookmarks');
    } else if (url.startsWith('chrome://downloads')) {
      Ui.open('downloads');
    } else if (url.startsWith('airnote:')) {
      Air.ext.noteTapped(Number(url.substring(8)));
    } else if (isWeb(url)) {
      Ui.page = '';
      Ui.overview = false;
      const open = b.tabs.find((t: Tab) => !t.isPrivate && t.url === url);
      if (open) {
        b.select(open);
      } else {
        b.newTab(url, false);
      }
    }
    Ui.bump();
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    const w = stage.getMainWindowSync();
    Sys.window = w;
    w.setWindowLayoutFullScreen(true).catch(() => {});
    this.measure(w);
    w.on('avoidAreaChange', () => this.measure(w));
    w.on('windowSizeChange', () => this.measure(w));
    stage.loadContent('pages/Index', (e) => {
      if (e && e.code) {
        console.error(`Air: the first screen could not be loaded: ${JSON.stringify(e)}`);
        return;
      }
      this.shown = true;
      Sys.barColors(Ui.pal.dark);
      Island.measure();
      Island.start();
      Air.browser.begin(isWeb(this.first) ? this.first : '');
      if (this.first && !isWeb(this.first)) {
        EntryAbility.follow(this.first);
      }
      this.first = '';
      Air.ext.begin();
    });
  }

  /** Room for the status bar, the gesture bar and the keyboard. */
  private measure(w: window.Window): void {
    try {
      const top = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height;
      const cut = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT).topRect.height;
      const system = w.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).bottomRect.height;
      const bar = Sys.api >= 11 ? w.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height : 0;
      AppStorage.setOrCreate<number>('top', px2vp(Math.max(top, cut)));
      AppStorage.setOrCreate<number>('bottom', px2vp(Math.max(system, bar)));
      const r = w.getWindowProperties().windowRect;
      AppStorage.setOrCreate<number>('width', px2vp(r.width));
      AppStorage.setOrCreate<number>('height', px2vp(r.height));
      Ui.bump();
      if (this.shown && Air.prefs.island) {
        Island.measure();
      }
    } catch (e) {
      // Measured again with the next change.
    }
  }

  onConfigurationUpdate(c: Configuration): void {
    Ui.systemDark = c.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    Ui.theme(Air.prefs.theme);
    Sys.barColors(Ui.pal.dark);
  }

  /** Going on with this page on another HarmonyOS device of yours. Private pages stay here. */
  onContinue(params: Record<string, Object>): AbilityConstant.OnContinueResult {
    const t = Air.browser.active();
    if (!t || t.home || t.isPrivate || !isWeb(t.url)) {
      return AbilityConstant.OnContinueResult.REJECT;
    }
    params['airOpen'] = t.url;
    return AbilityConstant.OnContinueResult.AGREE;
  }

  onForeground(): void {
    const t = this.shown ? Air.browser.active() : undefined;
    if (t && t.attached) {
      t.controller.onActive();
    }
  }

  onBackground(): void {
    Air.flush();
    const b = Air.browser;
    const t = b.active();
    // A page playing sound goes on (Background play); any other one rests.
    if (t && t.attached && !(t.audible && Air.prefs.bgPlay)) {
      t.controller.onInactive();
    }
    b.trim(0);
  }

  onMemoryLevel(level: AbilityConstant.MemoryLevel): void {
    if (this.shown && level !== AbilityConstant.MemoryLevel.MEMORY_LEVEL_MODERATE) {
      Air.browser.trim(0);
    }
  }

  onWindowStageDestroy(): void {
    Air.flush();
    Sys.window = null;
  }
}
