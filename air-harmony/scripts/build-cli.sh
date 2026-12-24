#!/usr/bin/env bash
# Builds an unsigned HAP with nothing but the OpenHarmony SDK (no DevEco Studio, no hvigor).
# usage: OHOS_SDK=/path/to/sdk/12 scripts/build-cli.sh [compatible API level, default 10]
set -euo pipefail
: "${OHOS_SDK:?set OHOS_SDK to a folder that holds ets/ js/ and toolchains/}"
MIN="${1:-10}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/entry/src/main"
OUT="$ROOT/.cli-build/api$MIN"
LOADER="$OHOS_SDK/ets/build-tools/ets-loader"
mkdir -p "$OUT"/{res,ets,cache,dist}

node - "$ROOT" "$OUT" "$MIN" "$OHOS_SDK" <<'JS'
const fs = require('fs'), path = require('path');
const [root, out, min, sdk] = process.argv.slice(2);
const JSON5 = require(path.join(sdk, 'ets/build-tools/ets-loader/node_modules/json5'));
const rd = f => JSON5.parse(fs.readFileSync(path.join(root, f), 'utf8'));
const app = rd('AppScope/app.json5').app;
const mod = rd('entry/src/main/module.json5').module;
Object.assign(app, { minAPIVersion: +min, targetAPIVersion: 12, apiReleaseType: 'Release', compileSdkVersion: '5.0.0.71', compileSdkType: 'OpenHarmony', debug: true, bundleType: 'app' });
Object.assign(mod, { packageName: 'entry', virtualMachine: 'ark12.0.6.0', compileMode: 'esmodule', dependencies: [] });
fs.writeFileSync(out + '/module.json', JSON.stringify({ app, module: mod }, null, 2));
fs.writeFileSync(out + '/build.json', JSON.stringify({
  compileMode: 'esmodule', projectRootPath: root, moduleName: 'entry', modulePathMap: { entry: root + '/entry' },
  packageManagerType: 'ohpm', nodeModulesPath: '', aceModuleRoot: root + '/entry/src/main/ets', hapMode: 'false',
  buildMode: 'Debug', patchConfig: undefined, compileEntry: [], harNameOhmMap: {}, compatibleSdkVersion: +min, compatibleSdkVersionStage: min === '12' ? 'beta5' : undefined,
  pkgContextInfo: { entry: { packageName: 'entry', bundleName: '', moduleName: '', version: '', entryPath: 'src/main/', isSO: false } }
}, null, 2));
const api = { compatible: +min, target: 12, releaseType: 'Release' };
fs.writeFileSync(out + '/pack.info', JSON.stringify({
  summary: {
    app: { bundleName: app.bundleName, version: { code: app.versionCode, name: app.versionName } },
    modules: [{
      mainAbility: mod.mainElement, deviceType: mod.deviceTypes, apiVersion: api,
      abilities: mod.abilities.map(a => ({ name: a.name, label: a.label })),
      distro: { moduleType: 'entry', installationFree: false, deliveryWithInstall: true, moduleName: 'entry' }
    }]
  },
  packages: [{ deviceType: mod.deviceTypes, moduleType: 'entry', deliveryWithInstall: true, name: 'entry-default' }]
}));
JS
"$OHOS_SDK/toolchains/restool" -i "$ROOT/AppScope" -i "$SRC" -j "$OUT/module.json" \
  -p com.liquidair.browser -o "$OUT/res" -r "$OUT/ResourceTable.txt" -f > "$OUT/restool.log" 2>&1 || { cat "$OUT/restool.log"; exit 1; }

# The SDK ships the ArkTS compiler as rollup plugins but not rollup itself (hvigor normally brings it).
TOOLS="$ROOT/.cli-build/tools"
if [ ! -d "$TOOLS/node_modules/rollup" ]; then
  mkdir -p "$TOOLS"; echo '{"private":true}' > "$TOOLS/package.json"
  (cd "$TOOLS" && npm i --silent --no-audit --no-fund rollup@3.10.1 @rollup/plugin-node-resolve@15.0.1 \
    @rollup/plugin-commonjs@24.0.1)
fi

cd "$LOADER"
env ETS_LOADER="$LOADER" NODE_PATH="$TOOLS/node_modules" NODE_OPTIONS=--max-old-space-size=6000 aceModuleRoot="$SRC/ets" aceModuleBuild="$OUT/ets" aceModuleJsonPath="$OUT/res/module.json" \
  aceProfilePath="$OUT/res/resources/base/profile" compileMode=moduleJson cachePath="$OUT/cache" \
  aceBuildJson="$OUT/build.json" appResource="$OUT/ResourceTable.txt" rawFileResource="$SRC/resources/rawfile" \
  runtimeOS=OpenHarmony sdkInfo=true minCompatibleSdk="$MIN" buildMode=debug \
  node "$ROOT/scripts/compile-ets.js" > "$OUT/compile.log" 2>&1 || { grep -A4 '^ERROR' "$OUT/compile.log" | head -"${ERR_LINES:-120}"; tail -1 "$OUT/compile.log"; exit 1; }
tail -1 "$OUT/compile.log"
test -f "$OUT/ets/modules.abc"
unset JAVA_TOOL_OPTIONS
java -jar "$OHOS_SDK/toolchains/lib/app_packing_tool.jar" --mode hap --json-path "$OUT/res/module.json" \
  --resources-path "$OUT/res/resources" --index-path "$OUT/res/resources.index" --pack-info-path "$OUT/pack.info" \
  --ets-path "$OUT/ets" --out-path "$OUT/dist/air-api$MIN-unsigned.hap" --force true
ls -la "$OUT/dist"
