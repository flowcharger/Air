// Match patterns ("*://*.example.com/*") compiled to regular expressions the app and the pages can both use.

function esc(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\\/]/g, '\\$&');
}

/** The regular expression for a match pattern, or "" when the pattern is not valid. */
export function patternSource(p: string): string {
  if (p === '<all_urls>') {
    return '^https?:\\/\\/';
  }
  const m = /^(\*|https?|ws|wss|ftp|file):\/\/([^/]*)(\/.*)$/.exec(p);
  if (!m) {
    return '';
  }
  const scheme = m[1] === '*' ? '(?:https?|wss?)' : m[1];
  const host = m[2].replace(/:\*$/, '');
  let h = '[^/?#]*';
  if (host.startsWith('*.')) {
    h = '(?:[^/?#@]*\\.)?' + esc(host.substring(2)) + '(?::\\d+)?';
  } else if (host !== '*') {
    h = esc(host) + (/:\d+$/.test(host) ? '' : '(?::\\d+)?');
  }
  return '^' + scheme + ':\\/\\/' + h + m[3].split('*').map(esc).join('.*') + '$';
}

/** A glob from include_globs/exclude_globs: * is any text, ? is one character. */
export function globSource(g: string): string {
  return '^' + g.split('*').map(x => x.split('?').map(esc).join('.')).join('.*') + '$';
}

export function matchesAny(sources: string[], url: string): boolean {
  const u = url.split('#')[0];
  return sources.some(s => new RegExp(s, 'i').test(u));
}

/** Compiled once, because request checks run for every request. */
export class Matcher {
  private res: RegExp[];
  readonly all: boolean;

  constructor(patterns: string[]) {
    this.res = patterns.map(patternSource).filter(s => s).map(s => new RegExp(s, 'i'));
    this.all = patterns.some(p => p === '<all_urls>' || p === '*://*/*');
  }

  test(url: string): boolean {
    const u = url.split('#')[0];
    return this.res.some(r => r.test(u));
  }
}
