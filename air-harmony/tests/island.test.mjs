import test from 'node:test';
import assert from 'node:assert/strict';
import { load } from './load.mjs';
const I = await load('core/Island');

test('the island sits around a camera in the middle, and else fits the status bar', () => {
  const s = I.place(360, 40, { left: 168, top: 8, width: 24, height: 24 });
  assert.deepEqual(s, { x: 180, y: 2, k: 1 });
  assert.equal(I.place(393, 54, { left: 184, top: 18, width: 25, height: 25 }).y, 12);
  assert.equal(I.place(360, 40, { left: 10, top: 8, width: 24, height: 24 }).x, 180, 'a camera in the corner is left alone');
  assert.deepEqual(I.place(393, 59, null), { x: 196.5, y: 11, k: 1 });
  const thin = I.place(1280, 24, null);
  assert.ok(thin.k === 0.75 && thin.x === 640);
});

test('timer text', () => {
  assert.deepEqual([0, 999, 65000, 3661000, -5].map(I.clock), ['0:00', '0:01', '1:05', '1:01:01', '0:00']);
});

test('more things at once make it longer, until the screen is full', () => {
  assert.deepEqual([0, 1, 4, 5, 20].map(n => I.linesRoom(n, 700)), [0, 50, 200, 225, 225]);
  assert.equal(I.linesRoom(6, 150), 125, 'a phone on its side');
  assert.equal(I.linesRoom(3, 10), 75);
});

test('the outline is closed, stays inside, and turns from pill to soft corners without a jump', () => {
  const nums = p => p.match(/-?[\d.]+/g).map(Number);
  for (const [w, h, r] of [[126, 37, 18.5], [217, 37, 18.5], [371, 84, 42], [371, 184, 44], [390, 200, 44]]) {
    const p = I.outline(10, w, h, r, 1), n = nums(p);
    assert.ok(p.startsWith('M') && p.trimEnd().endsWith('Z') && !p.includes('NaN'));
    n.forEach((v, i) => assert.ok(i % 2 ? v >= 0 && v <= h : v >= 10 && v <= 10 + w, p));
  }
  const a = nums(I.outline(0, 371, 100, 44, 1)), b = nums(I.outline(0, 371, 100.5, 44, 1));
  a.forEach((v, i) => assert.ok(Math.abs(v - b[i]) < 1));
});

test('what a page says about its song', () => {
  const s = JSON.stringify({ at: 170.4, total: 221, title: ' Entropy ', artist: 'Beach Bunny', art: 'https://x.example/a.jpg' });
  assert.deepEqual(I.readPlaying(JSON.stringify(s)), { at: 170.4, total: 221, title: 'Entropy', artist: 'Beach Bunny', art: 'https://x.example/a.jpg' });
  assert.equal(I.readPlaying(JSON.stringify({ art: 'file:///data/x', at: -1 })).art, '');
  assert.equal(I.readPlaying('null'), null);
  assert.equal(I.readPlaying(''), null);
  assert.equal(I.glow(0, 0, 0).length, 7);
  assert.equal(I.glow(120, 80, 160), I.glow(60, 40, 80), 'a dark cover gives the same light colour');
});
