// Air's own requests (suggestions, news, favicons, extensions, updates of saved files), over the system's network stack.
import http from '@ohos.net.http';
import fs from '@ohos.file.fs';
import { BusinessError } from '@ohos.base';

export class Reply {
  status: number = 0;
  headers: Record<string, string> = {};
  body: Uint8Array = new Uint8Array(0);
}

function flat(raw: Object): Record<string, string> {
  const out: Record<string, string> = {};
  Object.entries(raw).forEach((e: [string, Object]) => {
    const v = e[1];
    out[e[0].toLowerCase()] = Array.isArray(v) ? (v as string[]).join(', ') : String(v);
  });
  return out;
}

export class Net {
  static agent: string = '';

  private static method(name: string): http.RequestMethod {
    switch (name.toUpperCase()) {
      case 'POST': return http.RequestMethod.POST;
      case 'PUT': return http.RequestMethod.PUT;
      case 'DELETE': return http.RequestMethod.DELETE;
      case 'HEAD': return http.RequestMethod.HEAD;
      case 'OPTIONS': return http.RequestMethod.OPTIONS;
      default: return http.RequestMethod.GET;
    }
  }

  private static head(extra: Record<string, string>): Record<string, string> {
    const h: Record<string, string> = {};
    if (Net.agent) {
      h['user-agent'] = Net.agent;
    }
    Object.entries(extra).forEach((e: [string, string]) => {
      h[e[0].toLowerCase()] = e[1];
    });
    return h;
  }

  static async send(url: string, method: string = 'GET', headers: Record<string, string> = {}, body: ArrayBuffer | null = null,
    timeout: number = 15000): Promise<Reply> {
    const task = http.createHttp();
    try {
      const o: http.HttpRequestOptions = {
        method: Net.method(method), header: Net.head(headers), expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: Math.min(timeout, 10000), readTimeout: timeout, usingCache: false
      };
      if (body && body.byteLength > 0) {
        o.extraData = body;
      }
      const r = await task.request(url, o);
      const out = new Reply();
      out.status = r.responseCode as number;
      out.headers = flat(r.header);
      if (r.result instanceof ArrayBuffer) {
        out.body = new Uint8Array(r.result);
      }
      return out;
    } catch (e) {
      const why = e as BusinessError;
      throw new Error(why.message ? why.message : 'The network request failed');
    } finally {
      task.destroy();
    }
  }
}

/** One download that goes straight to a file, whatever its size: nothing is held in memory. */
export class FileFetch {
  received: number = 0;
  total: number = 0;
  status: number = 0;
  headers: Record<string, string> = {};
  private task: http.HttpRequest = http.createHttp();
  private file: fs.File | null = null;
  private stopped: boolean = false;
  private wrong: string = '';
  private last: number = 0;

  private url: string;
  private path: string;
  private onProgress: (f: FileFetch) => void;

  constructor(url: string, path: string, onProgress: (f: FileFetch) => void) {
    this.url = url;
    this.path = path;
    this.onProgress = onProgress;
  }

  /** `from` continues a file that is already partly there. */
  async run(headers: Record<string, string>, from: number = 0): Promise<void> {
    const h: Record<string, string> = {};
    if (Net.agent) {
      h['user-agent'] = Net.agent;
    }
    Object.entries(headers).forEach((e: [string, string]) => {
      h[e[0]] = e[1];
    });
    if (from > 0) {
      h['range'] = `bytes=${from}-`;
    }
    this.file = fs.openSync(this.path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | (from > 0 ? 0 : fs.OpenMode.TRUNC));
    this.received = from;
    let done: () => void = () => {};
    const ended = new Promise<void>((resolve: () => void) => {
      done = resolve;
    });
    this.task.on('headersReceive', (raw: Object) => {
      this.headers = flat(raw);
      const left = Number(this.headers['content-length']);
      // A server that ignores the range sends the whole file again.
      if (from > 0 && !this.headers['content-range']) {
        this.received = 0;
        if (this.file) {
          fs.truncateSync(this.file.fd, 0);
        }
      }
      this.total = left > 0 && !this.headers['content-encoding'] ? left + this.received : 0;
    });
    this.task.on('dataReceive', (data: ArrayBuffer) => {
      if (this.stopped || !this.file || this.wrong) {
        return;
      }
      try {
        const n = fs.writeSync(this.file.fd, data, { offset: this.received });
        if (n !== data.byteLength) {
          throw new Error('There is not enough space on this device');
        }
        this.received += n;
      } catch (e) {
        this.wrong = 'There is not enough space on this device';
        this.task.destroy();
        done();
        return;
      }
      const now = Date.now();
      if (now - this.last > 300) {
        this.last = now;
        this.onProgress(this);
      }
    });
    this.task.on('dataEnd', () => done());
    try {
      this.status = await this.task.requestInStream(this.url, {
        method: http.RequestMethod.GET, header: h, connectTimeout: 15000, readTimeout: 0, usingCache: false
      });
      if (this.status < 200 || this.status >= 300) {
        throw new Error(`The server answered ${this.status}`);
      }
      // The last piece can arrive just after the request reports back.
      if (!this.stopped && !this.wrong && !(this.total > 0 && this.received >= this.total)) {
        await Promise.race([ended, new Promise<void>((r: () => void) => {
          setTimeout(r, 3000);
        })]);
      }
      if (this.wrong) {
        throw new Error(this.wrong);
      }
      if (!this.stopped && this.total > 0 && this.received < this.total) {
        throw new Error('The connection was lost');
      }
    } catch (e) {
      const why = e as BusinessError;
      throw new Error(this.stopped ? 'stopped' : this.wrong ? this.wrong : why.message ? why.message : 'The connection was lost');
    } finally {
      this.close();
    }
    if (this.stopped) {
      throw new Error('stopped');
    }
    this.onProgress(this);
  }

  private close(): void {
    this.task.off('headersReceive');
    this.task.off('dataReceive');
    this.task.off('dataEnd');
    this.task.destroy();
    if (this.file) {
      fs.closeSync(this.file);
      this.file = null;
    }
  }

  stop(): void {
    this.stopped = true;
    this.task.destroy();
  }
}
