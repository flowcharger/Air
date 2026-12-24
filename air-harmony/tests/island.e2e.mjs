// The island's question to a page, asked in a real browser: song, singer, cover, place, and a jump.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import assert from 'node:assert/strict';
import { load } from './load.mjs';
const { chromium } = createRequire(import.meta.url)('playwright');
const src = fs.readFileSync(new URL('../entry/src/main/ets/model/Island.ets', import.meta.url), 'utf8');
const pick = n => new RegExp(`readonly ${n}: string = ([\\s\\S]*?);\\n`).exec(src)[1];
const { FIND, ASK } = new Function(`const Island = {}; Island.FIND = ${pick('FIND')}; return { FIND: Island.FIND, ASK: ${pick('ASK')} };`)();
const { readPlaying } = await load('core/Island');
// Two seconds of silence.
const n = 16000, b = Buffer.alloc(44 + n); b.write('RIFF', 0); b.writeUInt32LE(36 + n, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20);
b.writeUInt16LE(1, 22); b.writeUInt32LE(8000, 24); b.writeUInt32LE(8000, 28); b.writeUInt16LE(1, 32); b.writeUInt16LE(8, 34); b.write('data', 36); b.writeUInt32LE(n, 40); b.fill(128, 44);
const w = await chromium.launch(), p = await w.newPage();
await p.route('**/*', r => r.fulfill({ contentType: 'text/html', body: `<meta property="og:image" content="/og.png"><audio src="data:audio/wav;base64,${b.toString('base64')}"></audio>` }));
await p.goto('https://music.example/');
await p.waitForFunction(() => document.querySelector('audio').readyState > 0);
const ask = async () => readPlaying(JSON.stringify(await p.evaluate(ASK)));
let r = await ask();
assert.deepEqual([r.total, r.title, r.art], [2, '', 'https://music.example/og.png']);
await p.evaluate(() => { navigator.mediaSession.metadata = new MediaMetadata({ title: 'Entropy', artist: 'Beach Bunny', artwork: [{ src: '/s.png', sizes: '96x96' }, { src: '/big.png', sizes: '512x512' }] }); });
await p.evaluate(`(function(){${FIND}if(m)m.currentTime=1.5})()`);
r = await ask();
assert.deepEqual([r.at, r.title, r.artist, r.art], [1.5, 'Entropy', 'Beach Bunny', 'https://music.example/big.png']);
await p.evaluate(() => document.querySelector('audio').remove());
assert.equal((await ask()).total, 0);
await w.close();
console.log('ok   the island reads the page\'s song');
