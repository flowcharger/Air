// The saved-password list itself, ported from Vault.kt. native/Vault.ets encrypts it with a HUKS key.
import { hostOf, originOf } from './Urls';
import { csvCell, parseCsv } from './Text';

export interface Login {
  id: string;
  origin: string;
  username: string;
  password: string;
  time: number;
}

export class Logins {
  list: Login[] = [];
  private seq: number = 0;

  private newId(): string {
    this.seq++;
    return Date.now().toString(36) + '-' + this.seq + '-' + Math.floor(Math.random() * 1e9).toString(36);
  }

  /** Logins that may be filled on a page: same host, or a parent/child domain of it. */
  forHost(host: string): Login[] {
    const d = host.toLowerCase().replace(/^www\./, '');
    if (!d || !d.includes('.')) {
      return this.list.filter(l => hostOf(l.origin) === d && d !== '');
    }
    return this.list.filter(l => {
      const h = hostOf(l.origin);
      return h === d || h.endsWith('.' + d) || d.endsWith('.' + h);
    });
  }

  find(origin: string, username: string): Login | undefined {
    return this.list.find(l => hostOf(l.origin) === hostOf(origin) && l.username === username);
  }

  /** Adds a login, or updates the password if this site + username is already saved. */
  save(origin: string, username: string, password: string, id: string = ''): boolean {
    const o = originOf(origin);
    if (!o || !password) {
      return false;
    }
    const at = this.list.findIndex(l => (id !== '' && l.id === id) || (hostOf(l.origin) === hostOf(o) && l.username === username));
    const login: Login = { id: at >= 0 ? this.list[at].id : (id || this.newId()), origin: o, username, password, time: Date.now() };
    if (at >= 0) {
      this.list[at] = login;
    } else {
      this.list.unshift(login);
    }
    return true;
  }

  remove(id: string): void {
    this.list = this.list.filter(l => l.id !== id);
  }

  /** name,url,username,password,note: the columns Chrome and Brave export. */
  toCsv(): string {
    return 'name,url,username,password,note\r\n' + this.list.map(l =>
      [hostOf(l.origin) || l.origin, l.origin, l.username, l.password, ''].map(csvCell).join(',') + '\r\n').join('');
  }

  /** Reads a Chrome, Brave, Edge, Firefox, Bitwarden, 1Password or LastPass export. Returns how many were added. */
  importCsv(text: string): number {
    const rows = parseCsv(text.replace(/^\ufeff/, ''));
    if (rows.length < 2) {
      return 0;
    }
    const head = rows[0].map(h => h.trim().toLowerCase());
    const col = (names: string[]): number => {
      for (const n of names) {
        const i = head.indexOf(n);
        if (i >= 0) {
          return i;
        }
      }
      return -1;
    };
    const cUrl = col(['url', 'login_uri', 'login url', 'origin', 'website', 'web site']);
    const cUser = col(['username', 'login_username', 'user', 'login', 'email']);
    const cPass = col(['password', 'login_password', 'pass']);
    if (cUrl < 0 || cPass < 0) {
      return 0;
    }
    let added = 0;
    for (const r of rows.slice(1)) {
      const site = (r[cUrl] || '').trim();
      const user = cUser >= 0 ? (r[cUser] || '').trim() : '';
      const pass = r[cPass] || '';
      const origin = site.includes('://') ? site : 'https://' + site;
      const old = this.find(origin, user);
      if (old && old.password === pass) {
        continue;
      }
      if (this.save(origin, user, pass)) {
        added++;
      }
    }
    return added;
  }
}
