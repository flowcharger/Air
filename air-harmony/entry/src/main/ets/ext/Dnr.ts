// declarativeNetRequest: block, allow, redirect and upgradeScheme rules, decided inside the app.
// Large lists (tens of thousands of rules) are indexed so that one request only tests a handful of them.
import { fullHost, parse, sameSite } from '../core/Urls';

type Json = Record<string, unknown>;

interface Rule {
  id: number;
  priority: number;
  action: string;
  redirect: Json;
  re: RegExp | null;
  filter: string;
  caseSensitive: boolean;
  domains: string[];
  notDomains: string[];
  initiators: string[];
  notInitiators: string[];
  types: string[];
  notTypes: string[];
  third: string;
  methods: string[];
}

export interface Outcome {
  /** "", "block", "redirect" or "upgrade" */
  kind: string;
  url: string;
}

const NONE: Outcome = { kind: '', url: '' };
/** Chrome's order when priorities tie. */
const ORDER = ['allow', 'allowAllRequests', 'block', 'upgradeScheme', 'redirect'];

function strings(v: unknown): string[] {
  return Array.isArray(v) ? v.filter(x => typeof x === 'string') as string[] : [];
}

function filterRegex(f: string, caseSensitive: boolean): RegExp {
  let s = f;
  let head = '';
  let tail = '';
  if (s.startsWith('||')) {
    head = '^[a-z][a-z0-9+.-]*:\\/\\/(?:[^/?#]*\\.)?';
    s = s.substring(2);
  } else if (s.startsWith('|')) {
    head = '^';
    s = s.substring(1);
  }
  if (s.endsWith('|')) {
    tail = '$';
    s = s.substring(0, s.length - 1);
  }
  const body = s.replace(/[.+?${}()|[\]\\\/]/g, '\\$&').replace(/\*+/g, '.*').replace(/\^/g, '(?:[^\\w.%-]|$)');
  return new RegExp(head + body + tail, caseSensitive ? '' : 'i');
}

function under(host: string, list: string[]): boolean {
  return list.some(d => host === d || host.endsWith('.' + d));
}

function toRule(v: unknown): Rule | null {
  const r = v as Json;
  const c = (r['condition'] || {}) as Json;
  const a = (r['action'] || {}) as Json;
  const lower = (k: string): string[] => strings(c[k]).map(d => d.toLowerCase());
  const rule: Rule = {
    id: Number(r['id']), priority: Number(r['priority'] || 1), action: String(a['type'] || ''), redirect: (a['redirect'] || {}) as Json,
    re: null, filter: String(c['urlFilter'] || ''), caseSensitive: c['isUrlFilterCaseSensitive'] === true,
    domains: lower('requestDomains'), notDomains: lower('excludedRequestDomains'),
    initiators: lower('initiatorDomains').concat(lower('domains')), notInitiators: lower('excludedInitiatorDomains').concat(lower('excludedDomains')),
    types: strings(c['resourceTypes']), notTypes: strings(c['excludedResourceTypes']), third: String(c['domainType'] || ''),
    methods: strings(c['requestMethods']).map(m => m.toLowerCase())
  };
  if (!ORDER.includes(rule.action)) {
    return null;
  }
  if (typeof c['regexFilter'] === 'string') {
    try {
      rule.re = new RegExp((c['regexFilter'] as string).replace(/^\(\?i\)/, ''), rule.caseSensitive ? '' : 'i');
    } catch (e) {
      return null;
    }
  }
  return rule;
}

/** The host an anchored "||example.com^" filter is about, or "". */
function anchorHost(r: Rule): string {
  const m = r.re ? null : /^\|\|([a-z0-9-]+(?:\.[a-z0-9-]+)+)(?=[\^/|:]|$)/i.exec(r.filter);
  return m ? m[1].toLowerCase() : '';
}

/** The longest plain word a filter needs, so rules can be found by the words in an address. */
function tokenOf(r: Rule): string {
  if (r.re || !r.filter) {
    return '';
  }
  // A word touching * or the edge of the filter may be part of a longer word in the address, so it is not used.
  let best = '';
  const re = /[a-z0-9]{3,}/gi;
  for (let m = re.exec(r.filter); m; m = re.exec(r.filter)) {
    const before = r.filter[m.index - 1];
    const after = r.filter[m.index + m[0].length];
    if (before !== undefined && after !== undefined && before !== '*' && after !== '*' && m[0].length > best.length) {
      best = m[0].toLowerCase();
    }
  }
  return best;
}

export class RuleSet {
  readonly count: number;
  private byHost: Map<string, Rule[]> = new Map<string, Rule[]>();
  private byToken: Map<string, Rule[]> = new Map<string, Rule[]>();
  private rest: Rule[] = [];

  constructor(rules: unknown[]) {
    let n = 0;
    for (const v of rules) {
      const r = toRule(v);
      if (!r) {
        continue;
      }
      n++;
      const hosts = r.domains.length ? r.domains : (anchorHost(r) ? [anchorHost(r)] : []);
      const token = hosts.length ? '' : tokenOf(r);
      if (hosts.length) {
        hosts.forEach(h => RuleSet.put(this.byHost, h, r));
      } else if (token) {
        RuleSet.put(this.byToken, token, r);
      } else {
        this.rest.push(r);
      }
    }
    this.count = n;
  }

