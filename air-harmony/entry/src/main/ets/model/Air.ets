// The one place everything hangs from.
import cryptoFramework from '@ohos.security.cryptoFramework';
import { AdBlock } from '../core/AdBlock';
import { buildPageScript } from '../web/PageScripts';
import { Prefs, Sites } from '../native/Prefs';
import { Vault } from '../native/Vault';
import { Files } from '../native/Files';
import { Browser } from './Browser';
import { Downloads } from './Downloads';
import { Extensions } from './Extensions';
import { Ui } from './Ui';

export class Air {
  static prefs: Prefs;
  static sites: Sites;
  static vault: Vault;
  static browser: Browser;
  static downloads: Downloads;
  static ext: Extensions;
  static ads: AdBlock = new AdBlock();
  static pageScript: string = '';
  static translateScript: string = '';
  private static swaps: Map<string, string> = new Map<string, string>();
  private static started: boolean = false;

  static start(): void {
    if (Air.started) {
      return;
    }
    Air.started = true;
    Air.prefs = new Prefs();
    Air.sites = new Sites();
    Air.vault = new Vault();
    Air.vault.load().then(() => Ui.bump());
    Air.ads.load(Files.raw('adblock/hosts.txt'), Files.raw('adblock/hosts3p.txt'));
    for (const f of ['adsbygoogle.js', 'gpt.js', 'noop.js']) {
      Air.swaps.set(f, Files.raw('adblock/' + f));
    }
    Air.pageScript = buildPageScript({
      page: Files.raw('web/page.js'), cosmetic: Files.raw('web/cosmetic.js'), youtube: Files.raw('web/yt-ads.js'),
      keepalive: Files.raw('web/keepalive.js'), h264: Files.raw('web/h264.js')
    });
    Air.translateScript = Files.raw('web/translate.js');
    Air.browser = new Browser();
    Air.downloads = new Downloads();
    Air.ext = new Extensions();
    Ui.theme(Air.prefs.theme);
  }

  static swap(file: string): string {
    const s = Air.swaps.get(file);
    return s ? s : '';
  }

  static random(): string {
    const d = cryptoFramework.createRandom().generateRandomSync(16).data;
    let s = '';
    d.forEach((b: number) => {
      s += b.toString(16).padStart(2, '0');
    });
    return s;
  }

  /** Everything not on disk yet. Called whenever the app leaves the screen. */
  static flush(): void {
    if (Air.started) {
      Air.browser.saveSession();
      Air.browser.flush();
      Air.prefs.flush();
      Air.sites.flush();
      Air.downloads.flush();
      Air.ext.flush();
    }
  }
}
