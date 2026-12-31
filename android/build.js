const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const TOOL = process.env.ANDROID_TOOL_HOME || path.resolve(__dirname, '..', '.tools', 'apk_build');
const PROJ = __dirname;
const WS = process.env.APP_OUT_DIR || path.resolve(__dirname, '..');
const APP = path.join(PROJ, 'app');
const OUT = path.join(PROJ, 'out');
const PY = process.env.PYTHON || 'python';
const logLines = [];
function log(s){ const t = new Date().toISOString().slice(11,19) + ' ' + s; logLines.push(t); console.log(t); }
function writeLog(){ fs.writeFileSync(path.join(OUT,'build.log'), logLines.join('\n'), 'utf8'); }
fs.mkdirSync(OUT, { recursive: true });
const jdkHome = path.join(TOOL, fs.readdirSync(TOOL).find(d => d.startsWith('jdk-')));
const sdk = path.join(TOOL, 'android-sdk');
const aapt2 = path.join(sdk, 'build-tools/33.0.2/aapt2.exe');
const d8jar = path.join(sdk, 'build-tools/33.0.2/lib/d8.jar');
const apksignerJar = path.join(sdk, 'build-tools/33.0.2/lib/apksigner.jar');
const androidJar = path.join(sdk, 'platforms/android-33/android.jar');
const ks = process.env.ANDROID_KEYSTORE || '';
const ALIAS = process.env.ANDROID_KEY_ALIAS || 'ledger';
const KSPASS = process.env.ANDROID_KEY_PASSWORD || '';
if (!ks || !KSPASS) { console.error('请设置 ANDROID_KEYSTORE 与 ANDROID_KEY_PASSWORD（签名材料不入库）'); process.exit(1); }
const env = Object.assign({}, process.env, { JAVA_HOME: jdkHome, ANDROID_SDK_ROOT: sdk, ANDROID_HOME: sdk });
function run(tool, args, logName){
  log('RUN ' + path.basename(tool) + ' ' + args.join(' '));
  const out = path.join(OUT, logName);
  try {
    const r = execFileSync(tool, args, { env, maxBuffer: 1024*1024*64, encoding: 'utf8' });
    if (r && r.trim()) fs.writeFileSync(out, r, 'utf8');
    return true;
  } catch (e) {
    fs.writeFileSync(out, (e.stdout||'') + '\n' + (e.stderr||'') + '\n' + (e.message||''), 'utf8');
    log('  !! FAILED -> ' + out);
    return false;
  }
}
log('=== ledger build start ===');
if (!run(aapt2, ['compile','--dir', path.join(APP,'res'), '-o', path.join(OUT,'compiled.flata')], 'aapt2_compile.log')) process.exit(1);
if (!fs.existsSync(path.join(OUT,'compiled.flata'))) { log('FATAL compiled.flata'); writeLog(); process.exit(1); }
if (!run(aapt2, ['link', path.join(OUT,'compiled.flata'), '-I', androidJar, '--manifest', path.join(APP,'AndroidManifest.xml'), '--java', path.join(OUT,'gen'), '-A', path.join(APP,'assets'), '-o', path.join(OUT,'app-unsigned.apk'), '--no-version-vectors'], 'aapt2_link.log')) process.exit(1);
if (!fs.existsSync(path.join(OUT,'app-unsigned.apk'))) { log('FATAL unsigned apk'); writeLog(); process.exit(1); }
const SRC_DIR = path.join(APP,'src');
const javaFiles = [];
(function walk(d){ for (const x of fs.readdirSync(d,{withFileTypes:true})) { const f=path.join(d,x.name);
  if (x.isDirectory()) walk(f); else if (x.name.endsWith('.java')) javaFiles.push(f); } })(SRC_DIR);
let rJava=null;
(function walk(d){ for (const x of fs.readdirSync(d,{withFileTypes:true})) { const f=path.join(d,x.name); if (x.isDirectory()) walk(f); else if (x.name==='R.java') rJava=f; } })(path.join(OUT,'gen'));
log('R.java = ' + rJava + ' | java files = ' + javaFiles.length);
if (!run(path.join(jdkHome,'bin/javac.exe'), ['-encoding','UTF-8','-cp', androidJar, '-d', path.join(OUT,'classes')].concat(javaFiles).concat([rJava]), 'javac.log')) process.exit(1);
if (!fs.existsSync(path.join(OUT,'classes/com/cz/ledger/MainActivity.class'))) { log('FATAL MainActivity.class'); writeLog(); process.exit(1); }
if (!run(path.join(jdkHome,'bin/jar.exe'), ['cf', path.join(OUT,'classes.jar'), '-C', path.join(OUT,'classes'), '.'], 'jar.log')) process.exit(1);
fs.mkdirSync(path.join(OUT,'dex'), { recursive: true });
if (!run(path.join(jdkHome,'bin/java.exe'), ['-cp', d8jar, 'com.android.tools.r8.D8', '--min-api','24', '--output', path.join(OUT,'dex'), path.join(OUT,'classes.jar')], 'd8.log')) process.exit(1);
if (fs.readdirSync(path.join(OUT,'dex')).filter(f=>f.startsWith('classes')&&f.endsWith('.dex')).length===0) { log('FATAL no dex'); writeLog(); process.exit(1); }
if (!run(PY, [path.join(TOOL,'add_dex.py'), path.join(OUT,'app-unsigned.apk'), path.join(OUT,'dex')], 'adddex.log')) process.exit(1);
if (!run(path.join(jdkHome,'bin/java.exe'), ['-cp', apksignerJar, 'com.android.apksigner.ApkSignerTool', 'sign', '--ks', ks, '--ks-key-alias', ALIAS, '--ks-pass', 'pass:'+KSPASS, '--key-pass', 'pass:'+KSPASS, '--v1-signing-enabled','true', '--v2-signing-enabled','true', '--out', path.join(OUT,'app-final.apk'), path.join(OUT,'app-unsigned.apk')], 'sign.log')) process.exit(1);
if (!fs.existsSync(path.join(OUT,'app-final.apk'))) { log('FATAL signed apk'); writeLog(); process.exit(1); }
log('SUCCESS signed size=' + fs.statSync(path.join(OUT,'app-final.apk')).size);
const name = '礼来我往.apk';
for (const dst of [path.join(OUT,name), path.join(WS,name)]) {
  if (fs.existsSync(dst)) fs.unlinkSync(dst);
  fs.copyFileSync(path.join(OUT,'app-final.apk'), dst);
  log('OUT -> ' + dst + ' ' + fs.statSync(dst).size);
}
log('=== build done ==='); writeLog();
