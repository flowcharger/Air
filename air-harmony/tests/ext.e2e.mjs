// Runs extensions through the real host and shim in Chromium (ArkWeb is Chromium too). Only the phone is faked.
// usage: node tests/ext.e2e.mjs [folder of an unpacked extension] [address to open]
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { load } from './load.mjs';
const { chromium } = createRequire(import.meta.url)('playwright');
const { ExtHost } = await load('ext/ExtHost');
const { mimeForExt, fullHost } = await load('core/Urls');
const here = path.dirname(fileURLToPath(import.meta.url));
const dir = path.resolve(process.argv[2] || path.join(here, 'fixture'));
const real = process.argv[2];
const id = 'abcdefghijklmnopabcdefghijklmnop';

const browser = await chromium.launch();
const context = await browser.newContext({ deviceScaleFactor: 1 });
const views = new Map();
const tabs = [];
const saved = {}, notes = [];
let host, nextTab = 1, nextView = -10, answer = true, bookmarks = [];
const os = {
  tabs: () => tabs.map((t, index) => ({ index, incognito: false, favicon: '', audible: false, muted: false, discarded: false, width: 400, height: 800, zoom: 100, ...t })),
  openTab: (url, active) => { const t = { id: nextTab++, url, title: '', active: false, loading: true }; tabs.push(t); if (active) os.activateTab(t.id); openView(t.id, t.id, url); return t.id; },
  navigateTab: (i, url) => views.get(i).goto(url), activateTab: i => tabs.forEach(t => { t.active = t.id === i; }), muteTab() {}, zoomTab() {},
  closeTab: i => { views.get(i).close(); tabs.splice(tabs.findIndex(t => t.id === i), 1); host.tabRemoved(i); }, reloadTab: i => views.get(i).reload(), historyStep() {},
  runInTab: (i, code) => { views.get(i).evaluate(code).catch(e => errors.push('runInTab ' + e)); return true; },
  poke: w => { views.get(w)?.evaluate('window.dispatchEvent(new Event("airx"))').catch(() => {}); },
  capture: async () => 'data:image/png;base64,', readText: async (e, p) => fs.readFileSync(path.join(dir, p), 'utf8'),
  save: (e, a, j) => { saved[a] = j; }, startBackground: e => { const w = nextView--; host.setBackground(e, w); bgView = openView(w, -1, host.backgroundUrl(host.exts.get(e))); }, stopBackground() {},
  openPopup: (e, p) => { popup = openView(nextView--, -1, host.exts.get(e).base + p); }, confirm: async () => answer, uninstall() {}, changed() {},
  fetch: async c => ({ status: 201, statusText: 'Made', headers: [['x-a', 'b']], body: Buffer.from('api:' + c.method + ':' + Buffer.from(c.body, 'base64')).toString('base64'), url: c.url }),
  cookies: () => 'a=1; b=2', setCookie() {}, notify: (e, i, t, m) => notes.push(t + m), clearNotification() {}, download: () => 1, downloads: () => [], cancelDownload() {}, search() {},
  bookmarks: () => bookmarks, addBookmark: (title, url) => { bookmarks.unshift({ title, url, time: 1 }); }, removeBookmark: u => { bookmarks = bookmarks.filter(b => b.url !== u); },
  history: () => [], removeHistory() {}, closedTabs: () => [], language: () => 'en', version: () => '2.0.0'
};
let bgView, popup;
const errors = [];
const SITE = '<!doctype html><title>Site</title><p id="t">text</p><iframe src="/frame"></iframe><script>window.pageSees=typeof chrome!=="undefined"&&chrome.runtime?"leak":"clean"</script>';

