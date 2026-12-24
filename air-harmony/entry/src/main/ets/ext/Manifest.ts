// Reads manifest.json (Chrome MV2, MV3 and Firefox flavours) into one shape.
import { globSource, patternSource } from './Match';
import { normalize } from '../core/Urls';

type Json = Record<string, unknown>;

export interface ContentScript {
  /** Regular expression sources. */
  matches: string[];
  excludes: string[];
  includeGlobs: string[];
  excludeGlobs: string[];
  js: string[];
  css: string[];
  runAt: string;
  allFrames: boolean;
  mainWorld: boolean;
}

export interface RuleFile {
  id: string;
  enabled: boolean;
  path: string;
}

export interface Accessible {
  resources: string[];
  matches: string[];
}

export class Manifest {
  raw: Json = {};
  name: string = '';
  version: string = '';
  description: string = '';
  mv: number = 2;
  geckoId: string = '';
  key: string = '';
  icon: string = '';
  scripts: string[] = [];
  worker: string = '';
  page: string = '';
  module: boolean = false;
  contentScripts: ContentScript[] = [];
  hasAction: boolean = false;
  popup: string = '';
  actionTitle: string = '';
  options: string = '';
  permissions: string[] = [];
  hosts: string[] = [];
  optional: string[] = [];
  optionalHosts: string[] = [];
  ruleFiles: RuleFile[] = [];
  accessible: Accessible[] = [];
  locale: string = '';

  get hasBackground(): boolean {
    return this.scripts.length > 0 || this.worker !== '' || this.page !== '';
  }
}

function strings(v: unknown): string[] {
  return Array.isArray(v) ? v.filter(x => typeof x === 'string') as string[] : [];
}
function str(v: unknown): string {
  return typeof v === 'string' ? v : '';
}
function obj(v: unknown): Json {
  return v && typeof v === 'object' && !Array.isArray(v) ? v as Json : {};
}
/** Paths inside the package, without a leading slash and unable to climb out of it. */
function file(v: unknown): string {
  return str(v) ? normalize('/' + str(v)).substring(1) : '';
}
const isHost = (p: string): boolean => p === '<all_urls>' || p.includes('://');

function biggestIcon(v: unknown): string {
  if (typeof v === 'string') {
    return file(v);
  }
  const o = obj(v);
  const sizes = Object.keys(o).map(Number).filter(n => n > 0).sort((a, b) => a - b);
  const pick = sizes.find(n => n >= 96) || sizes[sizes.length - 1];
  return pick ? file(o[String(pick)]) : '';
}

