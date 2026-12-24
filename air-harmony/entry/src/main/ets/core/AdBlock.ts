// Air Block's decisions, ported from assets/adblock/background.js. In the Gecko version this ran as a
// WebExtension; ArkWeb hands every request to the app instead (onInterceptRequest), so it runs here.
import { fullHost, inSet, isBuiltInAdHost, sameSite, trimWww } from './Urls';

const EXCEPT = new Set<string>([
  'youtube.com', 'youtu.be', 'youtube-nocookie.com', 'googlevideo.com', 'ytimg.com', 'ggpht.com', 'gstatic.com',
  'googleusercontent.com', 'accounts.google.com', 'cloudflare.com', 'cloudflareinsights.com', 'hcaptcha.com', 'recaptcha.net',
  'arkoselabs.com', 'funcaptcha.com', 'turnstile.com', 'challenges.cloudflare.com', 'reddit.com', 'redd.it',
  'redditmedia.com', 'redditstatic.com', 'vimeo.com', 'vimeocdn.com', 'twimg.com', 'fbcdn.net', 'cdninstagram.com', 'imgur.com',
  'ttvnw.net', 'twitch.tv', 'dmcdn.net', 'dailymotion.com', 'tiktokcdn.com', 'soundcloud.com', 'sndcdn.com'
]);

const PATTERN_STRONG: RegExp[] = [
  /\/pagead\//i, /\/adserver\//i, /\/ad[-_]?(?:frame|iframe|server|view|click|request)\b/i,
  /[?&](?:ad_?unit|adunit|adslot|ad_?id)=/i, /\/banners?\/ads?\b/i, /\/(?:prebid|amazon-?a9)[^/]*\.js/i,
  /\/ads?\.(?:js|php|html|json)\b/i, /\/ads\/(?:show|serve|banner|js)/i
];
const PATTERN_AGGRESSIVE: RegExp[] = [
  /\/ads?\/[^?#]*\.(?:js|gif|png|jpg|html)/i, /\/advert(?:s|ising|isement)?\//i, /\/sponsor(?:ed|s)?\//i,
  /\/(?:popunder|popup|pop-under|clickunder)\b/i, /[?&](?:affid|aff_id|affiliate_?id|clickid|zoneid)=/i,
  /\/(?:ad|ads|adv)[-_.]?[a-z0-9]{0,12}\.(?:js)\b/i, /\/(?:track|tracking|beacon|pixel)\.(?:gif|php|js)\b/i
];
const MEDIA = /\.(?:m3u8|mpd|mp4|webm|m4s|m4a|ts|aac)(?:[?#]|$)|\/(?:HLSPlaylist|DASHPlaylist)/i;

interface Swap {
  re: RegExp;
  file: string;
}

/** Well-known scripts that are swapped for a harmless stand-in, not cancelled. */
const SWAP: Swap[] = [
  { re: /^https?:\/\/(?:pagead2\.)?googlesyndication\.com\/pagead\/(?:js\/)?adsbygoogle\.js/i, file: 'adsbygoogle.js' },
  { re: /^https?:\/\/(?:www\.|securepubads\.g\.)?(?:googletagservices\.com|doubleclick\.net)\/tag\/js\/gpt\.js/i, file: 'gpt.js' },
  { re: /^https?:\/\/(?:www\.|ssl\.)?google-analytics\.com\/(?:analytics|ga)\.js/i, file: 'noop.js' }
];

export enum Action {
  ALLOW, BLOCK, SWAP
}

export interface Decision {
  action: Action;
  /** The stand-in's file name when action is SWAP. */
  file: string;
}

const PASS: Decision = { action: Action.ALLOW, file: '' };
const STOP: Decision = { action: Action.BLOCK, file: '' };

export class AdBlock {
  private all: Set<string> = new Set<string>();
  private third: Set<string> = new Set<string>();

  load(hosts: string, thirdParty: string): void {
    this.all = AdBlock.toSet(hosts);
    this.third = AdBlock.toSet(thirdParty);
  }

  get size(): number {
    return this.all.size + this.third.size;
  }

  private static toSet(text: string): Set<string> {
    const s = new Set<string>();
    for (const line of text.split('\n')) {
      const h = line.trim();
      if (h) {
        s.add(h);
      }
    }
    return s;
  }

  static excepted(host: string): boolean {
    return host.includes('captcha') || host.includes('challenge') || inSet(EXCEPT, host);
  }

  /** A page or frame trying to open an ad host (pop-unders and redirect ads). */
  isAdPage(url: string): boolean {
    const h = trimWww(fullHost(url));
    return !!h && !AdBlock.excepted(h) && (isBuiltInAdHost(h) || inSet(this.all, h));
  }

  /**
   * @param url what is requested
   * @param top address of the page in the tab
   * @param level 0 Light, 1 Standard, 2 Strong, 3 Aggressive
   */
  check(url: string, top: string, level: number): Decision {
    const host = fullHost(url);
    const from = fullHost(top);
    if (!host || AdBlock.excepted(host) || (from && AdBlock.excepted(from))) {
      return PASS;
    }
    for (const s of SWAP) {
      if (s.re.test(url)) {
        return { action: Action.SWAP, file: s.file };
      }
    }
    // A site's own page asking for its own host is never an ad network, whatever the list says.
    const third = !from || !sameSite(host, from);
    if (inSet(this.all, host) && (third || host !== from)) {
      return STOP;
    }
    if (!third || MEDIA.test(url)) {
      return PASS;
    }
    if (level >= 1 && inSet(this.third, host)) {
      return STOP;
    }
    if (level >= 2 && PATTERN_STRONG.some(re => re.test(url))) {
      return STOP;
    }
    if (level >= 3 && PATTERN_AGGRESSIVE.some(re => re.test(url))) {
      return STOP;
    }
    return PASS;
  }
}
