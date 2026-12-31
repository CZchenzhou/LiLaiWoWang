# -*- coding: utf-8 -*-
"""
礼来我往 鸿蒙版一键出包：
  1) hvigorw assembleApp -p buildMode=release  -> 未签名 HAP / .app
  2) hap-sign-tool sign-app 签 HAP
  3) 用已签 HAP 重打 .app
  4) 给 .app 自身签名（-signCode 0）
  5) verify-app 双校验
"""
import os
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
DEVECO = os.environ.get("DEVECO_HOME", r"C:\Program Files\Huawei\DevEco Studio")
HVIGOR = os.path.join(DEVECO, "tools", "hvigor", "bin", "hvigorw.bat")
JAVA = os.path.join(DEVECO, "jbr", "bin", "java.exe")
SIGN_JAR = os.path.join(DEVECO, "sdk", "default", "openharmony", "toolchains", "lib", "hap-sign-tool.jar")

KEYS = os.environ.get("LEDGER_KEYS_DIR", os.path.join(ROOT, "keys"))
P12 = os.path.join(KEYS, "ledger.p12")
CER = os.path.join(KEYS, "ledger.cer")
P7B = os.path.join(KEYS, "ledgerRelease.p7b")
ALIAS = os.environ.get("LEDGER_KEY_ALIAS", "ledger")
PWD = os.environ.get("LEDGER_KEY_PWD", "")
API = "24"

APP_NAME = "礼来我往-鸿蒙-release.app"


def log(msg):
    print("[sign_app] " + msg, flush=True)


def run(cmd, env=None, cwd=ROOT):
    log("RUN " + (" ".join(cmd) if isinstance(cmd, list) else cmd))
    p = subprocess.run(cmd, cwd=cwd, env=env, shell=isinstance(cmd, str))
    if p.returncode != 0:
        raise SystemExit("[sign_app] FAILED rc=%d" % p.returncode)


def build():
    env = os.environ.copy()
    env["JAVA_HOME"] = os.path.join(DEVECO, "jbr")
    env["NODE_HOME"] = os.path.join(DEVECO, "tools", "node")
    env["DEVECO_SDK_HOME"] = os.path.join(DEVECO, "sdk")
    env["PATH"] = os.path.join(env["JAVA_HOME"], "bin") + os.pathsep + \
                  env["NODE_HOME"] + os.pathsep + \
                  os.path.join(DEVECO, "tools", "ohpm", "bin") + os.pathsep + env["PATH"]
    run([HVIGOR, "assembleApp", "-p", "buildMode=release", "--no-daemon"], env=env)


def find_one(pattern_dir, suffix, prefer="unsigned"):
    hits = []
    for base, _dirs, files in os.walk(pattern_dir):
        for f in files:
            if f.endswith(suffix):
                hits.append(os.path.join(base, f))
    if not hits:
        raise SystemExit("[sign_app] 找不到 %s（%s）" % (suffix, pattern_dir))
    for h in hits:
        if prefer in os.path.basename(h):
            return h
    return sorted(hits)[0]


def sign_hap(src, dst):
    run([JAVA, "-jar", SIGN_JAR, "sign-app",
         "-mode", "localSign",
         "-keyAlias", ALIAS,
         "-keyPwd", PWD,
         "-appCertFile", CER,
         "-profileFile", P7B,
         "-inFile", src,
         "-signAlg", "SHA256withECDSA",
         "-keystoreFile", P12,
         "-keystorePwd", PWD,
         "-outFile", dst,
         "-compatibleVersion", API,
         "-signCode", "1"])


def repack_app(unsigned_app, signed_hap, out_app):
    with zipfile.ZipFile(unsigned_app, "r") as zin:
        names = zin.namelist()
        log("原 .app 内容: " + ", ".join(names))
        with zipfile.ZipFile(out_app, "w", zipfile.ZIP_DEFLATED) as zout:
            for item in zin.infolist():
                if item.filename.endswith(".hap"):
                    zout.write(signed_hap, "entry-default.hap")
                else:
                    zout.writestr(item, zin.read(item.filename))


def sign_app_pkg(src, dst):
    run([JAVA, "-jar", SIGN_JAR, "sign-app",
         "-mode", "localSign",
         "-keyAlias", ALIAS,
         "-keyPwd", PWD,
         "-appCertFile", CER,
         "-profileFile", P7B,
         "-inFile", src,
         "-signAlg", "SHA256withECDSA",
         "-keystoreFile", P12,
         "-keystorePwd", PWD,
         "-outFile", dst,
         "-signCode", "0"])


def verify_app(pkg, tag):
    cert = os.path.join(ROOT, "_verify_%s_cert.cer" % tag)
    prof = os.path.join(ROOT, "_verify_%s_profile.p7b" % tag)
    run([JAVA, "-jar", SIGN_JAR, "verify-app",
         "-inFile", pkg,
         "-outCertChain", cert,
         "-outProfile", prof])
    log("verify-app OK (%s)" % tag)


def main():
    if not PWD:
        raise SystemExit("[sign_app] 请先设置环境变量 LEDGER_KEY_PWD（签名密码不入库）")
    for f in (P12, CER, P7B):
        if not os.path.exists(f):
            raise SystemExit("[sign_app] 缺少签名材料: " + f)

    build()
    unsigned_hap = find_one(os.path.join(ROOT, "entry", "build"), ".hap", "unsigned")
    unsigned_app = find_one(os.path.join(ROOT, "build"), ".app", "unsigned")
    log("unsigned HAP: " + unsigned_hap)
    log("unsigned APP: " + unsigned_app)

    signed_hap = os.path.join(ROOT, "礼来我往-鸿蒙-signed.hap")
    sign_hap(unsigned_hap, signed_hap)
    log("signed HAP: %d bytes" % os.path.getsize(signed_hap))
    verify_app(signed_hap, "hap")

    repacked = os.path.join(ROOT, "礼来我往-鸿蒙-unsigned.app")
    repack_app(unsigned_app, signed_hap, repacked)
    log("repacked APP: %d bytes" % os.path.getsize(repacked))

    final = os.path.join(ROOT, APP_NAME)
    sign_app_pkg(repacked, final)
    log("final APP: %d bytes -> %s" % (os.path.getsize(final), final))
    verify_app(final, "app")
    log("ALL OK")


if __name__ == "__main__":
    main()