async function serve(route, web, tab) {
  const r = route.request(), url = r.url();
  const cors = { 'access-control-allow-origin': '*' };
  if (url === 'https://bridge.test/') {
    const o = JSON.parse(r.postData());
    return route.fulfill({ headers: cors, body: host.call(web, tab, o.t, o.c, o.j) });
  }
  const main = r.isNavigationRequest() && r.frame().parentFrame() === null;
  const from = (await r.allHeaders()).referer || '';
  const f = host.resolve(url);
  if (f) {
    if (!host.mayRead(f, from, main, tab >= 0)) return route.abort();
    if (f.path === '_generated_background_page.html') return route.fulfill({ contentType: 'text/html', body: host.preparePage(f.ext, host.backgroundPage(f.ext)) });
    const file = path.join(dir, f.path);
    if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) return route.fulfill({ status: 404, body: '' });
    const type = mimeForExt(path.extname(file).slice(1));
    let body = fs.readFileSync(file);
    if (type === 'text/html') body = host.preparePage(f.ext, host.localizeText(f.ext, body.toString()));
    if (type === 'text/css') body = host.localizeText(f.ext, body.toString());
    return route.fulfill({ headers: { ...cors, 'content-type': type }, body });
  }
  const t = tabs.find(i => i.id === tab);
  const kind = main ? 'main_frame' : { document: 'sub_frame', script: 'script', image: 'image', stylesheet: 'stylesheet', fetch: 'xmlhttprequest', xhr: 'xmlhttprequest' }[r.resourceType()] || 'other';
  const d = host.request({ url, initiator: main ? '' : t?.url || '', type: kind, method: r.method() }, tab);
  if (d.kind === 'block') return route.abort();
  if (main && t) { t.url = url; host.tabUpdated(tab, { status: 'loading', url }); }
  if (fullHost(url).endsWith('.test') || !real) return route.fulfill({ headers: cors, contentType: url.endsWith('.js') ? 'text/javascript' : 'text/html', body: url.includes('site.test') && main ? SITE : 'ok' });
  return route.continue();
}
async function openView(web, tab, url) {
  const p = await context.newPage();
  views.set(web, p);
  p.on('pageerror', e => errors.push(`${tab < 0 ? 'ext' : 'page'} error: ${e.message}`));
  p.on('console', m => { if (m.type() === 'error' && process.env.VERBOSE) console.log('[console]', m.text().slice(0, 300)); });
  await p.route('**/*', r => serve(r, web, tab).catch(e => { errors.push('serve ' + e); r.abort().catch(() => {}); }));
  await p.addInitScript(() => {
    const X = XMLHttpRequest;
    window.airExt = { call(t, c, j) { const x = new X(); x.open('POST', 'https://bridge.test/', false); x.send(JSON.stringify({ t, c, j })); return x.responseText; } };
  });
  for (const s of host.frameShims()) await p.addInitScript(s.code);
  if (tab >= 0) for (const s of host.contentScripts()) await p.addInitScript(s.code);
  p.on('load', () => { const t = tabs.find(i => i.id === tab); if (t) { t.loading = false; host.tabUpdated(tab, { status: 'complete' }); } });
  if (url) await p.goto(url).catch(e => errors.push('goto ' + e.message.split('\n')[0]));
  return p;
}
const until = async (f, what) => { for (let i = 0; i < 100; i++) { const v = await f().catch(() => null); if (v) return v; await new Promise(r => setTimeout(r, 50)); } throw new Error('timed out: ' + what + '\n' + errors.join('\n')); };

host = new ExtHost(os);
host.shim = fs.readFileSync(path.join(here, '../entry/src/main/resources/rawfile/ext/shim.js'), 'utf8').replace(/^(\s*\/\/[^\n]*\n)+/, '').trim();
const manifest = fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8');
const loc = JSON.parse(manifest.replace(/^\ufeff/, '')).default_locale;
const t0 = Date.now();
const x = await host.load({ id, manifest, messages: loc ? fs.readFileSync(path.join(dir, `_locales/${loc}/messages.json`), 'utf8') : '', enabled: true, local: '', sync: '', state: '' }, 'install');
const bg = await bgView;

if (real) {
  await until(async () => x.backgroundReady || !x.manifest.hasBackground, 'background').catch(e => console.log(e.message));
  const n = os.openTab(process.argv[3] || 'https://site.test/', true);
  await until(async () => tabs.find(t => t.id === n && !t.loading), 'page');
  await new Promise(r => setTimeout(r, 2500));
  console.log(x.name, x.manifest.version, '| background ready:', x.backgroundReady, '| static rules:', [...x.staticRules.values()].reduce((a, r) => a + r.count, 0), '| content bundles:', host.contentScripts().length, '|', Date.now() - t0, 'ms');
  if (process.env.SHOT) await views.get(n).screenshot({ path: process.env.SHOT });
  if (x.popup) { host.press(id); const p = await popup; await new Promise(r => setTimeout(r, 1500)); await p.setViewportSize({ width: 380, height: 560 }); console.log('popup text:', (await p.evaluate(() => document.body.innerText)).replace(/\s+/g, ' ').slice(0, 200)); if (process.env.SHOT) await p.screenshot({ path: process.env.SHOT.replace('.png', '-popup.png') }); }
  console.log(errors.length ? 'errors:\n' + [...new Set(errors)].slice(0, 15).join('\n') : 'no script errors');
  await browser.close(); process.exit(0);
}