  private static put(map: Map<string, Rule[]>, k: string, r: Rule): void {
    const l = map.get(k);
    if (l) {
      l.push(r);
    } else {
      map.set(k, [r]);
    }
  }

  candidates(url: string, host: string, visit: (r: Rule) => void): void {
    for (let h = host; h;) {
      (this.byHost.get(h) || []).forEach(visit);
      const i = h.indexOf('.');
      h = i < 0 ? '' : h.substring(i + 1);
    }
    if (this.byToken.size) {
      new Set<string>(url.toLowerCase().match(/[a-z0-9]{3,}/g) || []).forEach(t => (this.byToken.get(t) || []).forEach(visit));
    }
    this.rest.forEach(visit);
  }
}

export interface NetRequest {
  url: string;
  /** Address of the page asking, or "" for a page being opened. */
  initiator: string;
  type: string;
  method: string;
}

function applies(r: Rule, q: NetRequest, host: string, from: string): boolean {
  if (r.types.length ? !r.types.includes(q.type) : (r.notTypes.length ? r.notTypes.includes(q.type) : q.type === 'main_frame')) {
    return false;
  }
  if ((r.methods.length && !r.methods.includes(q.method.toLowerCase())) || (r.domains.length && !under(host, r.domains)) ||
    (r.notDomains.length && under(host, r.notDomains))) {
    return false;
  }
  if ((r.initiators.length && (!from || !under(from, r.initiators))) || (r.notInitiators.length && from && under(from, r.notInitiators))) {
    return false;
  }
  if (r.third) {
    const third = !!from && !sameSite(host, from);
    if (third !== (r.third === 'thirdParty')) {
      return false;
    }
  }
  if (!r.re && r.filter) {
    r.re = filterRegex(r.filter, r.caseSensitive);
  }
  return !r.re || r.re.test(q.url);
}

function transform(url: string, t: Json): string {
  const a = parse(url);
  if (!a) {
    return url;
  }
  let query = a.query;
  if (typeof t['query'] === 'string') {
    query = (t['query'] as string).replace(/^\?/, '');
  } else if (t['queryTransform']) {
    const q = t['queryTransform'] as Json;
    const gone = strings(q['removeParams']);
    const set = (Array.isArray(q['addOrReplaceParams']) ? q['addOrReplaceParams'] : []) as Json[];
    const parts = query.split('&').filter(p => p && !gone.includes(p.split('=')[0]) && !set.some(s => s['key'] === p.split('=')[0]));
    set.forEach(s => parts.push(encodeURIComponent(String(s['key'])) + '=' + encodeURIComponent(String(s['value']))));
    query = parts.join('&');
  }
  const has = (k: string, old: string): string => typeof t[k] === 'string' ? t[k] as string : old;
  const port = has('port', a.port);
  const hash = has('fragment', a.hash).replace(/^#/, '');
  return has('scheme', a.scheme) + '://' + has('host', a.host) + (port ? ':' + port : '') + has('path', a.path) +
    (query ? '?' + query : '') + (hash ? '#' + hash : '');
}

/** The winning rule across an extension's active rule sets. `base` is the extension's own address. */
export function decide(sets: RuleSet[], q: NetRequest, base: string): Outcome {
  const host = fullHost(q.url);
  const from = fullHost(q.initiator);
  const best: Rule[] = [];
  for (const s of sets) {
    s.candidates(q.url, host, (r: Rule) => {
      const b = best[0];
      if (b && (r.priority < b.priority || (r.priority === b.priority && ORDER.indexOf(r.action) >= ORDER.indexOf(b.action)))) {
        return;
      }
      if (applies(r, q, host, from)) {
        best[0] = r;
      }
    });
  }
  const r = best[0];
  if (!r || r.action === 'allow' || r.action === 'allowAllRequests') {
    return NONE;
  }
  if (r.action === 'block') {
    return { kind: 'block', url: '' };
  }
  if (r.action === 'upgradeScheme') {
    return q.url.startsWith('http://') ? { kind: 'upgrade', url: 'https://' + q.url.substring(7) } : NONE;
  }
  const d = r.redirect;
  let to = '';
  if (typeof d['url'] === 'string') {
    to = d['url'] as string;
  } else if (typeof d['extensionPath'] === 'string') {
    to = base.replace(/\/$/, '') + '/' + (d['extensionPath'] as string).replace(/^\//, '');
  } else if (typeof d['regexSubstitution'] === 'string' && r.re) {
    const m = r.re.exec(q.url);
    to = m ? (d['regexSubstitution'] as string).replace(/\\(\d)/g, (_a: string, n: string) => m[Number(n)] || '') : '';
  } else if (d['transform']) {
    to = transform(q.url, d['transform'] as Json);
  }
  return to && to !== q.url && /^(https?|data):/i.test(to) ? { kind: 'redirect', url: to } : NONE;
}
