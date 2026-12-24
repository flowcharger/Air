// Files in the app's own storage. Everything is written to a side file first and then renamed, so a crash or an
// empty battery in the middle of a save can never leave a half-written file behind.
import fs from '@ohos.file.fs';
import util from '@ohos.util';
import buffer from '@ohos.buffer';
import common from '@ohos.app.ability.common';

export class Files {
  static root: string = '';
  static cache: string = '';
  static context: common.UIAbilityContext;

  static init(context: common.UIAbilityContext): void {
    Files.context = context;
    Files.root = context.filesDir;
    Files.cache = context.cacheDir;
    for (const d of ['data', 'ext', 'downloads']) {
      Files.mkdir(`${Files.root}/${d}`);
    }
  }

  static mkdir(path: string): void {
    let at = '';
    for (const part of path.split('/')) {
      if (part.length === 0) {
        continue;
      }
      at += '/' + part;
      try {
        if (at.length >= Files.root.length && !Files.exists(at)) {
          fs.mkdirSync(at);
        }
      } catch (e) {
        // A parent outside the app's folder: it exists already.
      }
    }
  }

  static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  static size(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (e) {
      return 0;
    }
  }

  static read(path: string): string {
    try {
      return Files.exists(path) ? fs.readTextSync(path) : '';
    } catch (e) {
      return '';
    }
  }

  static bytes(path: string, max: number = -1): Uint8Array {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const size = fs.statSync(file.fd).size;
      const want = max < 0 ? size : Math.min(size, max);
      const out = new Uint8Array(want);
      const piece = 1048576;
      let at = 0;
      while (at < want) {
        const buf = new ArrayBuffer(Math.min(piece, want - at));
        const n = fs.readSync(file.fd, buf, { offset: at });
        if (n <= 0) {
          break;
        }
        out.set(new Uint8Array(buf, 0, n), at);
        at += n;
      }
      return out;
    } catch (e) {
      return new Uint8Array(0);
    } finally {
      if (file) {
        fs.closeSync(file);
      }
    }
  }

  static write(path: string, data: string | ArrayBuffer): boolean {
    const side = path + '.new';
    let file: fs.File | null = null;
    try {
      file = fs.openSync(side, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      const all: ArrayBuffer = typeof data === 'string' ? Files.encode(data) : data;
      let at = 0;
      while (at < all.byteLength) {
        const part = all.slice(at, Math.min(all.byteLength, at + 4194304));
        const n = fs.writeSync(file.fd, part);
        if (n <= 0) {
          throw new Error('The disk is full');
        }
        at += n;
      }
      fs.closeSync(file);
      file = null;
      fs.renameSync(side, path);
      return true;
    } catch (e) {
      console.error(`Air: saving ${path} failed: ${JSON.stringify(e)}`);
      return false;
    } finally {
      if (file) {
        fs.closeSync(file);
      }
    }
  }

  /** Deletes a file or a folder inside the app's own storage. */
  static remove(path: string): void {
    if (!path.startsWith(Files.root + '/') && !path.startsWith(Files.cache + '/')) {
      return;
    }
    try {
      if (!Files.exists(path)) {
        return;
      }
      if (fs.statSync(path).isDirectory()) {
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (e) {
      console.error(`Air: deleting ${path} failed: ${JSON.stringify(e)}`);
    }
  }

  static encode(text: string): ArrayBuffer {
    const a = new util.TextEncoder().encodeInto(text);
    return a.buffer.slice(a.byteOffset, a.byteOffset + a.byteLength) as ArrayBuffer;
  }

  static decode(data: ArrayBuffer | Uint8Array): string {
    const a = data instanceof Uint8Array ? data : new Uint8Array(data);
    return a.length === 0 ? '' : util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeWithStream(a, { stream: false });
  }

  static toBase64(data: Uint8Array): string {
    return data.length === 0 ? '' : new util.Base64Helper().encodeToStringSync(data);
  }

  static fromBase64(text: string): Uint8Array {
    return text.length === 0 ? new Uint8Array(0) : new util.Base64Helper().decodeSync(text);
  }

  /** A text file that ships inside the app. */
  static raw(name: string): string {
    try {
      const a = Files.context.resourceManager.getRawFileContentSync(name);
      return buffer.from(a.buffer as ArrayBuffer, a.byteOffset, a.byteLength).toString('utf-8');
    } catch (e) {
      console.error(`Air: ${name} is missing: ${JSON.stringify(e)}`);
      return '';
    }
  }
}
