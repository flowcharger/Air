// Extension packages. A .crx is a .zip with a signed header in front; an .xpi is a plain .zip.

/** Where the zip starts inside a package, or -1 when it is not an extension package. `head` is the first 16+ bytes. */
export function zipOffset(head: Uint8Array): number {
  const u32 = (i: number): number => (head[i] | head[i + 1] << 8 | head[i + 2] << 16) + head[i + 3] * 16777216;
  if (head.length < 16) {
    return -1;
  }
  if (head[0] === 0x50 && head[1] === 0x4b && head[2] === 3 && head[3] === 4) {
    return 0;
  }
  if (head[0] === 0x43 && head[1] === 0x72 && head[2] === 0x32 && head[3] === 0x34) {
    const version = u32(4);
    if (version === 2) {
      return 16 + u32(8) + u32(12);
    }
    if (version === 3) {
      return 12 + u32(8);
    }
  }
  return -1;
}

const K: number[] = [];
function constants(): number[] {
  for (let n = 2; K.length < 64; n++) {
    let prime = true;
    for (let d = 2; d * d <= n; d++) {
      if (n % d === 0) {
        prime = false;
        break;
      }
    }
    if (prime) {
      const c = Math.cbrt(n);
      K.push(Math.floor((c - Math.floor(c)) * 4294967296) | 0);
    }
  }
  return K;
}

export function sha256(data: Uint8Array): Uint8Array {
  const k = constants();
  const h = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
  const len = ((data.length + 8) >> 6 << 6) + 64;
  const m = new Uint8Array(len);
  m.set(data);
  m[data.length] = 0x80;
  const view = new DataView(m.buffer);
  view.setUint32(len - 4, data.length * 8);
  view.setUint32(len - 8, Math.floor(data.length / 536870912));
  const w = new Int32Array(64);
  const rot = (x: number, n: number): number => (x >>> n) | (x << (32 - n));
  for (let off = 0; off < len; off += 64) {
    for (let i = 0; i < 16; i++) {
      w[i] = view.getInt32(off + i * 4);
    }
    for (let i = 16; i < 64; i++) {
      const a = w[i - 15];
      const b = w[i - 2];
      w[i] = w[i - 16] + (rot(a, 7) ^ rot(a, 18) ^ (a >>> 3)) + w[i - 7] + (rot(b, 17) ^ rot(b, 19) ^ (b >>> 10));
    }
    const s = h.slice();
    for (let i = 0; i < 64; i++) {
      const t1 = (s[7] + (rot(s[4], 6) ^ rot(s[4], 11) ^ rot(s[4], 25)) + ((s[4] & s[5]) ^ (~s[4] & s[6])) + k[i] + w[i]) | 0;
      const t2 = ((rot(s[0], 2) ^ rot(s[0], 13) ^ rot(s[0], 22)) + ((s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]))) | 0;
      s.pop();
      s.unshift((t1 + t2) | 0);
      s[4] = (s[4] + t1) | 0;
    }
    for (let i = 0; i < 8; i++) {
      h[i] = (h[i] + s[i]) | 0;
    }
  }
  const out = new Uint8Array(32);
  const dv = new DataView(out.buffer);
  h.forEach((v, i) => dv.setInt32(i * 4, v));
  return out;
}

function idFromBytes(b: Uint8Array): string {
  let s = '';
  for (const x of sha256(b).slice(0, 16)) {
    s += String.fromCharCode(97 + (x >> 4)) + String.fromCharCode(97 + (x & 15));
  }
  return s;
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export function fromBase64(text: string): Uint8Array {
  const t = text.replace(/[^A-Za-z0-9+/]/g, '');
  const out = new Uint8Array(Math.floor(t.length * 3 / 4));
  let n = 0;
  let acc = 0;
  let bits = 0;
  for (const c of t) {
    acc = (acc << 6 | B64.indexOf(c)) & 0xffffff;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out[n++] = acc >> bits & 255;
    }
  }
  return out;
}

/**
 * The 32-letter id an extension is known by. Chrome derives it from the package's public key ("key" in the
 * manifest); Firefox add-ons carry their own id, which is hashed the same way so both look alike to pages.
 */
export function extensionId(manifestKey: string, fallback: string): string {
  if (manifestKey) {
    return idFromBytes(fromBase64(manifestKey));
  }
  const b: number[] = [];
  for (const c of unescape(encodeURIComponent(fallback))) {
    b.push(c.charCodeAt(0));
  }
  return idFromBytes(Uint8Array.from(b));
}

/** The Chrome Web Store id in a store address or typed as is, or "". */
export function storeId(text: string): string {
  const t = text.trim();
  if (/^[a-p]{32}$/.test(t)) {
    return t;
  }
  const m = /^https?:\/\/(?:chromewebstore\.google\.com|chrome\.google\.com\/webstore)\/(?:detail\/)?(?:[^?#]*\/)?([a-p]{32})(?:[/?#]|$)/.exec(t);
  return m ? m[1] : '';
}

export function storeDownloadUrl(id: string): string {
  return 'https://clients2.google.com/service/update2/crx?response=redirect&prodversion=132.0.0.0&acceptformat=crx2,crx3&x=id%3D' +
    id + '%26uc';
}
