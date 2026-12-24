// The island's sums: where it sits, how big it is, and what a page may put in it. No system calls here, so it can be tested.

/** The pill at rest, in the iPhone's own proportions. */
export const PILL_W = 126;
export const PILL_H = 37;
/** With something on both sides of the camera. */
export const COMPACT_W = 217;
export const FLASH_W = 250;
export const GAP = 7;
export const MARGIN = 11;
export const BIG_MAX = 371;
export const BIG_ROUND = 44;
/** One more thing under the big one. */
export const LINE_H = 50;

/** Room for `n` lines on a screen with `free` below the big part. When not all fit, half a line shows that it scrolls. */
export function linesRoom(n: number, free: number): number {
  const most = Math.max(1, Math.min(4, Math.floor(free / LINE_H - 0.5)));
  return n <= 0 ? 0 : (n <= most ? n : most + 0.5) * LINE_H;
}

export interface Spot {
  /** The middle, from the left edge. */
  x: number;
  y: number;
  /** 1 is the iPhone's size. Smaller where the status bar is too thin for it. */
  k: number;
}

export interface Hole {
  left: number;
  top: number;
  width: number;
  height: number;
}

/** Around the camera when that is in the middle; else at the top of the screen, scaled to the status bar. */
export function place(wide: number, bar: number, hole: Hole | null): Spot {
  if (hole && hole.width > 0) {
    const x = hole.left + hole.width / 2;
    if (x > wide / 3 && x < wide * 2 / 3 && hole.top < 60) {
      return { x: x, y: Math.max(2, hole.top + hole.height / 2 - PILL_H / 2), k: 1 };
    }
  }
  if (bar >= 48) {
    return { x: wide / 2, y: MARGIN, k: 1 };
  }
  const k = Math.min(1, Math.max(0.75, (bar - 4) / PILL_H));
  return { x: wide / 2, y: 2, k: k };
}

/** 65 -> "1:05", 3661 -> "1:01:01". */
export function clock(ms: number): string {
  const s = Math.max(0, Math.ceil(ms / 1000));
  const two = (n: number) => String(n).padStart(2, '0');
  const h = Math.floor(s / 3600);
  const m = Math.floor(s / 60) % 60;
  return h > 0 ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
}

// ---- the outline. Apple's corners don't start with a jolt like a plain rounded one: they lean into the turn.

/** One corner as offsets from its tip, in radii: six numbers a curve, x then y. */
const SOFT = [1.52866, 0, 1.08849, 0, 0.86841, 0, 0.66993, 0.0655, 0.63149, 0.07491, 0.37282, 0.16906, 0.16906, 0.37282, 0.07491, 0.63149,
  0, 0.86841, 0, 1.08849, 0, 1.52866];
/** The same points on a plain quarter circle, for when there is no room to lean: the ends of the pill. */
const PLAIN = [1, 0, 0.82446, 0, 0.65202, 0.0462, 0.5, 0.13397, 0.5, 0.13397, 0.34798, 0.22174, 0.22174, 0.34798, 0.13397, 0.5,
  0.0462, 0.65202, 0, 0.82446, 0, 1];

/** An SVG path, `left` from the edge, everything times `px`. */
export function outline(left: number, w: number, h: number, r: number, px: number): string {
  const round = Math.max(0.01, Math.min(r, h / 2, w / 2));
  const t = Math.max(0, Math.min(1, (Math.min(w, h) / 2 / round - 1) / 0.52866));
  const c: number[] = SOFT.map((v, i) => (PLAIN[i] + (v - PLAIN[i]) * t) * round);
  const at = (x: number, y: number) => `${((left + x) * px).toFixed(2)} ${(y * px).toFixed(2)}`;
  // Each corner is the same list, read forwards or backwards and mirrored.
  const corner = (first: string, back: boolean, x: (v: number) => number, y: (v: number) => number) => {
    const p: string[] = [];
    for (let i = 0; i < 11; i++) {
      const n = back ? 10 - i : i;
      p.push(at(x(c[n * 2]), y(c[n * 2 + 1])));
    }
    return back ? `${first}${p[0]} C${p[1]} ${p[2]} ${p[3]} C${p[4]} ${p[5]} ${p[6]} L${p[7]} C${p[8]} ${p[9]} ${p[10]} ` :
      `${first}${p[0]} C${p[1]} ${p[2]} ${p[3]} L${p[4]} C${p[5]} ${p[6]} ${p[7]} C${p[8]} ${p[9]} ${p[10]} `;
  };
  return corner('M', false, v => w - v, v => v) + corner('L', true, v => w - v, v => h - v) +
    corner('L', false, v => v, v => h - v) + corner('L', true, v => v, v => v) + 'Z';
}

/** A colour out of a cover, made light and calm enough to read on black. */
export function glow(r: number, g: number, b: number): string {
  const top = Math.max(r, g, b, 1);
  const hex = (v: number) => {
    const lit = v / top * 235;
    return Math.round(lit * 0.72 + 235 * 0.28).toString(16).padStart(2, '0');
  };
  return ('#' + hex(r) + hex(g) + hex(b)).toUpperCase();
}

export interface Playing {
  at: number;
  total: number;
  title: string;
  artist: string;
  art: string;
}

/** What the page answered about its sound. ArkWeb gives a string inside a string. */
export function readPlaying(raw: string): Playing | null {
  try {
    let v = JSON.parse(raw) as unknown;
    if (typeof v === 'string') {
      v = JSON.parse(v);
    }
    const o = v as Record<string, unknown>;
    const num = (x: unknown) => typeof x === 'number' && isFinite(x) && x > 0 ? x : 0;
    const line = (x: unknown) => typeof x === 'string' ? x.trim().slice(0, 120) : '';
    const art = typeof o['art'] === 'string' && o['art'].length < 2048 && o['art'].startsWith('https://') ? o['art'] : '';
    return { at: num(o['at']), total: num(o['total']), title: line(o['title']), artist: line(o['artist']), art: art };
  } catch (e) {
    return null;
  }
}
