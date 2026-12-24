// Things fetched for the start page and the address bar: news, suggestions, sponsors.
import { interleave, NEWS_SOURCES, NewsSource, parseFeed, Story } from '../core/Feed';
import { suggestUrl } from '../core/Engines';
import { encode, looksLikeUrl } from '../core/Urls';
import { Files } from '../native/Files';
import { Net, Reply } from '../native/Net';
import { Air } from './Air';
import { Ui } from './Ui';

const OWN_AGENT: Record<string, string> = { 'user-agent': 'Air/2.0 (HarmonyOS browser start page)' };

export class News {
  static stories: Story[] = [];
  static loading: boolean = false;
  static failed: boolean = false;
  /** One channel only, or '' for all. */
  static only: string = '';
  private static lists: Map<string, Story[]> = new Map<string, Story[]>();
  private static at: number = 0;
  private static key: string = '';

  static async load(force: boolean = false): Promise<void> {
    const p = Air.prefs;
    const key = p.newsSources.join(',');
    if (!p.newsOn || News.loading || (!force && key === News.key && Date.now() - News.at < 600000 && News.stories.length > 0)) {
      return;
    }
    News.loading = true;
    News.failed = false;
    Ui.bump();
    const wanted = NEWS_SOURCES.filter((s: NewsSource) => p.newsSources.indexOf(s.id) >= 0);
    await Promise.all(wanted.map(async (s: NewsSource): Promise<void> => {
      try {
        const r = await Net.send(s.feed, 'GET', OWN_AGENT, null, 12000);
        const l = r.status === 200 ? parseFeed(Files.decode(r.body), s) : [];
        if (l.length > 0) {
          News.lists.set(s.id, l);
        }
      } catch (e) {
        // This channel is left out this time.
      }
    }));
    News.key = key;
    News.at = Date.now();
    News.loading = false;
    News.mix();
    News.failed = News.stories.length === 0 && wanted.length > 0;
    Ui.bump();
  }

  /** Old enough that "Load new content" is worth offering. */
  static stale(): boolean {
    return News.stories.length > 0 && Date.now() - News.at > 180000;
  }

  static mix(): void {
    const ids = News.only ? [News.only] : Air.prefs.newsSources;
    const l: Story[][] = [];
    ids.forEach((id: string) => {
      const x = News.lists.get(id);
      if (x) {
        l.push(x);
      }
    });
    News.stories = interleave(l, News.only ? 48 : 8, 48);
    Ui.bump();
  }
}

export class Suggest {
  /** What is in the address bar while it is being changed. */
  static typed: string = '';
  static words: string[] = [];
  private static timer: number = -1;
  private static turn: number = 0;

  static clear(): void {
    clearTimeout(Suggest.timer);
    Suggest.turn++;
    Suggest.words = [];
  }

  static ask(text: string): void {
    Suggest.clear();
    const q = text.trim();
    const p = Air.prefs;
    if (!q || !p.suggestions || Air.browser.privateMode || looksLikeUrl(q)) {
      return;
    }
    const url = suggestUrl(p.searchEngine, q);
    if (!url) {
      return;
    }
    const mine = Suggest.turn;
    Suggest.timer = setTimeout(async () => {
      try {
        const r = await Net.send(url, 'GET', OWN_AGENT, null, 2500);
        const a = JSON.parse(Files.decode(r.body)) as Object[];
        if (mine === Suggest.turn && Array.isArray(a[1])) {
          Suggest.words = (a[1] as Object[]).filter((s: Object) => typeof s === 'string' && s.length > 0).map((s: Object) => String(s)).slice(0, 5);
          Ui.bump();
        }
      } catch (e) {
        // No suggestions this time.
      }
    }, 180);
  }
}


export interface Sponsor {
  id: string;
  name: string;
  headline?: string;
  cta?: string;
  image: string;
  link: string;
}

interface SponsorFile { sponsors: Sponsor[] }

export class Sponsors {
  static shown: Sponsor | null = null;

  /** The list ships empty, as in the original; nothing shows and nothing is fetched until someone fills it. */
  static pick(): void {
    try {
      const all = (JSON.parse(Files.raw('sponsors.json')) as SponsorFile).sponsors
        .filter((s: Sponsor) => s.id && s.name && s.image.startsWith('https://') && s.link.startsWith('https://'));
      Sponsors.shown = all.length > 0 ? all[Math.floor(Math.random() * all.length)] : null;
    } catch (e) {
      Sponsors.shown = null;
    }
  }
}
