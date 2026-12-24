// Bookmark files and imports from other browsers, ported from BookmarkIo.kt and BrowserImport.kt.
import { display, isWeb } from './Urls';
import { escapeHtml, unescapeHtml } from './Text';

/** A saved page: used by history, bookmarks and recently closed tabs. */
export interface Saved {
  title: string;
  url: string;
  time: number;
}

/** Bookmarks as a ".html" file in the Netscape format every browser reads. */
export function bookmarksToHtml(list: Saved[], now: number): string {
  const secs = Math.floor(now / 1000);
  let s = '<!DOCTYPE NETSCAPE-Bookmark-file-1>\n' +
    '<!-- This is an automatically generated file. It will be read and overwritten. DO NOT EDIT! -->\n' +
    '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">\n' +
    '<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n' +
    `    <DT><H3 ADD_DATE="${secs}" LAST_MODIFIED="${secs}" PERSONAL_TOOLBAR_FOLDER="true">Air</H3>\n    <DL><p>\n`;
  for (const b of list) {
    s += `        <DT><A HREF="${escapeHtml(b.url)}" ADD_DATE="${Math.floor(b.time / 1000)}">${escapeHtml(b.title.trim() || display(b.url))}</A>\n`;
  }
  return s + '    </DL><p>\n</DL><p>\n';
}

/** Every web link in a bookmarks file, in order. Folders are flattened. */
export function parseBookmarksHtml(html: string, now: number): Saved[] {
  const out: Saved[] = [];
  const seen = new Set<string>();
  const link = /<a\s([^>]*)>([\s\S]*?)<\/a>/gi;
  let m = link.exec(html);
  for (; m; m = link.exec(html)) {
    const h = /href\s*=\s*(?:"([^"]*)"|'([^']*)')/i.exec(m[1]);
    const url = h ? unescapeHtml(h[1] || h[2] || '').trim() : '';
    if (!isWeb(url) || seen.has(url)) {
      continue;
    }
    seen.add(url);
    const title = unescapeHtml(m[2].replace(/<[^>]*>/g, '')).replace(/\s+/g, ' ').trim();
    const added = /add_date\s*=\s*"?(\d+)"?/i.exec(m[1]);
    const secs = added ? Number(added[1]) : 0;
    out.push({ title: title || display(url), url, time: secs > 0 ? secs * 1000 : now });
  }
  return out;
}

export class Imported {
  bookmarks: Saved[] = [];
  history: Saved[] = [];
  passwordFiles: string[] = [];
  skipped: number = 0;
}

type Json = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === 'string' ? v : '';
}

/** Finds every web link in Chrome's "Bookmarks" file or a Firefox bookmark backup. */
function walk(node: unknown, out: Saved[], seen: Set<string>, now: number): void {
  if (Array.isArray(node)) {
    node.forEach(n => walk(n, out, seen, now));
  } else if (node && typeof node === 'object') {
    const o = node as Json;
    const url = str(o['url']) || str(o['uri']);
    if (isWeb(url) && !seen.has(url)) {
      seen.add(url);
      out.push({ title: (str(o['name']) || str(o['title'])).trim() || display(url), url, time: now });
    }
    Object.keys(o).forEach(k => walk(o[k], out, seen, now));
  }
}

function addVisits(list: unknown[], out: Saved[], when: (v: Json) => number, now: number): void {
  for (const v of list as Json[]) {
    const url = v ? str(v['url']) : '';
    if (isWeb(url)) {
      const t = when(v);
      out.push({ title: str(v['title']).trim() || display(url), url, time: t > 0 ? t : now });
    }
  }
}

/** Works out what one exported file is from what is inside it, and adds its contents to `out`. */
export function sortImport(raw: string, out: Imported, now: number): void {
  const text = raw.replace(/^\ufeff/, '');
  const t = text.trimStart();
  try {
    if (t.startsWith('{') || t.startsWith('[')) {
      const o = JSON.parse(t) as Json;
      const visits = o['Browser History'];
      if (Array.isArray(visits)) {
        addVisits(visits, out.history, v => Math.floor(Number(v['time_usec'] || 0) / 1000), now);
        return;
      }
      const first = Array.isArray(o) ? o[0] as Json : null;
      if (first && ('lastVisitTime' in first || 'visitTime' in first || 'visit_time' in first)) {
        addVisits(o as unknown as unknown[], out.history, v => Number(v['lastVisitTime'] || v['visitTime'] || 0), now);
        return;
      }
      const before = out.bookmarks.length;
      walk(o, out.bookmarks, new Set<string>(), now);
      out.skipped += out.bookmarks.length === before ? 1 : 0;
      return;
    }
    if (/<a\s/i.test(t) && /href/i.test(t)) {
      const list = parseBookmarksHtml(text, now);
      list.forEach(b => out.bookmarks.push(b));
      out.skipped += list.length ? 0 : 1;
      return;
    }
    const lines = t.split(/\r?\n/);
    const head = lines[0].toLowerCase();
    if (head.includes('password')) {
      out.passwordFiles.push(text);
      return;
    }
    let n = 0;
    if (head.includes('url') || head.includes('address')) {
      for (const line of lines.slice(1)) {
        const m = /https?:\/\/[^\s,"']+/.exec(line);
        if (m) {
          const title = line.substring(0, m.index).replace(/^[\s,"]+|[\s,"]+$/g, '');
          out.history.push({ title: title || display(m[0]), url: m[0], time: now - n * 1000 });
          n++;
        }
      }
    }
    out.skipped += n ? 0 : 1;
  } catch (e) {
    out.skipped++;
  }
}
