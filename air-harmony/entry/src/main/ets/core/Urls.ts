// Address handling, ported from Urls.kt. Nothing here touches the system, so it is tested in Node (tests/).
import { AD_HOSTS, FRAGILE_HOSTS, NO_BLOCK_HOSTS, RISKY_EXT, TRACKING_PARAMS } from './HostLists';
import { searchUrl } from './Engines';

const SCHEME = /^[a-z][a-z0-9+.-]*:/i;
const DOMAIN = /^([a-z0-9-]+\.)+[a-z][a-z0-9-]*[a-z0-9](:\d+)?([/?#].*)?$/i;
const LOCAL = /^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?([/?#].*)?$/i;
const GOOGLE_HOST = /^(www\.)?google\.(com|co\.[a-z]{2}|com\.[a-z]{2}|[a-z]{2,3})$/;
const BARE_WORD = /^[a-z0-9][a-z0-9-]{1,40}$/i;

/** The pieces of an address. The system URL class differs between API levels, so Air reads addresses itself. */
export class Address {
  scheme: string = '';
  user: string = '';
  host: string = '';
  port: string = '';
  path: string = '/';
  query: string = '';
  hash: string = '';
}

export function parse(url: string): Address | null {
  const m = /^([a-z][a-z0-9+.-]*):\/\/([^/?#\\]*)([^?#]*)(?:\?([^#]*))?(?:#(.*))?$/i.exec(url.trim());
  if (!m) {
    return null;
  }
  const a = new Address();
  a.scheme = m[1].toLowerCase();
  let auth = m[2];
  const at = auth.lastIndexOf('@');
  if (at >= 0) {
    a.user = auth.substring(0, at);
    auth = auth.substring(at + 1);
  }
  const p = /^(\[[^\]]*\]|[^:]*)(?::(\d*))?$/.exec(auth);
  if (!p) {
    return null;
  }
  a.host = p[1].toLowerCase();
  a.port = p[2] || '';
  if ((a.scheme === 'https' && a.port === '443') || (a.scheme === 'http' && a.port === '80')) {
    a.port = '';
  }
  a.path = m[3] || '/';
  a.query = m[4] || '';
  a.hash = m[5] || '';
  return a;
}

export function isWeb(url: string): boolean {
  return /^https?:\/\//i.test(url);
}

/** Host in lower case without a leading "www.". */
export function hostOf(url: string): string {
  const a = parse(url);
  return a ? trimWww(a.host) : '';
}

/** Host exactly as addressed. */
export function fullHost(url: string): string {
  const a = parse(url);
  return a ? a.host : '';
}

export function trimWww(host: string): string {
  return host.startsWith('www.') ? host.substring(4) : host;
}

/** scheme://host[:port] for a web address, or "" when it isn't one. */
export function originOf(url: string): string {
  const a = parse(url);
  if (!a || (a.scheme !== 'http' && a.scheme !== 'https') || !a.host) {
    return '';
  }
  return a.scheme + '://' + a.host + (a.port ? ':' + a.port : '');
}

const TWO_LEVEL = new Set<string>(['co', 'com', 'org', 'net', 'gov', 'edu', 'ac', 'gob', 'go', 'ne', 'or', 'mil']);

/** The registrable part of a host ("bbc.co.uk"), close enough to tell "same site" from "third party". */
export function siteOf(host: string): string {
  if (/^[\d.]+$/.test(host) || host.startsWith('[')) {
    return host;
  }
  const p = host.split('.');
  if (p.length <= 2) {
    return host;
  }
  const n = p[p.length - 1].length === 2 && TWO_LEVEL.has(p[p.length - 2]) ? 3 : 2;
  return p.slice(-n).join('.');
}

export function sameSite(a: string, b: string): boolean {
  return siteOf(a) === siteOf(b);
}

/** True when `host` or any parent domain of it is in `set`. */
export function inSet(set: Set<string>, host: string): boolean {
  let h = host;
  while (h) {
    if (set.has(h)) {
      return true;
    }
    const i = h.indexOf('.');
    if (i < 0) {
      return false;
    }
    h = h.substring(i + 1);
  }
  return false;
}

export function encode(text: string): string {
  return encodeURIComponent(text).replace(/%20/g, '+');
}

export function decode(text: string): string {
  try {
    return decodeURIComponent(text.replace(/\+/g, ' '));
  } catch (e) {
    return text;
  }
}

export function param(url: string, name: string): string {
  const a = parse(url);
  if (!a) {
    return '';
  }
  for (const part of a.query.split('&')) {
    if (part.startsWith(name + '=')) {
      return decode(part.substring(name.length + 1));
    }
  }
  return '';
}

/** One plain word with no dot, scheme or space: something to look up as a site, not an address. */
export function isBareWord(text: string): boolean {
  const t = text.trim();
  return BARE_WORD.test(t) && !LOCAL.test(t) && t.toLowerCase() !== 'localhost';
}

/** The address that jumps straight to the top site for a name (DuckDuckGo's "\" lucky search). */
export function luckyUrl(word: string): string {
  return 'https://duckduckgo.com/?q=' + encode('\\' + word.trim());
}

/** Turns what the person typed into an address. */
export function resolveInput(text: string, safeSearch: boolean, engine: number, custom: string, direct: boolean): string {
  const t = text.trim();
  if (!t || /^about:/i.test(t)) {
    return t;
  }
  if (SCHEME.test(t) && t.includes('://')) {
    return isWeb(t) ? applySafeSearch(t, safeSearch) : t;
  }
  if (!/\s/.test(t)) {
    if (LOCAL.test(t)) {
      return 'http://' + t;
    }
    if (DOMAIN.test(t)) {
      return applySafeSearch('https://' + t, safeSearch);
    }
  }
  if (direct && isBareWord(t)) {
    return luckyUrl(t);
  }
  return applySafeSearch(searchUrl(engine, encode(t), custom), safeSearch);
}

export function looksLikeUrl(q: string): boolean {
  return !/\s/.test(q) && (q.includes('.') || /^(http|localhost)/i.test(q));
}

export function isGoogleSearch(url: string): boolean {
  const a = parse(url);
  return !!a && GOOGLE_HOST.test(a.host) && a.path === '/search';
}

export function isBraveSearch(url: string): boolean {
  const a = parse(url);
  return !!a && a.host === 'search.brave.com' && a.path === '/search';
}

export function isDuckSearch(url: string): boolean {
  const a = parse(url);
  return !!a && a.host === 'duckduckgo.com' && /(^|&)q=/.test(a.query);
}

/** Sets name=value in the query without moving anything else. With force false, an existing value stays. */
function setParam(url: string, name: string, value: string, force: boolean): string {
  const h = url.indexOf('#');
  const hash = h >= 0 ? url.substring(h) : '';
  const base = h >= 0 ? url.substring(0, h) : url;
  const q = base.indexOf('?');
  if (q < 0) {
    return `${base}?${name}=${value}${hash}`;
  }
  const parts = base.substring(q + 1).split('&');
  const i = parts.findIndex((p: string) => p === name || p.startsWith(`${name}=`));
  if (i >= 0) {
    if (parts[i] === `${name}=${value}` || !force) {
      return url;
    }
    parts[i] = `${name}=${value}`;
  } else {
    parts.push(`${name}=${value}`);
  }
  return `${base.substring(0, q)}?${parts.filter((p: string) => p.length > 0).join('&')}${hash}`;
}

/** The strict setting each search engine reads: [parameter, value], or null when the address is not a search. */
function strictParam(url: string): string[] | null {
  const a = parse(url);
  if (!a) {
    return null;
  }
  if (GOOGLE_HOST.test(a.host) && a.path === '/search') {
    return ['safe', 'active'];
  }
  if ((a.host === 'bing.com' || a.host.endsWith('.bing.com')) && a.path.endsWith('/search')) {
    return ['adlt', 'strict'];
  }
  if ((a.host === 'duckduckgo.com' || a.host === 'html.duckduckgo.com' || a.host === 'www.duckduckgo.com') && /(^|&)q=/.test(a.query)) {
    return ['kp', '1'];
  }
  if (a.host === 'search.brave.com' && a.path === '/search') {
    return ['safesearch', 'strict'];
  }
  if (a.host === 'search.yahoo.com' && a.path.endsWith('/search')) {
    return ['vm', 'r'];
  }
  return null;
}

/** SafeSearch on: the engine's strict setting goes into the address, changed in place so nothing is reordered. Off: untouched. */
export function applySafeSearch(url: string, on: boolean): string {
  if (!on) {
    return url;
  }
  const p = strictParam(url);
  return p ? setParam(url, p[0], p[1], true) : url;
}

/** Google results in the chosen language, unless the address already names one. */
export function applyLanguage(url: string, code: string): string {
  return code && isGoogleSearch(url) ? setParam(url, 'hl', code, false) : url;
}

/** The words searched for, when this is a results page Air knows. */
export function searchQuery(url: string): string {
  return isGoogleSearch(url) || isBraveSearch(url) || isDuckSearch(url) ? param(url, 'q') : '';
}

/** A site that must never get aggressive blocking, so it cannot be broken by it. */
export function fragile(host: string): boolean {
  const h = trimWww(host).toLowerCase();
  if (!h) {
    return false;
  }
  if (h.includes('bank') || h.includes('login') || /^(accounts|secure|auth|sso|pay|checkout)\./.test(h)) {
    return true;
  }
  return FRAGILE_HOSTS.some(f => h === f || h.endsWith('.' + f));
}

/** Pages where tracker/ad blocking must stay off. */
export function blockerOffFor(url: string): boolean {
  const host = hostOf(url);
  if (!host) {
    return false;
  }
  if (host.includes('captcha') || host.includes('challenge') || url.includes('/recaptcha/') || url.includes('/cdn-cgi/challenge')) {
    return true;
  }
  return NO_BLOCK_HOSTS.some(h => host === h || host.endsWith('.' + h));
}

const SHORT_AD_SET = new Set<string>(AD_HOSTS);

/** True for a host on the short built-in ad list; AdBlock.ts holds the long one. */
export function isBuiltInAdHost(host: string): boolean {
  return inSet(SHORT_AD_SET, host);
}

/** The link without utm_*, fbclid, gclid and similar tracking tags. The same link if there are none. */
export function stripTracking(url: string): string {
  const q = url.indexOf('?');
  if (q < 0 || !isWeb(url)) {
    return url;
  }
  const h = url.indexOf('#');
  if (h >= 0 && h < q) {
    return url;
  }
  const parts = url.substring(q + 1, h >= 0 ? h : url.length).split('&').filter(p => p);
  const kept = parts.filter(p => {
    const name = p.split('=')[0].toLowerCase();
    return !name.startsWith('utm_') && !TRACKING_PARAMS.has(name);
  });
  if (kept.length === parts.length) {
    return url;
  }
  return url.substring(0, q) + (kept.length ? '?' + kept.join('&') : '') + (h >= 0 ? url.substring(h) : '');
}

export function extOf(name: string): string {
  const i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

/** Programs and scripts that can harm a device if they are run. */
export function isRiskyFile(name: string, mime: string): boolean {
  return RISKY_EXT.has(extOf(name)) || [
    'application/vnd.android.package-archive', 'application/x-msdownload', 'application/x-sh',
    'application/x-msdos-program', 'application/java-archive'
  ].includes((mime || '').toLowerCase());
}

/** Short text for the address bar when it is not being edited. */
export function display(url: string): string {
  if (!url || url === 'about:blank') {
    return '';
  }
  const q = searchQuery(url);
  if (q) {
    return q;
  }
  const s = trimWww(url.replace(/^https?:\/\//i, ''));
  return s.endsWith('/') && s.indexOf('/') === s.length - 1 ? s.substring(0, s.length - 1) : s;
}

/** A safe file name from a Content-Disposition header, or from the address. */
export function fileNameFor(url: string, disposition: string, mime: string): string {
  let name = '';
  const star = /filename\*\s*=\s*(?:UTF-8|ISO-8859-1)?''([^;]+)/i.exec(disposition || '');
  const plain = /filename\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^;]+))/i.exec(disposition || '');
  if (star) {
    name = decode(star[1].trim().replace(/\+/g, '%2B'));
  } else if (plain) {
    name = (plain[1] || plain[2] || '').replace(/\\(.)/g, '$1').trim();
    if (/%[0-9a-f]{2}/i.test(name)) {
      name = decode(name);
    }
  }
  if (!name) {
    const a = parse(url);
    name = a ? decode(a.path.substring(a.path.lastIndexOf('/') + 1).replace(/\+/g, '%2B')) : '';
  }
  name = name.replace(/[\u0000-\u001f\u007f\\/:*?"<>|\u202a-\u202e\u2066-\u2069]/g, '_').replace(/^[\s.]+|[\s.]+$/g, '');
  if (!name) {
    name = 'download';
  }
  if (!extOf(name)) {
    const ext = extForMime(mime);
    name = ext ? name + '.' + ext : name;
  }
  if (name.length > 120) {
    const e = extOf(name);
    name = name.substring(0, 110 - e.length) + (e ? '.' + e : '');
  }
  return name;
}

const MIME_EXT: Record<string, string> = {
  'application/pdf': 'pdf', 'application/zip': 'zip', 'application/vnd.android.package-archive': 'apk',
  'application/json': 'json', 'application/epub+zip': 'epub', 'image/jpeg': 'jpg', 'image/png': 'png',
  'image/gif': 'gif', 'image/webp': 'webp', 'image/svg+xml': 'svg', 'video/mp4': 'mp4', 'video/webm': 'webm',
  'audio/mpeg': 'mp3', 'audio/mp4': 'm4a', 'audio/ogg': 'ogg', 'audio/wav': 'wav', 'text/plain': 'txt',
  'text/html': 'html', 'text/csv': 'csv', 'application/x-xpinstall': 'xpi', 'application/x-chrome-extension': 'crx',
  'application/msword': 'doc', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx'
};

export function extForMime(mime: string): string {
  return MIME_EXT[(mime || '').split(';')[0].trim().toLowerCase()] || '';
}

const EXT_MIME: Record<string, string> = {
  'html': 'text/html', 'htm': 'text/html', 'xhtml': 'application/xhtml+xml', 'js': 'text/javascript', 'mjs': 'text/javascript',
  'css': 'text/css', 'json': 'application/json', 'map': 'application/json', 'png': 'image/png', 'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg', 'gif': 'image/gif', 'webp': 'image/webp', 'svg': 'image/svg+xml', 'ico': 'image/x-icon',
  'bmp': 'image/bmp', 'avif': 'image/avif', 'woff': 'font/woff', 'woff2': 'font/woff2', 'ttf': 'font/ttf', 'otf': 'font/otf',
  'wasm': 'application/wasm', 'txt': 'text/plain', 'md': 'text/plain', 'csv': 'text/csv', 'xml': 'text/xml', 'pdf': 'application/pdf',
  'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'ogg': 'audio/ogg', 'wav': 'audio/wav', 'mp4': 'video/mp4', 'webm': 'video/webm',
  'mkv': 'video/x-matroska', 'mov': 'video/quicktime', 'zip': 'application/zip', 'apk': 'application/vnd.android.package-archive'
};

export function mimeForExt(ext: string): string {
  return EXT_MIME[ext.toLowerCase()] || 'application/octet-stream';
}

/** Resolves a relative address (as in a manifest or a feed) against a base. */
export function join(base: string, rel: string): string {
  if (/^[a-z][a-z0-9+.-]*:/i.test(rel)) {
    return rel;
  }
  const a = parse(base);
  if (!a) {
    return rel;
  }
  const origin = a.scheme + '://' + a.host + (a.port ? ':' + a.port : '');
  if (rel.startsWith('//')) {
    return a.scheme + ':' + rel;
  }
  const cut = rel.search(/[?#]/);
  const tail = cut >= 0 ? rel.substring(cut) : '';
  const path = cut >= 0 ? rel.substring(0, cut) : rel;
  if (!path) {
    return origin + a.path + tail;
  }
  return origin + normalize(path.startsWith('/') ? path : a.path.substring(0, a.path.lastIndexOf('/') + 1) + path) + tail;
}

/** Removes "." and ".." parts. The result never climbs above the root. */
export function normalize(path: string): string {
  const out: string[] = [];
  const parts = path.split('/');
  for (const p of parts) {
    if (p === '..') {
      out.pop();
    } else if (p !== '.' && p !== '') {
      out.push(p);
    }
  }
  const last = parts[parts.length - 1];
  return '/' + out.join('/') + (out.length && (last === '' || last === '.' || last === '..') ? '/' : '');
}
