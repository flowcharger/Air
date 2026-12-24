// Runs the SDK's ArkTS compiler (ets-loader) the way hvigor does, without hvigor.
const path = require('path');
const L = process.env.ETS_LOADER;
const { rollup } = require('rollup');
const commonjs = require('@rollup/plugin-commonjs');
const resolve = require('@rollup/plugin-node-resolve');
process.env.watchMode = 'false';
process.env.compileTool = 'rollup';
const { projectConfig, readAppResource, globalModulePaths } = require(L + '/main');
const { getEntryObj } = require(L + '/lib/fast_build/common/process_project_config');
const { getResolveModules } = require(L + '/lib/utils');
const { etsTransform } = require(L + '/lib/fast_build/ets_ui/rollup-plugin-ets-typescript');
const { etsChecker } = require(L + '/lib/fast_build/ets_ui/rollup-plugin-ets-checker');
const { apiTransform } = require(L + '/lib/fast_build/system_api/rollup-plugin-system-api');
const { initArkConfig } = require(L + '/lib/fast_build/ark_compiler/common/process_ark_config');
const { genAbc } = require(L + '/lib/fast_build/ark_compiler/rollup-plugin-gen-abc');

let errors = 0;
let warnings = 0;
const strip = m => String(m).replace(/\u001b\[[0-9;]*m/g, '');
function report(level, m) {
  if (level === 'error') { errors++; } else { warnings++; }
  console.log(level.toUpperCase() + ' ' + strip(m).trim());
}
const logger = {
  debug() {}, info() {}, log() {},
  warn: (...m) => report('warn', m.join(' ')),
  error: (...m) => report('error', m.join(' ')),
  printError: m => report('error', JSON.stringify(m)),
  printErrorAndExit: m => { report('error', JSON.stringify(m)); process.exit(1); }
};

getEntryObj();
readAppResource(process.env.appResource);
const built = JSON.parse(require('fs').readFileSync(process.env.aceBuildJson, 'utf8'));
const min = Number(process.env.minCompatibleSdk);
Object.assign(projectConfig, built, {
  buildMode: 'Debug', buildArkMode: 'debug', runtimeOS: 'OpenHarmony', compileSdkVersion: 12, etsLoaderVersion: '5.0.0.71',
  compatibleSdkVersion: min, minAPIVersion: min, deviceTypes: ['phone', 'tablet'],
  entryModuleName: 'entry', moduleName: 'entry', projectTopDir: built.projectRootPath, modulePath: built.modulePathMap.entry,
  strictMode: undefined
});
initArkConfig(process.env, projectConfig);

const share = {
  projectConfig, symlinkMap: {}, getLogger: () => logger,
  throwArkTsCompilerError: m => { report('error', m); }
};
/** hvigor's rollup fork also puts these two on a module's info. */
function forkInfo(info) {
  if (!info || info.getNodeByType) { return info; }
  const body = () => (info.ast && info.ast.body) || [];
  return new Proxy(info, {
    get(t, k) {
      if (k === 'getNodeByType') {
        return (...types) => new Map(types.map(type => [type, new Set(body().filter(n => n.type === type))]));
      }
      if (k === 'importedIdMaps') {
        const sources = [...new Set(body().filter(n => n.source).map(n => n.source.value))];
        const map = {};
        sources.forEach((src, i) => { map[src] = t.importedIds[i]; });
        return map;
      }
      return t[k];
    }
  });
}
/** hvigor's rollup fork hands every hook these; stock rollup does not. */
function withShare(plugin) {
  const wrap = f => function (...a) {
    if (!this.share) {
      this.share = share;
      const info = this.getModuleInfo;
      this.getModuleInfo = id => forkInfo(info.call(this, id));
    }
    this.async = job => job();
    this.signal = () => {};
    return f.apply(this, a);
  };
  for (const k of Object.keys(plugin)) {
    if (typeof plugin[k] === 'function') {
      plugin[k] = wrap(plugin[k]);
    } else if (plugin[k] && typeof plugin[k].handler === 'function') {
      plugin[k].handler = wrap(plugin[k].handler);
    }
  }
  return plugin;
}

(async () => {
  await rollup({
    input: projectConfig.entryObj,
    onwarn: w => { if (!['CIRCULAR_DEPENDENCY', 'UNUSED_EXTERNAL_IMPORT', 'THIS_IS_UNDEFINED', 'EVAL'].includes(w.code)) { report('warn', w.message); } },
    treeshake: false,
    external: id => /^@(ohos|kit|system|hms|native|app|bundle)[.:]/.test(id),
    plugins: [
      resolve({
        extensions: ['.js', '.ets', '.ts', '.d.ts', '.d.ets'],
        modulePaths: [path.resolve(projectConfig.projectPath), path.resolve(L, 'node_modules'), ...(globalModulePaths || []),
          ...getResolveModules(path.resolve(projectConfig.projectPath), false)]
      }),
      commonjs(), etsChecker(), etsTransform(), apiTransform(), genAbc()
    ].map(withShare)
  });
  process.on('exit', () => {
    console.log(`ArkTS compile: ${errors} errors, ${warnings} warnings`);
    if (errors) { process.exitCode = 1; }
  });
})().catch(e => { report('error', (e.loc ? e.loc.file + ':' + e.loc.line + '\n' + e.frame + '\n' : '') + (e.stack || e)); console.log('ArkTS compile failed'); process.exit(1); });
