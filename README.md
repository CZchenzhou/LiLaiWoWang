# 礼来我往

一个完全离线的人情账本：借钱、还钱、随礼、收礼，记在一页纸上。应用不申请网络权限，数据只保存在本机。

- HarmonyOS 包名：`com.cz.ledger.hm`（当前版本 1.5.5 / versionCode 4）
- Android 包名：`com.cz.ledger`（当前版本 1.5.4 / versionCode 11）
- 隐私政策：https://lilaiwowang-privacy.app.workbuddy.host/?sharecode=U6BTCRD3SV

## 功能

- 红包墙：按人聚合往来，照片印章、四款封面、分组胶囊
- 说人话记账：自然语言识别姓名、金额、日期、支付方式、事由
- 借账管理：借/还/欠一屏，未结清/已结清筛选，按名字搜索
- 随礼管理：送出/收到分开，七类事由，批量记收到
- 我的礼金码 / 扫码收礼：客人生成二维码，主人扫码或从相册选码图读取，进入待核对后入账；**全程离线，不经过服务器**
- 礼簿导出 PDF：A4 排版，列可勾选
- JSON 备份导出与导入恢复

## 目录结构

```text
.
├── 礼来我往.html                 # WebView 主页面（内含 jsQR）
├── gift-form.html                # 收礼填单页
├── privacy-site/index.html       # 隐私政策静态页
├── android/                      # Android 壳工程与打包脚本
│   ├── app/
│   ├── build.js
│   └── make_icons.py
├── harmony/                      # HarmonyOS 工程
│   ├── AppScope/
│   ├── entry/
│   ├── build_html.js
│   ├── sign_app.py
│   └── build-profile.json5
└── docs/                         # 维护手册、版本特性与上架文案
```

## 构建

### HarmonyOS

需要本机安装 DevEco Studio，并在 `harmony/keys/` 放入自己的发布签名材料（`ledger.p12`、`ledger.cer`、`ledgerRelease.p7b`）。签名材料不入库。

```bash
# 1. 生成鸿蒙版 rawfile/index.html
node harmony/build_html.js

# 2. 设置签名密码后出包
export LEDGER_KEY_PWD="你的签名密码"
python harmony/sign_app.py
```

可选环境变量：`DEVECO_HOME`、`LEDGER_KEYS_DIR`、`LEDGER_KEY_ALIAS`、`APP_HTML`。`sign_app.py` 默认不加 `clean`，避免清理构建产物时被拦截。

### Android

需要 JDK 17、Android SDK、`apk_build` 工具目录（含 `add_dex.py`），以及自己的 keystore。签名材料和 SDK 均不入库。

```bash
export ANDROID_TOOL_HOME="/path/to/apk_build"
export ANDROID_KEYSTORE="/path/to/your.keystore"
export ANDROID_KEY_ALIAS="your-alias"
export ANDROID_KEY_PASSWORD="你的密码"
node android/build.js
```

可选环境变量：`PYTHON`、`APP_OUT_DIR`。`android/app/assets/index.html` 是随包页面，改动 `礼来我往.html` 后需要同步。

## 隐私与权限

- 应用不申请网络权限，不连接互联网，不收集、不上传个人信息。
- HarmonyOS 仅声明 `ohos.permission.CAMERA`（user_grant），用于「扫码收礼」识别礼金二维码；也可改用相册选码图。
- 二维码只是两台手机之间的离线数据线：`LWL1|姓名|金额|事由|日期|校验和`。

## 未入库内容

为安全与仓库体积考虑，以下内容不在本仓库中：

- 签名私钥、证书、Profile、keystore 及任何密码
- 构建产物：`.apk`、`.app`、`.hap`、签名中间文件
- 二进制图标 PNG（`app_icon.png`、`ic_launcher.png`）与商店截图
- 本地构建缓存、日志与临时脚本

本地维护与发布记录见私有资料库中的「礼来我往」文件夹，以及 `docs/` 目录。
