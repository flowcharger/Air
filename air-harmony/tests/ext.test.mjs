import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { load } from './load.mjs';
const M = await load('ext/Match'), C = await load('ext/Crx'), P = await load('ext/Manifest'), D = await load('ext/Dnr');

test('match patterns', () => {
  const t = (p, u) => new M.Matcher([p]).test(u);
  assert.ok(t('*://*.example.com/*', 'https://a.example.com/x?y=1'));
  assert.ok(t('*://*.example.com/*', 'http://example.com:8080/'));
  assert.ok(!t('*://*.example.com/*', 'https://notexample.com/'));
  assert.ok(!t('*://*.example.com/*', 'https://evil.com/?.example.com/'));
  assert.ok(!t('*://*.example.com/*', 'https://evil.com/#.example.com/'));
  assert.ok(t('https://a.com/foo*bar', 'https://a.com/foo1bar'));
  assert.ok(!t('https://a.com/foo', 'https://a.com/foo1'));
  assert.ok(t('<all_urls>', 'https://x/'));
  assert.equal(M.patternSource('nonsense'), '');
});
test('packages and ids', () => {
  for (const s of ['', 'abc', 'x'.repeat(55), 'x'.repeat(56), 'x'.repeat(200)]) {
    assert.equal(Buffer.from(C.sha256(Buffer.from(s))).toString('hex'), crypto.createHash('sha256').update(s).digest('hex'));
  }
  const key = crypto.randomBytes(294);
  const want = [...crypto.createHash('sha256').update(key).digest('hex').slice(0, 32)].map(c => String.fromCharCode(97 + parseInt(c, 16))).join('');
  assert.equal(C.extensionId(key.toString('base64'), ''), want);
  assert.match(C.extensionId('', 'addon@example.org'), /^[a-p]{32}$/);
  const head = Buffer.alloc(16); head.write('Cr24'); head.writeUInt32LE(3, 4); head.writeUInt32LE(1000, 8);
  assert.equal(C.zipOffset(head), 1012);
  assert.equal(C.zipOffset(Buffer.from('PK\x03\x04aaaaaaaaaaaa')), 0);
  assert.equal(C.zipOffset(Buffer.from('<html><html><html>')), -1);
  const id = 'cjpalhdlnbpafiamejdnhcphjbkeiagm';
  assert.equal(C.storeId('https://chromewebstore.google.com/detail/ublock-origin/' + id + '?hl=en'), id);
  assert.equal(C.storeId('https://chrome.google.com/webstore/detail/x/' + id), id);
  assert.equal(C.storeId('https://evil.com/' + id), '');
});
test('manifests', () => {
  const msgs = P.parseMessages('{"AppName":{"message":"Hello"}}');
  const m = P.parseManifest(`{ // comment
    "manifest_version": 3, "name": "__MSG_appName__", "version": "1", "action": {"default_popup": "/p/a.html"},
    "background": {"service_worker": "../../bg.js", "type": "module"}, "icons": {"16": "a16.png", "128": "a128.png"},
    "permissions": ["storage", "tabs"], "host_permissions": ["<all_urls>"],
    "content_scripts": [{"matches": ["https://*/*"], "js": ["c.js"], "world": "MAIN"}],
    "web_accessible_resources": [{"resources": ["img/*"], "matches": ["<all_urls>"]}], }`, msgs);
  assert.equal(m.name, 'Hello'); assert.equal(m.worker, 'bg.js'); assert.equal(m.popup, 'p/a.html'); assert.equal(m.icon, 'a128.png');
  assert.ok(m.module); assert.ok(m.contentScripts[0].mainWorld); assert.equal(m.contentScripts[0].runAt, 'document_idle');
  assert.equal(P.abilities(m)[0].strong, true);
  assert.throws(() => P.parseManifest('{"manifest_version":1}', {}));
  assert.throws(() => P.parseManifest('{"manifest_version":2,"theme":{}}', {}), /theme/);
});
test('declarativeNetRequest', () => {
  const b = 'https://x.airext.local/';
  const q = (url, type = 'script', initiator = 'https://site.com/') => ({ url, type, initiator, method: 'GET' });
  const s = new D.RuleSet([
    { id: 1, action: { type: 'block' }, condition: { urlFilter: '||ads.com^' } },
    { id: 2, priority: 2, action: { type: 'allow' }, condition: { urlFilter: '||ads.com/ok', initiatorDomains: ['site.com'] } },
    { id: 3, action: { type: 'block' }, condition: { urlFilter: '/banner/*/img', domainType: 'thirdParty' } },
    { id: 4, action: { type: 'redirect', redirect: { extensionPath: '/noop.js' } }, condition: { regexFilter: 'track\\.js$' } },
    { id: 5, action: { type: 'upgradeScheme' }, condition: { urlFilter: '|http://up.com', resourceTypes: ['main_frame'] } },
    { id: 6, action: { type: 'block' }, condition: { requestDomains: ['many.org'], excludedInitiatorDomains: ['good.com'] } },
    { id: 7, action: { type: 'redirect', redirect: { transform: { queryTransform: { removeParams: ['utm'] } } } }, condition: { urlFilter: 'q.com', resourceTypes: ['main_frame'] } },
    { id: 8, action: { type: 'block' }, condition: { urlFilter: 'adfoo' } }
  ]);
  const k = (...a) => D.decide([s], q(...a), b);
  assert.equal(k('https://x.ads.com/a').kind, 'block');
  assert.equal(k('https://notads.com/a').kind, '');
  assert.equal(k('https://ads.com/ok').kind, '');
  assert.equal(k('https://ads.com/ok', 'script', 'https://z.com').kind, 'block');
  assert.equal(k('https://ads.com/', 'main_frame', '').kind, '');
  assert.equal(k('https://a.net/banner/1/img').kind, 'block');
  assert.equal(k('https://site.com/banner/1/img').kind, '');
  assert.deepEqual(k('https://a.net/track.js'), { kind: 'redirect', url: b + 'noop.js' });
  assert.equal(k('http://up.com/', 'main_frame', '').url, 'https://up.com/');
  assert.equal(k('https://a.many.org/').kind, 'block');
  assert.equal(k('https://a.many.org/', 'script', 'https://good.com/').kind, '');
  assert.equal(k('https://q.com/?a=1&utm=2', 'main_frame', '').url, 'https://q.com/?a=1');
  assert.equal(k('https://a.net/myadfoobar.js').kind, 'block');
  const big = new D.RuleSet(Array.from({ length: 60000 }, (_, i) => ({ id: i, action: { type: 'block' }, condition: { urlFilter: `||h${i}.example^` } })));
  const t = performance.now();
  for (let i = 0; i < 10000; i++) D.decide([big], q('https://cdn.site.com/static/app/main.' + i + '.js'), b);
  assert.ok(performance.now() - t < 500, 'ten thousand requests against sixty thousand rules');
});
