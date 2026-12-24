import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { load } from './load.mjs';
const Z = await load('ext/Zip'), K = await load('web/Kind'), S = await load('web/PageScripts');

test('reads a real zip and refuses unsafe names', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'air-zip-'));
  try {
    execFileSync('python3', ['-c', `
import zipfile,sys
z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED)
z.writestr('ext/manifest.json','{}');z.writestr('ext/js/ü.js','x'*5000);z.comment=b'c'*300;z.close()
z=zipfile.ZipFile(sys.argv[2],'w');z.writestr('../evil.js','x');z.writestr('manifest.json','{}');z.close()`, dir + '/a.zip', dir + '/b.zip']);
    const list = f => {
      const b = new Uint8Array(fs.readFileSync(f)), at = Z.findDirectory(b.subarray(Math.max(0, b.length - 66000)), b.length);
      return Z.readDirectory(b.subarray(at[0], at[0] + at[1]), x => new TextDecoder().decode(x));
    };
    const a = list(dir + '/a.zip');
    assert.deepEqual([...a.names], ['ext/manifest.json', 'ext/js/ü.js']);
    assert.equal(Z.manifestFolder(a.names), 'ext/');
    assert.ok(a.names.every(Z.safeName));
    assert.ok(!list(dir + '/b.zip').names.every(Z.safeName));
    assert.equal(Z.findDirectory(new Uint8Array(100), 100), null);
    for (const bad of ['../x', 'a/../../x', '/etc/x', 'a\\..\\x']) assert.ok(!Z.safeName(bad), bad);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});
test('request kinds', () => {
  const k = (u, h = {}, main = false) => K.resourceKind(u, main, new Map(Object.entries(h)));
  assert.equal(k('https://a/', {}, true), 'main_frame');
  assert.equal(k('https://a/x.png', { 'sec-fetch-dest': 'iframe' }), 'sub_frame');
  assert.equal(k('https://a/x', { accept: 'image/avif,*/*' }), 'image');
  assert.equal(k('https://a.js/api?x=1'), 'xmlhttprequest');
  assert.equal(k('https://a/b.js?v=2'), 'script');
  assert.equal(k('https://a/f.woff2'), 'font');
});
test('error page escapes the address, data addresses split', () => {
  const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
  const html = K.errorPage('https://a/"><script>x</script>', 'plain', esc);
  assert.ok(!html.includes('<script>'));
  assert.ok(!K.errorPage('https://a/', 'danger', esc).includes('Try again'));
  assert.deepEqual(K.readDataUrl('data:image/png;base64,AA%3D%3D'), { mime: 'image/png', base64: true, data: 'AA==' });
  assert.deepEqual(K.readDataUrl('data:,a%20b'), { mime: 'text/plain', base64: false, data: 'a b' });
  assert.equal(K.readDataUrl('https://a/'), null);
});
test('translation answers', () => {
  assert.deepEqual(S.parseTranslation('[["hi","fr"],["you","fr"]]', 2), ['hi', 'you']);
  assert.deepEqual(S.parseTranslation('["hi","fr"]', 1), ['hi']);
  assert.deepEqual(S.parseTranslation('["hi","you"]', 2), ['hi', 'you']);
  assert.equal(S.parseTranslation('["hi"]', 2), null);
  assert.equal(S.parseTranslation('<html>', 1), null);
  assert.ok(S.sameLanguage('en-GB', 'en') && S.sameLanguage('', 'en') && !S.sameLanguage('fr', 'en'));
  assert.ok(S.keepPrivate('mail.google.com') && S.keepPrivate('login.example.com') && !S.keepPrivate('example.com'));
});