/** Comments are allowed in Chrome's manifests; JSON.parse does not take them. */
export function parseJson(text: string): unknown {
  const t = text.replace(/^\ufeff/, '');
  try {
    return JSON.parse(t);
  } catch (e) {
    return JSON.parse(t.replace(/("(?:[^"\\]|\\.)*")|\/\/[^\n]*|\/\*[\s\S]*?\*\//g, (_m: string, s: string) => s || '')
      .replace(/("(?:[^"\\]|\\.)*")|,(\s*[}\]])/g, (_m: string, s: string, end: string) => s || end));
  }
}

/** The text of _locales/<locale>/messages.json as key -> message object, keys in lower case. */
export function parseMessages(text: string): Json {
  const out: Json = {};
  const o = obj(parseJson(text));
  Object.keys(o).forEach(k => {
    out[k.toLowerCase()] = o[k];
  });
  return out;
}

export function localize(s: string, messages: Json): string {
  return s.replace(/__MSG_([\w@]+)__/g, (all: string, k: string) => str(obj(messages[k.toLowerCase()])['message']) || all);
}

/** Throws an Error with a readable reason when the manifest can't be used. */
export function parseManifest(text: string, messages: Json): Manifest {
  const raw = obj(parseJson(text));
  const m = new Manifest();
  m.raw = raw;
  m.mv = Number(raw['manifest_version']);
  if (m.mv !== 2 && m.mv !== 3) {
    throw new Error('This extension is made for a browser version that is not supported.');
  }
  if (raw['theme'] && !raw['background'] && !raw['content_scripts']) {
    throw new Error('This is a theme, not an extension.');
  }
  m.name = localize(str(raw['name']), messages).trim() || 'Extension';
  m.version = str(raw['version']);
  m.description = localize(str(raw['description']), messages);
  m.key = str(raw['key']);
  m.locale = str(raw['default_locale']);
  m.geckoId = str(obj(obj(raw['browser_specific_settings'])['gecko'] || obj(raw['applications'])['gecko'])['id']);

  const bg = obj(raw['background']);
  m.worker = file(bg['service_worker']);
  m.scripts = strings(bg['scripts']).map(file);
  m.page = file(bg['page']);
  m.module = bg['type'] === 'module';
  if (m.worker && (m.scripts.length || m.page)) {
    // Cross-browser packages carry both. The event page is the closer fit here: it is a real page too.
    m.worker = '';
  }

  const actionRaw = raw['action'] || raw['browser_action'] || raw['page_action'];
  const action = obj(actionRaw);
  m.hasAction = !!actionRaw;
  m.popup = file(action['default_popup']);
  m.actionTitle = localize(str(action['default_title']), messages);
  m.icon = biggestIcon(raw['icons']) || biggestIcon(action['default_icon']);
  m.options = file(obj(raw['options_ui'])['page']) || file(raw['options_page']);

  const perms = strings(raw['permissions']);
  m.permissions = perms.filter(p => !isHost(p));
  m.hosts = perms.filter(isHost).concat(strings(raw['host_permissions']));
  const opt = strings(raw['optional_permissions']);
  m.optional = opt.filter(p => !isHost(p));
  m.optionalHosts = opt.filter(isHost).concat(strings(raw['optional_host_permissions']));

  const list = Array.isArray(raw['content_scripts']) ? raw['content_scripts'] as unknown[] : [];
  for (const v of list) {
    const c = obj(v);
    const matches = strings(c['matches']);
    m.contentScripts.push({
      matches: matches.map(patternSource).filter(s => s),
      excludes: strings(c['exclude_matches']).map(patternSource).filter(s => s),
      includeGlobs: strings(c['include_globs']).map(globSource),
      excludeGlobs: strings(c['exclude_globs']).map(globSource),
      js: strings(c['js']).map(file), css: strings(c['css']).map(file),
      runAt: str(c['run_at']) || 'document_idle', allFrames: c['all_frames'] === true, mainWorld: c['world'] === 'MAIN'
    });
    // Firefox and Chrome both let content scripts reach the pages they are declared for.
    matches.forEach(p => {
      if (!m.hosts.includes(p)) {
        m.hosts.push(p);
      }
    });
  }

  const rules = obj(raw['declarative_net_request'])['rule_resources'];
  for (const v of Array.isArray(rules) ? rules as unknown[] : []) {
    const r = obj(v);
    m.ruleFiles.push({ id: str(r['id']), enabled: r['enabled'] === true, path: file(r['path']) });
  }

  const war = Array.isArray(raw['web_accessible_resources']) ? raw['web_accessible_resources'] as unknown[] : [];
  const flat = strings(war);
  if (flat.length) {
    m.accessible.push({ resources: flat.map(p => globSource(p.replace(/^\//, ''))), matches: [patternSource('<all_urls>')] });
  }
  for (const v of war) {
    const w = obj(v);
    if (strings(w['resources']).length) {
      m.accessible.push({
        resources: strings(w['resources']).map(p => globSource(p.replace(/^\//, ''))),
        matches: strings(w['matches']).map(patternSource).filter(s => s)
      });
    }
  }
  return m;
}

export interface Ability {
  text: string;
  strong: boolean;
}

const SAYS: Record<string, Ability> = {
  'tabs': { text: 'See the pages you have open', strong: true },
  'cookies': { text: 'Read and change cookies', strong: true },
  'webRequest': { text: 'Watch and block network requests', strong: true },
  'webRequestBlocking': { text: 'Watch and block network requests', strong: true },
  'declarativeNetRequest': { text: 'Block content on the pages you visit', strong: false },
  'declarativeNetRequestWithHostAccess': { text: 'Block content on the pages you visit', strong: false },
  'downloads': { text: 'Manage downloads', strong: false },
  'history': { text: 'Read your browsing history', strong: true },
  'bookmarks': { text: 'Read and change your bookmarks', strong: false },
  'clipboardRead': { text: 'Read what you copied', strong: true },
  'clipboardWrite': { text: 'Copy to the clipboard', strong: false },
  'geolocation': { text: 'Know your location', strong: true },
  'nativeMessaging': { text: 'Talk to other apps on this device (not available in Air)', strong: false },
  'notifications': { text: 'Show notifications', strong: false },
  'privacy': { text: 'Change privacy settings (not available in Air)', strong: false },
  'proxy': { text: 'Control how you connect to the internet (not available in Air)', strong: false },
  'storage': { text: 'Keep its own settings and data', strong: false },
  'unlimitedStorage': { text: 'Keep its own settings and data', strong: false },
  'contextMenus': { text: 'Add items to page menus', strong: false },
  'menus': { text: 'Add items to page menus', strong: false },
  'management': { text: 'See your other extensions', strong: true }
};

/** What the "Add extension?" sheet lists. */
export function abilities(m: Manifest): Ability[] {
  const out: Ability[] = [];
  if (m.hosts.some(p => p === '<all_urls>' || /^[^:]+:\/\/\*\//.test(p) || /^[^:]+:\/\/\*\.[a-z]+\//.test(p))) {
    out.push({ text: 'Read and change your data on every website you visit', strong: true });
  } else if (m.hosts.length) {
    const names = Array.from(new Set(m.hosts.map(p => p.replace(/^[^:]+:\/\/(\*\.)?/, '').split('/')[0])));
    out.push({ text: 'Read and change your data on ' + (names.length <= 3 ? names.join(', ') : names.length + ' sites'), strong: false });
  }
  for (const p of m.permissions) {
    const a = SAYS[p];
    if (a && !out.some(o => o.text === a.text)) {
      out.push(a);
    }
  }
  return out;
}
