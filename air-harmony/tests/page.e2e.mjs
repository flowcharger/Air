// Runs Air's page scripts, put together as in the app, in Chromium. Only the bridge to the phone is faked.
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { load } from './load.mjs';
const { chromium } = createRequire(import.meta.url)('playwright');
const S = await load('web/PageScripts');
const raw = path.join(path.dirname(fileURLToPath(import.meta.url)), '../entry/src/main/resources/rawfile/web/');
const file = n => fs.readFileSync(raw + n + '.js', 'utf8');
const script = S.buildPageScript({ page: file('page'), cosmetic: file('cosmetic'), youtube: file('yt-ads'), keepalive: file('keepalive'), h264: file('h264') });
const translate = file('translate');
const browser = await chromium.launch();
let n = 0;
const ok = (v, what) => { assert.ok(v, what); n++; console.log('ok ' + what); };

/** A page on `url` with `html`; `cfg` is what the app would answer. */
async function open(url, html, cfg) {
  const page = await (await browser.newContext()).newPage();
  const errors = []; page.on('pageerror', e => errors.push(String(e)));
  await page.route('**/*', r => r.request().isNavigationRequest() ? r.fulfill({ contentType: 'text/html', body: html }) : r.fulfill({ body: r.request().url().endsWith('/m.json') ? '{"display":"standalone"}' : '' }));
  await page.addInitScript(`delete window.Notification;window.__sent=[];window.__notify=0;window.airExt={page:function(t){var o=JSON.parse(t);
    if(o.m==='cfg')return ${JSON.stringify(JSON.stringify(cfg))};if(o.m==='notifyState')return String(window.__notify);window.__sent.push(o);return '';}};`);
  await page.addInitScript(script);
  await page.goto(url);
  return { page, errors, sent: m => page.evaluate(m => window.__sent.filter(o => o.m === m), m) };
}
const base = { ads: true, level: 1, bg: true, gpc: true, fp: true, logins: true, notify: 0 };
const FORM = '<html lang="fr"><link rel="manifest" href="/m.json"><form onsubmit="return false"><input name="q" type="search"><input id="u" type="email"><input id="p" type="password"><button id="b">Go</button></form>';

{ // sign-ins, notifications, privacy signals
  const { page, errors, sent } = await open('https://shop.example/', FORM, base);
  ok(await page.evaluate('navigator.globalPrivacyControl===true&&navigator.hardwareConcurrency===4'), 'privacy signal and common hardware answers');
  ok((await sent('page'))[0].manifest === 'https://shop.example/m.json' && (await sent('page'))[0].lang === 'fr', 'manifest and language are reported');
  await page.waitForFunction("window.__sent.some(o=>o.m==='app')", null, { timeout: 5000 }); ok(true, 'an installable site says so');
  await page.focus('#p'); ok((await sent('field')).length === 1, 'a sign-in field asks for saved passwords');
  await page.fill('#u', 'me@x.example'); await page.fill('#p', 's3cret'); await page.click('#b');
  const l = await sent('login'); ok(l.length === 1 && l[0].user === 'me@x.example' && l[0].pass === 's3cret', 'a sign-in is offered for saving, once');
  await page.fill('#u', ''); await page.fill('#p', '');
  const r = await page.evaluate(S.fillCall('a"b', "p'\\\n</script>"));
  ok(r === 'filled' && await page.inputValue('#u') === 'a"b' && (await page.inputValue('#p')).startsWith("p'\\"), 'filling keeps odd characters');
  const asked = page.evaluate('Notification.requestPermission()');
  await page.waitForFunction('window.__sent.some(o=>o.m==="askNotify")');
  await page.evaluate('window.__notify=1;dispatchEvent(new Event("airnotify"))');
  ok(await asked === 'granted' && await page.evaluate('Notification.permission') === 'granted', 'notification permission round trip');
  await page.evaluate('new Notification("Hi",{body:"there"})'); ok((await sent('notify'))[0].body === 'there', 'a notification reaches the phone');
  const px = await page.evaluate(`(function(){var c=document.createElement('canvas');c.width=c.height=200;var g=c.getContext('2d');g.fillStyle='#456789';g.fillRect(0,0,200,200);
    var a=c.toDataURL(),d=g.getImageData(0,0,200,200).data,w=0;for(var i=0;i<d.length;i++)w=Math.max(w,Math.abs(d[i]-[0x45,0x67,0x89,255][i%4]));return [a===c.toDataURL(),w]})()`);
  ok(px[0] && px[1] === 1, 'canvas readings move by one step at most and stay steady');
  assert.deepEqual(errors, []);
}
{ // everything off
  const { page, errors, sent } = await open('https://shop.example/', FORM, { ...base, gpc: false, fp: false, logins: false, ads: false, notify: 2 });
  await page.fill('#p', 'x'); await page.click('#b');
  ok((await sent('login')).length === 0 && await page.evaluate('!navigator.globalPrivacyControl'), 'switched-off features stay off');
  ok(await page.evaluate('Notification.requestPermission()') === 'denied' && (await sent('askNotify')).length === 0, 'a blocked site is not asked about');
  assert.deepEqual(errors, []);
}
{ // the YouTube and other-site scripts at least start cleanly
  for (const u of ['https://m.youtube.com/watch?v=1', 'https://open.spotify.com/']) {
    const { errors } = await open(u, '<body><video></video>', base);
    ok(errors.length === 0, 'scripts start on ' + new URL(u).hostname + ' ' + errors);
  }
}
{ // translation
  const { page, errors, sent } = await open('https://news.example/', '<body><p>Bonjour <a href="/x">monde</a></p><code>laisser</code><p translate="no">Marque</p>', base);
  const call = (...a) => page.evaluate(S.translateCall(translate, ...a));
  ok(await call('start', 0, null) === 'ok', 'translator starts');
  const t = (await sent('translate'))[0]; assert.deepEqual(t.texts, ['Bonjour', 'monde']); n++;
  await call('result', t.id, ['Hello', 'world']);
  ok(await page.innerText('p') === 'Hello world' && await page.getAttribute('a', 'href') === '/x', 'text is replaced, links kept');
  ok(await page.innerText('code') === 'laisser' && await page.innerText('p[translate]') === 'Marque', 'code and names are left alone');
  await page.evaluate('document.body.insertAdjacentHTML("beforeend","<p id=n>Encore</p>")');
  await page.waitForFunction('window.__sent.filter(o=>o.m==="translate").length===2');
  const t2 = (await sent('translate'))[1]; ok(t2.texts.join() === 'Encore', 'only new text is sent later');
  await call('result', t2.id, ['More']); await call('undo', 0, null);
  ok(await page.innerText('p') === 'Bonjour monde' && await page.innerText('#n') === 'Encore', 'undo brings the original back');
  assert.deepEqual(errors, []);
}
await browser.close();
console.log(n + ' checks passed');
