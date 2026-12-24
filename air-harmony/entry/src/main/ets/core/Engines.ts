// Search engines and languages, ported from Engines.kt and Languages.kt.
import { encode, hostOf } from './Urls';

export interface Engine {
  name: string;
  search: string;
  suggest: string;
}

export const CUSTOM_ENGINE = 12;

export const ENGINES: Engine[] = [
  { name: 'Google', search: 'https://www.google.com/search?q=%s', suggest: 'https://suggestqueries.google.com/complete/search?client=firefox&q=%s' },
  { name: 'Brave Search', search: 'https://search.brave.com/search?q=%s', suggest: 'https://search.brave.com/api/suggest?q=%s' },
  { name: 'DuckDuckGo', search: 'https://duckduckgo.com/?q=%s', suggest: 'https://duckduckgo.com/ac/?type=list&q=%s' },
  { name: 'Bing', search: 'https://www.bing.com/search?q=%s', suggest: 'https://api.bing.com/osjson.aspx?query=%s' },
  { name: 'Startpage', search: 'https://www.startpage.com/do/search?q=%s', suggest: '' },
  { name: 'Ecosia', search: 'https://www.ecosia.org/search?q=%s', suggest: 'https://ac.ecosia.org/autocomplete?type=list&q=%s' },
  { name: 'Qwant', search: 'https://www.qwant.com/?q=%s', suggest: '' },
  { name: 'Yahoo', search: 'https://search.yahoo.com/search?p=%s', suggest: '' },
  { name: 'Yandex', search: 'https://yandex.com/search/?text=%s', suggest: '' },
  { name: 'Mojeek', search: 'https://www.mojeek.com/search?q=%s', suggest: '' },
  { name: 'Perplexity', search: 'https://www.perplexity.ai/search?q=%s', suggest: '' },
  { name: 'Wikipedia', search: 'https://en.wikipedia.org/wiki/Special:Search?search=%s&go=Go', suggest: 'https://en.wikipedia.org/w/api.php?action=opensearch&limit=6&search=%s' },
  { name: 'Custom...', search: '', suggest: '' }
];

function clamp(i: number): number {
  return Math.min(Math.max(i, 0), ENGINES.length - 1);
}

export function engineName(index: number, custom: string): string {
  const i = clamp(index);
  return i === CUSTOM_ENGINE ? (hostOf(custom.replace('%s', 'x')) || 'Custom') : ENGINES[i].name;
}

/** The address that searches for `encoded` (already URL-encoded) with the chosen engine. */
export function searchUrl(index: number, encoded: string, custom: string): string {
  const i = clamp(index);
  const template = i === CUSTOM_ENGINE ? (custom.includes('%s') ? custom : ENGINES[0].search) : ENGINES[i].search;
  return template.split('%s').join(encoded);
}

/** The address that returns typed-ahead suggestions, or "" if this engine has no open one. */
export function suggestUrl(index: number, text: string): string {
  const t = ENGINES[clamp(index)].suggest;
  return t ? t.split('%s').join(encode(text)) : '';
}

export interface Lang {
  code: string;
  native: string;
  english: string;
}

export const LANGS: Lang[] = [
  { code: 'en', native: 'English', english: 'English' },
  { code: 'ar', native: 'العربية', english: 'Arabic' },
  { code: 'fr', native: 'Français', english: 'French' },
  { code: 'es', native: 'Español', english: 'Spanish' },
  { code: 'de', native: 'Deutsch', english: 'German' },
  { code: 'pt', native: 'Português', english: 'Portuguese' },
  { code: 'it', native: 'Italiano', english: 'Italian' },
  { code: 'ru', native: 'Русский', english: 'Russian' },
  { code: 'tr', native: 'Türkçe', english: 'Turkish' },
  { code: 'hi', native: 'हिन्दी', english: 'Hindi' },
  { code: 'ur', native: 'اردو', english: 'Urdu' },
  { code: 'fa', native: 'فارسی', english: 'Persian' },
  { code: 'zh', native: '中文', english: 'Chinese' },
  { code: 'ja', native: '日本語', english: 'Japanese' },
  { code: 'ko', native: '한국어', english: 'Korean' },
  { code: 'nl', native: 'Nederlands', english: 'Dutch' },
  { code: 'id', native: 'Bahasa Indonesia', english: 'Indonesian' },
  { code: 'pl', native: 'Polski', english: 'Polish' },
  { code: 'uk', native: 'Українська', english: 'Ukrainian' },
  { code: 'he', native: 'עברית', english: 'Hebrew' }
];

export function findLang(code: string): Lang | undefined {
  const c = code.toLowerCase().split(/[-_]/)[0];
  return LANGS.find(l => l.code === c);
}

export function langName(code: string): string {
  const l = findLang(code);
  return l ? l.native + ' · ' + l.english : '';
}

/** What websites are asked for: the chosen language first, then English as a fallback. */
export function acceptLanguage(code: string): string {
  return !code || code === 'en' ? 'en-US,en;q=0.9' : code + ',en-US;q=0.8,en;q=0.7';
}
