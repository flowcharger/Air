// Reads the list of files in a zip before it is unpacked, so an archive cannot write outside its own folder.

/** Where the list of contents is: [offset, length, entries], from the end of the file. */
export function findDirectory(tail: Uint8Array, fileSize: number): number[] | null {
  for (let i = tail.length - 22; i >= 0; i--) {
    if (tail[i] === 0x50 && tail[i + 1] === 0x4b && tail[i + 2] === 5 && tail[i + 3] === 6) {
      const v = new DataView(tail.buffer, tail.byteOffset, tail.byteLength);
      const size = v.getUint32(i + 12, true);
      const at = v.getUint32(i + 16, true);
      if (at !== 0xffffffff && at + size <= fileSize) {
        return [at, size, v.getUint16(i + 10, true)];
      }
    }
  }
  return null;
}

export interface ZipList {
  names: string[];
  /** Unpacked size of everything. */
  size: number;
}

export function readDirectory(dir: Uint8Array, decode: (b: Uint8Array) => string): ZipList {
  const v = new DataView(dir.buffer, dir.byteOffset, dir.byteLength);
  const names: string[] = [];
  let size = 0;
  let at = 0;
  while (at + 46 <= dir.length && v.getUint32(at, true) === 0x02014b50) {
    size += v.getUint32(at + 24, true);
    const n = v.getUint16(at + 28, true);
    names.push(decode(dir.subarray(at + 46, at + 46 + n)));
    at += 46 + n + v.getUint16(at + 30, true) + v.getUint16(at + 32, true);
  }
  return { names, size };
}

export function safeName(name: string): boolean {
  return !!name && !name.startsWith('/') && !name.includes('\\') && !name.includes('\0') && !name.split('/').includes('..');
}

/** The folder inside the zip that holds manifest.json ('' for the top), or null when there is none. */
export function manifestFolder(names: string[]): string | null {
  const all = names.filter(n => n === 'manifest.json' || n.endsWith('/manifest.json')).sort((a, b) => a.split('/').length - b.split('/').length);
  return all.length === 0 || all[0].split('/').length > 2 ? null : all[0].substring(0, all[0].length - 'manifest.json'.length);
}
