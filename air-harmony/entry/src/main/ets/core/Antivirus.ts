// Air Sentinel, ported from Antivirus.kt: checks addresses and the first bytes of finished downloads.
// It is a set of checks, not a signature engine: it cannot spot every new malware.
import { extOf } from './Urls';

export interface Verdict {
  danger: boolean;
  reasons: string[];
}

const PROGRAM = new Set<string>(['apk', 'xapk', 'apks', 'hap', 'exe', 'msi', 'bat', 'cmd', 'scr', 'com', 'pif', 'vbs', 'vbe', 'js',
  'jse', 'wsf', 'ps1', 'hta', 'jar', 'lnk', 'sh', 'dll', 'reg', 'dmg']);
const MACRO = new Set<string>(['docm', 'xlsm', 'pptm', 'dotm', 'xlam']);
const PLAIN = new Set<string>(['pdf', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'mp3', 'mp4', 'm4a', 'mkv', 'avi', 'mov', 'wav',
  'txt', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'rtf']);
const DOUBLE = /\.(pdf|docx?|xlsx?|pptx?|jpe?g|png|gif|txt|mp3|mp4)\.(exe|apk|hap|bat|cmd|scr|com|js|vbs|ps1|jar|lnk|sh|hta)$/i;

const BRANDS = ['paypal', 'google', 'facebook', 'instagram', 'apple', 'icloud', 'microsoft', 'outlook', 'amazon', 'netflix',
  'whatsapp', 'binance', 'coinbase', 'steam', 'discord', 'dropbox', 'linkedin', 'telegram', 'huawei'];
const SECOND_LEVEL = new Set<string>(['co', 'com', 'org', 'net', 'gov', 'edu', 'ac']);
const SHARED = new Set<string>(['blogspot.com', 'github.io', 'herokuapp.com', 'netlify.app', 'vercel.app', 'pages.dev', 'web.app',
  'firebaseapp.com', 'azurewebsites.net', 'cloudfront.net', 'amazonaws.com', 'myshopify.com', 'wordpress.com']);

/**
 * Looks for the two address tricks fake sites use most: a name before an @ sign that hides the real
 * site, and a famous brand placed in front of a different site. Returns why it looks wrong, or "".
 */
export function suspiciousAddress(url: string): string {
  const m = /^https?:\/\/([^/?#]*)/i.exec(url);
  if (!m) {
    return '';
  }
  const authority = m[1];
  if (authority.includes('@')) {
    return 'The address puts a name before an @ sign to hide where it really goes. The real site is ' +
      authority.substring(authority.lastIndexOf('@') + 1).split(':')[0] + '.';
  }
  const parts = authority.split(':')[0].toLowerCase().replace(/\.+$/, '').split('.');
  if (parts.length < 3) {
    return '';
  }
  const n = parts[parts.length - 1].length === 2 && SECOND_LEVEL.has(parts[parts.length - 2]) ? 3 : 2;
  if (parts.length <= n) {
    return '';
  }
  const registrable = parts.slice(-n).join('.');
  if (SHARED.has(registrable) || BRANDS.some(b => parts[parts.length - n].includes(b))) {
    return '';
  }
  for (const label of parts.slice(0, -n)) {
    for (const b of BRANDS) {
      if (label === b || label.startsWith(b + '-') || label.endsWith('-' + b)) {
        return `This address starts with "${b}" but it belongs to ${registrable}, not to ${b}.`;
      }
    }
  }
  return '';
}

function ascii(head: Uint8Array): string {
  let s = '';
  for (let i = 0; i < head.length; i++) {
    s += String.fromCharCode(head[i]);
  }
  return s;
}

/** What the first bytes say a file really is, or "" if it looks ordinary. */
function realKind(s: string): string {
  if (s.startsWith('MZ')) {
    return 'Windows program';
  }
  if (s.startsWith('\x7fELF')) {
    return 'Linux/Android program';
  }
  if (s.startsWith('dex\n')) {
    return 'Android code file';
  }
  if (s.startsWith('#!')) {
    return 'script';
  }
  if (s.startsWith('PK\x03\x04')) {
    if (s.includes('AndroidManifest.xml') || s.includes('classes.dex')) {
      return 'Android app';
    }
    if (s.includes('module.json') && s.includes('ets/')) {
      return 'HarmonyOS app';
    }
  }
  return '';
}

/** `head` is the start of the file (4 KB is plenty). */
export function scan(name: string, url: string, head: Uint8Array): Verdict {
  const v: Verdict = { danger: false, reasons: [] };
  const ext = extOf(name);
  const s = ascii(head);
  if (s.includes('EICAR-STANDARD-ANTIVIRUS-TEST-FILE')) {
    v.reasons.push('It is the standard anti-virus test file (EICAR). It is harmless, but it proves the scanner works.');
    v.danger = true;
  }
  const real = realKind(s);
  if (real && PLAIN.has(ext)) {
    v.reasons.push(`It is named .${ext} but is really a ${real}. This is a common way to hide a virus.`);
    v.danger = true;
  }
  if (DOUBLE.test(name)) {
    v.reasons.push('It has a double extension, which is used to make a program look like a document or picture.');
    v.danger = true;
  }
  if (PROGRAM.has(ext)) {
    const kind = ['apk', 'xapk', 'apks', 'hap'].includes(ext) ? 'An app from outside the app store' : 'A program or script';
    v.reasons.push(kind + ' can run code on your device. Only keep it if you trust the site.');
    if (url.startsWith('http://')) {
      v.reasons.push('It was downloaded over an insecure connection, so it could have been changed on the way.');
      v.danger = true;
    }
  } else if (real && !PLAIN.has(ext)) {
    v.reasons.push(`It looks like a ${real}. Only keep it if you trust the site.`);
  }
  if (MACRO.has(ext)) {
    v.reasons.push('It is an Office file that can contain macros. Macros can run harmful code.');
  }
  return v;
}