const ok = m => console.log('ok   ' + m);
await until(async () => (await bg.evaluate('log')).includes('installed:install'), 'onInstalled'); ok('service worker runs, onInstalled fires');
assert.equal(await bg.evaluate('imported'), 'Hi Air!'); ok('importScripts and i18n placeholders');
const one = os.openTab('https://site.test/', true), page = await until(async () => views.get(one), 'tab');
const attr = n => page.evaluate(k => document.documentElement.getAttribute(k), n);
assert.deepEqual(JSON.parse(await until(() => attr('data-reply'), 'reply')), { got: 'top', tab: one, frame: 0 }); ok('content script message with async reply');
assert.equal(await attr('data-shared'), 'shared:string'); ok('content script files share one scope across run_at stages');
assert.equal(await until(() => attr('data-port'), 'port'), 'e1'); ok('ports work both ways, early messages kept');
const frame = page.frames()[1];
assert.deepEqual(JSON.parse(await until(() => frame.evaluate(() => document.documentElement.getAttribute('data-reply')), 'frame reply')), { got: 'frame', tab: one, frame: 'sub' }); ok('frames inside a page get answers too');
assert.equal(await page.evaluate('window.pageSees'), 'clean'); assert.equal(await page.evaluate('window.mainWorld'), 'clean'); ok('the page itself never sees chrome.*');
assert.equal(await page.evaluate(() => getComputedStyle(document.getElementById('t')).color), 'rgb(1, 2, 3)'); ok('content CSS');
assert.deepEqual(await bg.evaluate(t => chrome.tabs.sendMessage(t, { ping: 7 }, { frameId: 0 }), one), { pong: 7, top: true, from: true }); ok('tabs.sendMessage');
await bg.evaluate(() => chrome.storage.local.set({ k: { a: [1, null] } }));
assert.deepEqual(await bg.evaluate(() => chrome.storage.local.get({ k: 0, d: 5 })), { k: { a: [1, null] }, d: 5 });
assert.equal(await until(() => attr('data-changed'), 'onChanged'), 'local:{"k":{"newValue":{"a":[1,null]}}}'); assert.equal(saved.local, '{"k":{"a":[1,null]}}'); ok('storage, defaults, onChanged, saved');
assert.deepEqual(await bg.evaluate(t => chrome.scripting.executeScript({ target: { tabId: t }, args: [2], func: async n => document.title + n + (await chrome.storage.local.get('k')).k.a[0] }), one), [{ frameId: 0, documentId: '0', result: 'Site21' }]); ok('scripting.executeScript with async function');
assert.match(await bg.evaluate(t => chrome.scripting.executeScript({ target: { tabId: t }, func: () => { throw new Error('boom'); } }).catch(e => e.message), one), /boom/); ok('errors come back');
assert.equal((await bg.evaluate(() => chrome.tabs.query({ active: true, currentWindow: true })))[0].title !== undefined, true); ok('tabs.query');
assert.match(await bg.evaluate(() => new Promise(r => chrome.tabs.get(999, () => r(chrome.runtime.lastError.message)))), /No tab/); ok('callbacks and lastError');
assert.equal(await page.evaluate(() => fetch('https://ads.test/x').then(() => 'loaded', () => 'blocked')), 'blocked'); ok('declarativeNetRequest static rules block');
await bg.evaluate(() => chrome.declarativeNetRequest.updateDynamicRules({ addRules: [{ id: 9, action: { type: 'block' }, condition: { urlFilter: 'dyn' } }] }));
assert.equal(await page.evaluate(() => fetch('/dyn').then(() => 'loaded', () => 'blocked')), 'blocked'); assert.match(saved.state, /dyn/); ok('dynamic rules block and are saved');
await page.evaluate(() => fetch('/learn')); await new Promise(r => setTimeout(r, 200));
assert.equal(await page.evaluate(() => fetch('/learn').then(() => 'loaded', () => 'blocked')), 'blocked'); ok('blocking webRequest: learned after the first request');
assert.deepEqual(await bg.evaluate(async () => { const r = await fetch('https://api.test/v', { method: 'POST', body: 'hé' }); return [r.status, r.headers.get('x-a'), await r.text(), r.url]; }), [201, 'b', 'api:POST:hé', 'https://api.test/v']); ok('fetch with host permission');
assert.match(await bg.evaluate(() => fetch('https://other.test/').then(() => 'open', e => e.message)), /no permission/); ok('fetch without permission is refused');
assert.deepEqual(await bg.evaluate(() => new Promise(r => { const q = new XMLHttpRequest(); q.open('GET', 'https://api.test/x'); q.onload = () => r([q.status, q.responseText, q.getResponseHeader('x-a')]); q.send(); })), [201, 'api:GET:', 'b']); ok('XMLHttpRequest with host permission');
const target = { tab: one, pageUrl: 'https://site.test/', frameUrl: '', linkUrl: '', srcUrl: '', mediaType: '', selection: 'word', editable: false };
const items = host.menuItems(target); assert.equal(items[0].title, 'Look up word'); assert.equal(host.menuItems({ ...target, selection: '' }).length, 0);
host.clickMenu(items[0], target); await until(async () => (await bg.evaluate('log')).includes('menu:word'), 'menu'); ok('context menus');
await bg.evaluate(() => chrome.alarms.create('soon', { when: Date.now() + 100 })); await until(async () => (await bg.evaluate('log')).includes('alarm:soon'), 'alarm'); ok('alarms');
await bg.evaluate(() => chrome.action.setBadgeText({ text: '3' })); assert.equal(host.badgeFor(x, one), '3'); ok('badge');
assert.equal(await bg.evaluate(() => chrome.permissions.contains({ permissions: ['history'] })), false);
answer = false; assert.equal(await bg.evaluate(() => chrome.permissions.request({ permissions: ['history'] })), false);
answer = true; assert.equal(await bg.evaluate(() => chrome.permissions.request({ permissions: ['history'] })), true); assert.deepEqual(await bg.evaluate(() => chrome.history.search({ text: '' })), []); ok('optional permissions ask first');
assert.match(await bg.evaluate(() => chrome.downloads.search({}).catch(e => e.message)), /permission is missing/); ok('APIs without the permission are refused');
await bg.evaluate(() => chrome.bookmarks.create({ title: 'B', url: 'https://b.test/' })); assert.equal((await bg.evaluate(() => chrome.bookmarks.search('b.test'))).length, 1); ok('bookmarks');
host.press(id); const pop = await until(async () => popup && await popup, 'popup'); assert.equal(await pop.title(), x.base + 'x'); ok('pop-up page');
// What a hostile page can try.
assert.equal(await page.evaluate(u => fetch(u).then(r => r.text()), x.base + 'open.txt'), 'open\n');
assert.equal(await page.evaluate(u => fetch(u).then(r => r.text(), () => 'refused'), x.base + 'secret.txt'), 'refused');
assert.equal(await page.evaluate(u => fetch(u).then(r => r.text(), () => 'refused'), x.base + 'popup.html'), 'refused'); ok('a page reads only web-accessible files, never one that carries the token');
assert.match(await page.evaluate(() => airExt.call('', 1, '{"m":"api","id":1,"name":"tabs.query","args":[{}]}')), /invalidated/);
assert.equal(await page.evaluate(() => airExt.call('guess', 0, '{"m":"hello","kind":"page","url":"https://x"}')), '{}'); ok('a page cannot use the bridge without the token');
assert.equal(host.call(one, one, x.pageToken, 0, JSON.stringify({ m: 'hello', kind: 'page', url: x.base, top: false }), 'https://site.test/'), '{}'); ok('even the right token fails from the wrong address');
assert.match(await bg.evaluate(() => chrome.tabs.create({ url: 'javascript:alert(1)' }).catch(e => e.message)), /Illegal URL/); ok('extensions cannot open script addresses');
host.disable(id); await new Promise(r => setTimeout(r, 300)); // the fake bridge's blocking requests must not meet the reload
await page.reload({ timeout: 8000 }); assert.equal(host.contentScripts().length, 0); ok('switching off stops everything');
assert.deepEqual(errors, []); ok('no errors anywhere');
await browser.close();
