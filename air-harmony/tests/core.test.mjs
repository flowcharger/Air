import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { load } from './load.mjs';

const U = await load('core/Urls');
const { AdBlock, Action } = await load('core/AdBlock');
const V = await load('core/Antivirus');
const T = await load('core/Text');
const L = await load('core/Library');
const F = await load('core/Feed');
const { Logins } = await load('core/Logins');
const raw = n => fs.readFileSync(new URL('../entry/src/main/resources/rawfile/adblock/' + n, import.meta.url), 'utf8');

test('typed text becomes an address or a search', () => {
  const r = (t, e = 1, d = false) => U.resolveInput(t, true, e, '', d);
  assert.equal(r('example.com'), 'https://example.com');
  assert.equal(r('192.168.1.1:8080/x'), 'http://192.168.1.1:8080/x');
  assert.equal(r('localhost:3000'), 'http://localhost:3000');
  assert.equal(r('hello world'), 'https://search.brave.com/search?q=hello+world');
  assert.equal(r('cats & dogs', 0), 'https://www.google.com/search?q=cats+%26+dogs&safe=active');
  assert.equal(r('flappybird', 1, true), 'https://duckduckgo.com/?q=%5Cflappybird');
  assert.equal(r('xn--80ak6aa92e.xn--p1ai'), 'https://xn--80ak6aa92e.xn--p1ai');
  assert.equal(U.resolveInput('a b', false, 12, 'https://s.example/?x=%s&y=%s', false), 'https://s.example/?x=a+b&y=a+b');
});
test('address parsing', () => {
  assert.equal(U.hostOf('https://user:pw@WWW.Example.com:8443/a?b#c'), 'example.com');
  assert.equal(U.originOf('https://Example.com:443/x'), 'https://example.com');
  assert.equal(U.originOf('ftp://a.b'), '');
  assert.equal(U.siteOf('news.bbc.co.uk'), 'bbc.co.uk');
  assert.equal(U.siteOf('a.b.example.com'), 'example.com');
  assert.equal(U.join('https://a.com/x/y.html', '../z.png?q=1'), 'https://a.com/z.png?q=1');
  assert.equal(U.join('https://a.com/x/', '//b.com/i'), 'https://b.com/i');
  assert.equal(U.normalize('/a/../../../etc/passwd'), '/etc/passwd');
  assert.equal(U.display('https://www.example.com/'), 'example.com');
});
test('tracking tags go, everything else stays', () => {
  assert.equal(U.stripTracking('https://a.com/?utm_source=x&id=3&fbclid=9#top'), 'https://a.com/?id=3#top');
  assert.equal(U.stripTracking('https://a.com/?id=3'), 'https://a.com/?id=3');
  assert.equal(U.stripTracking('https://a.com/#/r?utm_source=x'), 'https://a.com/#/r?utm_source=x');
});
test('download names cannot leave the folder', () => {
  assert.equal(U.fileNameFor('https://a/x', 'attachment; filename="../../etc/passwd"', ''), '_.._etc_passwd');
  assert.equal(U.fileNameFor('https://a.com/p/My%20File.pdf?x', '', ''), 'My File.pdf');
  assert.equal(U.fileNameFor('https://a.com/', "attachment; filename*=UTF-8''%D8%A3.zip", ''), 'أ.zip');
  assert.equal(U.fileNameFor('https://a.com/', '', 'application/pdf'), 'download.pdf');
  assert.ok(!U.fileNameFor('https://a.com/', 'attachment; filename="a\u202Egpj.exe"', '').includes('\u202e'));
});
test('ad blocking levels', () => {
  const b = new AdBlock();
  b.load(raw('hosts.txt'), raw('hosts3p.txt'));
  assert.ok(b.size > 40000);
  const page = 'https://news.example.com/';
  const act = (u, l, p = page) => b.check(u, p, l).action;
  assert.equal(act('https://ad.doubleclick.net/x.js', 0), Action.BLOCK);
  assert.equal(act('https://cdn.example.com/app.js', 3), Action.ALLOW);
  assert.equal(act('https://other.net/pagead/x', 1), Action.ALLOW);
  assert.equal(act('https://other.net/pagead/x', 2), Action.BLOCK);
  assert.equal(act('https://other.net/advert/x', 2), Action.ALLOW);
  assert.equal(act('https://other.net/advert/x', 3), Action.BLOCK);
  assert.equal(act('https://other.net/pagead/x.m3u8', 3), Action.ALLOW);
  assert.equal(b.check('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=1', page, 0).file, 'adsbygoogle.js');
  assert.equal(act('https://ad.doubleclick.net/x.js', 3, 'https://www.youtube.com/watch'), Action.ALLOW);
  const third = raw('hosts3p.txt').split('\n')[0].trim();
  assert.equal(act(`https://${third}/a.js`, 0), Action.ALLOW);
  assert.equal(act(`https://${third}/a.js`, 1), Action.BLOCK);
  assert.ok(b.isAdPage('https://www.popads.net/x'));
  assert.ok(!b.isAdPage('https://example.com/'));
});
test('Sentinel', () => {
  const bytes = s => Uint8Array.from(s, c => c.charCodeAt(0));
  assert.match(V.suspiciousAddress('https://paypal.com.evil.example/'), /belongs to evil\.example/);
  assert.match(V.suspiciousAddress('https://google.com@evil.example/'), /real site is evil\.example/);
  assert.equal(V.suspiciousAddress('https://accounts.google.com/'), '');
  assert.equal(V.suspiciousAddress('https://google.github.io/'), '');
  assert.equal(V.scan('photo.jpg', 'https://a', bytes('MZ\x90')).danger, true);
  assert.equal(V.scan('invoice.pdf.exe', 'https://a', bytes('')).danger, true);
  assert.equal(V.scan('eicar.txt', 'https://a', bytes('X5O!EICAR-STANDARD-ANTIVIRUS-TEST-FILE!')).danger, true);
  assert.deepEqual(V.scan('notes.pdf', 'https://a', bytes('%PDF-1.7')), { danger: false, reasons: [] });
});
test('passwords round-trip through CSV', () => {
  const a = new Logins();
  a.save('https://example.com/login', 'me', 'p,"w\n1');
  a.save('https://example.com', 'me', 'new,"pw');
  assert.equal(a.list.length, 1);
  const b = new Logins();
  assert.equal(b.importCsv(a.toCsv()), 1);
  assert.equal(b.list[0].password, 'new,"pw');
  assert.equal(b.importCsv(a.toCsv()), 0);
  assert.equal(b.forHost('www.example.com').length, 1);
  assert.equal(b.forHost('notexample.com').length, 0);
  assert.equal(b.forHost('com').length, 0);
});
test('bookmarks and imports', () => {
  const html = L.bookmarksToHtml([{ title: 'A <b> & "c"', url: 'https://a.com/?x=1&y=2', time: 5000 }], 9000);
  assert.deepEqual(L.parseBookmarksHtml(html, 1), [{ title: 'A <b> & "c"', url: 'https://a.com/?x=1&y=2', time: 5000 }]);
  const out = new L.Imported();
  L.sortImport(html, out, 1);
  L.sortImport('{"Browser History":[{"url":"https://h.com","title":"H","time_usec":2000000}]}', out, 1);
  L.sortImport('{"roots":{"bar":{"children":[{"name":"C","url":"https://c.com"}]}}}', out, 1);
  L.sortImport('name,url,username,password\nx,https://x.com,u,p', out, 1);
  L.sortImport('garbage', out, 1);
  assert.equal(out.bookmarks.length, 2);
  assert.deepEqual(out.history, [{ title: 'H', url: 'https://h.com', time: 2000 }]);
  assert.equal(out.passwordFiles.length, 1);
  assert.equal(out.skipped, 1);
});
test('news feeds', () => {
  const src = { id: 's', name: 'S', feed: 'https://s.com/rss' };
  const rss = `<rss><channel><title>No</title><item><title><![CDATA[Tom &amp; <i>Jerry</i>]]></title><link>http://s.com/1</link>
    <pubDate>Tue, 01 Dec 2026 10:00:00 GMT</pubDate><media:thumbnail width="1" url="http://i.com/a.jpg?a=1&amp;b=2"/></item></channel></rss>`;
  assert.deepEqual(F.parseFeed(rss, src), [{ title: 'Tom & Jerry', link: 'https://s.com/1', time: Date.UTC(2026, 11, 1, 10), image: 'https://i.com/a.jpg?a=1&b=2', source: 's' }]);
  const atom = `<feed><entry><title type="html">T</title><link rel="self" href="https://s.com/self"/><link rel="alternate" href="https://s.com/2"/>
    <published>2026-12-01T10:00:00+00:00</published><content type="html">&lt;img src="https://i.com/b.png"&gt;</content></entry></feed>`;
  const [e] = F.parseFeed(atom, src);
  assert.equal(e.link, 'https://s.com/2');
  assert.equal(e.image, 'https://i.com/b.png');
});
test('figures', () => {
  assert.deepEqual(T.dataSaved(100), { value: '2', unit: 'MB' });
  assert.deepEqual(T.timeSaved(2000), { value: '2', unit: 'm' });
  assert.equal(T.bytesText(1536), '2 kB');
});
