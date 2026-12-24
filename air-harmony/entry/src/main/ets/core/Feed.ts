// The news channels and their RSS/Atom reader, ported from News.kt.
import { join } from './Urls';
import { unescapeHtml } from './Text';

export interface NewsSource {
  id: string;
  name: string;
  feed: string;
}

export const NEWS_SOURCES: NewsSource[] = [
  { id: 'bbc', name: 'BBC News', feed: 'https://feeds.bbci.co.uk/news/rss.xml' },
  { id: 'aljazeera', name: 'Al Jazeera', feed: 'https://www.aljazeera.com/xml/rss/all.xml' },
  { id: 'dw', name: 'DW', feed: 'https://rss.dw.com/rdf/rss-en-all' },
  { id: 'guardian', name: 'The Guardian', feed: 'https://www.theguardian.com/world/rss' },
  { id: 'npr', name: 'NPR', feed: 'https://feeds.npr.org/1001/rss.xml' },
  { id: 'france24', name: 'France 24', feed: 'https://www.france24.com/en/rss' },
  { id: 'sky', name: 'Sky News', feed: 'https://feeds.skynews.com/feeds/rss/world.xml' },
  { id: 'cnn', name: 'CNN', feed: 'http://rss.cnn.com/rss/edition.rss' },
  { id: 'arabnews', name: 'Arab News', feed: 'https://www.arabnews.com/rss.xml' },
  { id: 'verge', name: 'The Verge', feed: 'https://www.theverge.com/rss/index.xml' },
  { id: 'techcrunch', name: 'TechCrunch', feed: 'https://techcrunch.com/feed/' },
  { id: 'ars', name: 'Ars Technica', feed: 'https://feeds.arstechnica.com/arstechnica/index' }
];

export interface Story {
  title: string;
  link: string;
  time: number;
  image: string;
  source: string;
}

function inner(xml: string, tags: string[]): string {
  for (const t of tags) {
    const m = new RegExp('<(?:[\\w.-]+:)?' + t + '(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[\\w.-]+:)?' + t + '\\s*>', 'i').exec(xml);
    if (m) {
      const cd = /^\s*<!\[CDATA\[([\s\S]*?)\]\]>\s*$/.exec(m[1]);
      return cd ? cd[1] : unescapeHtml(m[1]);
    }
  }
  return '';
}

function attr(tag: string, name: string): string {
  const m = new RegExp('\\s' + name + '\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')', 'i').exec(tag);
  return m ? unescapeHtml(m[1] || m[2] || '') : '';
}

function image(item: string): string {
  for (const tag of item.match(/<(?:[\w.-]+:)?(?:thumbnail|enclosure|content)\s[^>]*>/gi) || []) {
    const u = attr(tag, 'url');
    if (u && (/thumbnail/i.test(tag.split(/\s/)[0]) || /^image/i.test(attr(tag, 'type')) || attr(tag, 'medium') === 'image' ||
      /\.(jpe?g|png|webp)(\?|$)/i.test(u))) {
      return u;
    }
  }
  const m = /<img[^>]+src=["']([^"']+)["']/i.exec(inner(item, ['encoded', 'content', 'description', 'summary']));
  return m && m[1].startsWith('http') && !/pixel|1x1/i.test(m[1]) ? unescapeHtml(m[1]) : '';
}

/** Thumbnails are small; ask the channel's image server for a bigger copy where it supports it. */
function bigger(url: string): string {
  const u = url.replace(/^http:\/\//, 'https://');
  return u.includes('ichef.bbci.co.uk') ? u.replace(/\/(?:standard|news|ace\/standard)\/\d+\//, '/news/800/') : u;
}

export function parseFeed(xml: string, source: NewsSource): Story[] {
  const out: Story[] = [];
  const items = xml.match(/<(?:[\w.-]+:)?(item|entry)[\s>][\s\S]*?<\/(?:[\w.-]+:)?\1\s*>/gi) || [];
  for (const it of items) {
    const title = unescapeHtml(inner(it, ['title']).replace(/<[^>]*>/g, '')).replace(/\s+/g, ' ').trim();
    let link = '';
    for (const l of it.match(/<link\s[^>]*>/gi) || []) {
      const rel = attr(l, 'rel');
      if (attr(l, 'href') && (!rel || rel === 'alternate')) {
        link = attr(l, 'href');
        break;
      }
    }
    link = join(source.feed, link || inner(it, ['link']).trim()).replace(/^http:\/\//, 'https://');
    const time = Date.parse(inner(it, ['pubDate', 'published', 'updated', 'date']).trim());
    if (title && link.startsWith('https://')) {
      const pic = image(it);
      out.push({ title, link, time: isNaN(time) ? 0 : time, image: pic ? bigger(pic) : '', source: source.id });
    }
  }
  return out;
}

/** Channels take turns, so each one shows up near the top. */
export function interleave(lists: Story[][], each: number, max: number): Story[] {
  const out: Story[] = [];
  for (let i = 0; i < each && out.length < max; i++) {
    for (const l of lists) {
      if (i < l.length && out.length < max) {
        out.push(l[i]);
      }
    }
  }
  return out;
}
