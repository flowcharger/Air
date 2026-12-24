/** What kind of thing a page asks for, in the words extensions use. */
export function resourceKind(url: string, main: boolean, headers: Map<string, string>): string {
  if (main) {
    return 'main_frame';
  }
  const known: Record<string, string> = {
    document: 'sub_frame', iframe: 'sub_frame', frame: 'sub_frame', script: 'script', worker: 'script', serviceworker: 'script', sharedworker: 'script',
    style: 'stylesheet', image: 'image', font: 'font', audio: 'media', video: 'media', track: 'media', object: 'object', embed: 'object', empty: 'xmlhttprequest'
  };
  const dest = headers.get('sec-fetch-dest');
  if (dest && known[dest]) {
    return known[dest];
  }
  const accept = headers.get('accept') || '';
  if (accept.startsWith('text/html')) {
    return 'sub_frame';
  }
  if (accept.startsWith('text/css')) {
    return 'stylesheet';
  }
  if (accept.startsWith('image/')) {
    return 'image';
  }
  if (headers.has('x-requested-with')) {
    return 'xmlhttprequest';
  }
  const m = /\.([a-z0-9]{2,5})(?:[?#]|$)/i.exec(url.replace(/^[a-z]+:\/\/[^/]*/i, ''));
  const ext = m ? m[1].toLowerCase() : '';
  if (/^m?js$/.test(ext)) {
    return 'script';
  }
  if (ext === 'css') {
    return 'stylesheet';
  }
  if (/^(png|jpe?g|gif|webp|svg|ico|avif|bmp)$/.test(ext)) {
    return 'image';
  }
  if (/^(woff2?|ttf|otf|eot)$/.test(ext)) {
    return 'font';
  }
  if (/^(mp4|webm|mp3|m4a|ogg|m3u8|ts|aac|wav)$/.test(ext)) {
    return 'media';
  }
  return 'xmlhttprequest';
}

const PAGE = '<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>' +
  'body{font-family:sans-serif;background:#f4f2e9;color:#1b1f1d;margin:0;padding:48px 28px;text-align:center}h1{font-size:22px}' +
  'p{color:#67716b;word-break:break-all}p.why{word-break:normal;max-width:520px;margin:12px auto}a{display:inline-block;margin-top:18px;' +
  'padding:12px 26px;border-radius:999px;background:#1b1f1d;color:#fff;text-decoration:none}@media(prefers-color-scheme:dark){' +
  'body{background:#101012;color:#f0f0f2}p{color:#a0a1a8}a{background:#f0f0f2;color:#101012}}</style></head><body>';

export type Failure = 'plain' | 'danger' | 'https' | 'certificate';

/** Air's own page for an address that could not be opened. */
export function errorPage(url: string, why: Failure, esc: (s: string) => string): string {
  const safe = esc(url);
  const text: Record<Failure, string[]> = {
    plain: ['This page can’t be opened', ''],
    danger: ['Dangerous site blocked', 'Air blocked this page because it may try to trick you into sharing passwords or installing harmful software.'],
    https: ['This site isn’t secure', 'HTTPS-only mode is on, and this site can’t open a secure connection. You can turn HTTPS-only mode off in Settings, Privacy and security.'],
    certificate: ['Your connection isn’t private', 'The site’s security certificate can’t be trusted, so someone could be watching or changing what you send. Air won’t open it.']
  };
  const t = text[why];
  return PAGE + `<h1>${t[0]}</h1>` + (t[1] ? `<p class="why">${t[1]}</p>` : '') + `<p>${safe}</p>` +
    (why === 'plain' ? `<a href="${safe}">Try again</a>` : '') + '</body></html>';
}

/** Splits a data: address into its type and bytes (as base64 or plain text). */
export function readDataUrl(url: string): { mime: string; base64: boolean; data: string } | null {
  const m = /^data:([^;,]*)((?:;[^;,]*)*),([\s\S]*)$/i.exec(url);
  if (!m) {
    return null;
  }
  const base64 = /;base64$/i.test(m[2]);
  let data = m[3];
  try {
    data = decodeURIComponent(data);
  } catch (e) {
    // Left as it is.
  }
  return { mime: m[1] || 'text/plain', base64, data: base64 ? data.replace(/\s/g, '') : data };
}
