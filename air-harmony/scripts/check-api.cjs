// Lists every system call the app makes that is newer than HarmonyOS 4.0 (API 10) and is not behind a version check.
// usage: OHOS_SDK=<sdk folder with ets/> node scripts/check-api.cjs [level]
const fs = require('fs'), path = require('path');
const sdk = path.join(process.env.OHOS_SDK, 'ets');
const ts = require(path.join(sdk, 'build-tools/ets-loader/node_modules/typescript'));
const floor = Number(process.argv[2] || 10);
const root = path.join(__dirname, '../entry/src/main/ets');
const files = [];
(function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) walk(p); else if (/\.ets$/.test(p)) files.push(p); } })(root);
const etsOpts = JSON.parse(fs.readFileSync(path.join(sdk, 'build-tools/ets-loader/tsconfig.json'), 'utf8')).compilerOptions.ets;
const opts = { target: ts.ScriptTarget.ES2021, module: ts.ModuleKind.ES2020, moduleResolution: ts.ModuleResolutionKind.NodeJs, noEmit: true, skipLibCheck: true, strict: true,
  experimentalDecorators: true, ets: etsOpts, lib: ['lib.es2021.d.ts'], types: [] };
const host = ts.createCompilerHost(opts);
host.resolveModuleNames = (names, from) => names.map(n => {
  const tries = /^@/.test(n) ? ['api', 'kits', 'arkts'].flatMap(d => [`${n}.d.ts`, `${n}.d.ets`].map(f => path.join(sdk, d, f))) :
    ['.ets', '.ts', '.d.ts', '.d.ets'].map(e => path.resolve(path.dirname(from), n + e));
  const hit = tries.find(f => fs.existsSync(f));
  return hit ? { resolvedFileName: hit, extension: hit.endsWith('.d.ts') ? '.d.ts' : hit.endsWith('.d.ets') ? '.d.ets' : hit.endsWith('.ets') ? '.ets' : '.ts' } : undefined;
});
const decl = ['component', 'build-tools/ets-loader/declarations'].flatMap(d => { const p = path.join(sdk, d); return fs.existsSync(p) ? fs.readdirSync(p).filter(f => /\.d\.ts$/.test(f)).map(f => path.join(p, f)) : []; });
const program = ts.createProgram(files.concat(decl), opts, host);
const checker = program.getTypeChecker();
const levels = new Map();
/** The first level a declaration appeared in: the lowest @since in the comments right above it. */
function since(d) {
  if (levels.has(d)) return levels.get(d);
  const text = d.getSourceFile().text;
  const c = (ts.getLeadingCommentRanges(text, d.getFullStart()) || []).map(r => text.slice(r.pos, r.end)).join('\n');
  const l = [...c.matchAll(/@since (\d+)/g)].map(m => Number(m[1]));
  const v = l.length ? Math.min(...l) : 0;
  levels.set(d, v);
  return v;
}
/** The version a surrounding check promises. */
function guard(node) {
  let best = 0;
  const read = (cond, yes) => {
    const m = /(?:Sys\.api|sdkApiVersion)\s*(>=|<)\s*(\d+)/.exec(cond.getText());
    if (m && ((m[1] === '>=') === yes)) best = Math.max(best, Number(m[2]));
  };
  for (let n = node, up = n.parent; up; n = up, up = up.parent) {
    if (ts.isIfStatement(up)) { if (n === up.thenStatement) read(up.expression, true); else if (n === up.elseStatement) read(up.expression, false); }
    else if (ts.isConditionalExpression(up)) { if (n === up.whenTrue) read(up.condition, true); else if (n === up.whenFalse) read(up.condition, false); }
    else if (ts.isBlock(up)) {
      for (const s of up.statements) {
        if (s === n) break;
        if (ts.isIfStatement(s) && !s.elseStatement && /return/.test(s.thenStatement.getText())) read(s.expression, false);
      }
    }
  }
  return best;
}
/**
 * Not new, only written down later: the fields of event objects (the same callbacks had them before the types got names),
 * constructors without arguments of classes that were there already, and members of a download, which only exists where downloads do.
 */
function onlyNamed(d, n) {
  const owner = d.parent && d.parent.name ? d.parent.name.getText() : '';
  if (ts.isInterfaceDeclaration(d.parent) && (/^(On[A-Z]\w+|FullScreenEnter)Event$/.test(owner) || owner === 'ScriptItem' || owner === 'OffsetResult')) return true;
  if (ts.isConstructorDeclaration(d) && !(n.arguments || []).length && since(d.parent) <= floor) return true;
  return owner === 'WebDownloadItem' && !ts.isConstructorDeclaration(d);
}
let bad = 0, seen = 0;
for (const f of files) {
  const sf = program.getSourceFile(f);
  (function visit(n) {
    let decls = [];
    if (ts.isCallExpression(n) || ts.isNewExpression(n)) { const s = checker.getResolvedSignature(n); if (s && s.declaration) decls = [s.declaration]; }
    else if (ts.isPropertyAccessExpression(n) || (ts.isPropertyAssignment(n) && n.name)) { const s = checker.getSymbolAtLocation(n.name); if (s && s.declarations) decls = s.declarations; }
    decls = decls.filter(d => d.getSourceFile().fileName.startsWith(sdk));
    if (decls.length) {
      seen++;
      // A new overload of an old call is the old call.
      const all = decls.flatMap(d => { const y = d.parent && d.name && d.parent.members ? d.parent.members.filter(m => m.name && m.name.getText() === d.name.getText()) : []; return y.length ? [...y] : [d]; });
      const v = Math.min(...all.map(since));
      if (v > floor && guard(n) < v && !decls.every(d => onlyNamed(d, n))) {
        bad++;
        const p = sf.getLineAndCharacterOfPosition(n.getEnd());
        const s = sf.getLineAndCharacterOfPosition(n.getStart());
        console.log(`API ${v}: ${path.relative(root, f)}:${(ts.isPropertyAccessExpression(n) ? p : s).line + 1} ${n.getText().replace(/\s+/g, ' ').slice(-80)}`);
      }
    }
    ts.forEachChild(n, visit);
  })(sf);
}
console.log(`${seen} system calls checked, ${bad} newer than API ${floor} without a version check`);
process.exit(bad ? 1 : 0);
