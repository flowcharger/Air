// Compiles the app's engine-independent .ts files so Node can test exactly what ships.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const src = path.join(root, 'entry/src/main/ets');
// One folder per run, so runs side by side don't overwrite each other.
const out = fs.mkdtempSync(path.join(os.tmpdir(), 'air-tests-'));
process.on('exit', () => fs.rmSync(out, { recursive: true, force: true }));
const ts = createRequire(import.meta.url)(process.env.OHOS_SDK ? process.env.OHOS_SDK + '/ets/build-tools/ets-loader/node_modules/typescript' : 'typescript');

for (const dir of ['core', 'ext', 'web']) {
  fs.mkdirSync(path.join(out, dir), { recursive: true });
  for (const f of fs.readdirSync(path.join(src, dir)).filter(n => n.endsWith('.ts'))) {
    const js = ts.transpileModule(fs.readFileSync(path.join(src, dir, f), 'utf8'), { compilerOptions: { target: 'ES2021', module: 'ES2020' } }).outputText
      .replace(/(from\s+['"])(\.[^'"]+)(['"])/g, '$1$2.mjs$3');
    fs.writeFileSync(path.join(out, dir, f.replace(/\.ts$/, '.mjs')), js);
  }
}
export const load = name => import(pathToFileURL(path.join(out, name + '.mjs')).href);
