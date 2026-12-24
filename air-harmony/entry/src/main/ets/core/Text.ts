// Small text helpers shared by the parsers.

const NAMED: Record<string, string> = {
  'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'amp': '&', 'nbsp': ' ', 'ndash': '–', 'mdash': '—',
  'lsquo': '‘', 'rsquo': '’', 'ldquo': '“', 'rdquo': '”', 'hellip': '…'
};

export function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

export function unescapeHtml(s: string): string {
  return s.replace(/&(?:#(\d+)|#x([0-9a-f]+)|([a-z]+));/gi, (all: string, dec: string, hex: string, name: string) => {
    if (name) {
      return NAMED[name.toLowerCase()] || all;
    }
    const n = dec ? parseInt(dec, 10) : parseInt(hex, 16);
    return n > 0 && n <= 0x10ffff ? String.fromCodePoint(n) : all;
  });
}

export function bytesText(n: number): string {
  const b = Math.max(0, Math.floor(n));
  if (b < 1000) {
    return b + ' B';
  }
  if (b < 1000000) {
    return Math.round(b / 1000) + ' kB';
  }
  return b < 1000000000 ? (b / 1000000).toFixed(2) + ' MB' : (b / 1000000000).toFixed(2) + ' GB';
}

export function ago(time: number, now: number): string {
  const m = Math.floor((now - time) / 60000);
  if (m < 1) {
    return 'just now';
  }
  if (m < 60) {
    return m === 1 ? '1 minute ago' : m + ' minutes ago';
  }
  if (m < 1440) {
    return m < 120 ? '1 hour ago' : Math.floor(m / 60) + ' hours ago';
  }
  const d = Math.floor(m / 1440);
  return d + ' days ago';
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** The headings in Downloads: "Just now", "Today", "Yesterday - Mar 4, 2026" or "Mar 3, 2026". */
export function dayText(time: number, now: number): string {
  if (now >= time && now - time <= 120000) {
    return 'Just now';
  }
  const d = new Date(time);
  const a = new Date(now);
  const start = new Date(a.getFullYear(), a.getMonth(), a.getDate()).getTime();
  if (time >= start) {
    return 'Today';
  }
  const day = MONTHS[d.getMonth()] + ' ' + d.getDate() + ', ' + d.getFullYear();
  return time >= start - 86400000 ? 'Yesterday - ' + day : day;
}

export interface Figure {
  value: string;
  unit: string;
}

/** About 25 KB of ad and tracker data per stopped request. */
export function dataSaved(blocked: number): Figure {
  const kb = blocked * 25;
  if (kb >= 1048576) {
    return { value: (kb / 1048576).toFixed(1), unit: 'GB' };
  }
  return kb >= 1024 ? { value: String(Math.floor(kb / 1024)), unit: 'MB' } : { value: String(kb), unit: 'KB' };
}

/** About 60 ms of loading time per stopped request. */
export function timeSaved(blocked: number): Figure {
  const sec = Math.floor(blocked * 60 / 1000);
  if (sec >= 3600) {
    return { value: (sec / 3600).toFixed(1), unit: 'h' };
  }
  return sec >= 60 ? { value: String(Math.floor(sec / 60)), unit: 'm' } : { value: String(sec), unit: 's' };
}

export function countText(n: number): Figure {
  if (n >= 1000000) {
    return { value: (n / 1000000).toFixed(1), unit: 'M' };
  }
  return n >= 1000 ? { value: String(Math.floor(n / 1000)), unit: 'K' } : { value: String(n), unit: '' };
}

/** Reads quoted CSV, with commas, quotes and line breaks inside cells. */
export function parseCsv(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  const endRow = (): void => {
    row.push(cell);
    cell = '';
    if (row.some(c => c !== '')) {
      rows.push(row);
    }
    row = [];
  };
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') {
        cell += '"';
        i++;
      } else if (c === '"') {
        quoted = false;
      } else {
        cell += c;
      }
    } else if (c === '"') {
      quoted = true;
    } else if (c === ',') {
      row.push(cell);
      cell = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') {
        i++;
      }
      endRow();
    } else {
      cell += c;
    }
  }
  if (cell || row.length) {
    endRow();
  }
  return rows;
}

export function csvCell(s: string): string {
  return '"' + s.replace(/"/g, '""') + '"';
}
