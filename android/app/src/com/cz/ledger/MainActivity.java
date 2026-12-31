package com.cz.ledger;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

public class MainActivity extends Activity {

    private static final int REQ_FILE = 1001;
    private static final String STORE_FILE = "ledger_storage.json";
    private WebView webView;
    private ValueCallback<Uri[]> mFilePathCallback;

    /** 把网页的 localStorage 持久化到 App 私有文件，数据完全存于本机、可随 App 备份。 */
    private class StorageBridge {

        private File store() {
            return new File(getFilesDir(), STORE_FILE);
        }

        private JSONObject load() {
            try {
                File f = store();
                if (!f.exists()) return new JSONObject();
                String s = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
                return new JSONObject(s);
            } catch (Exception e) {
                return new JSONObject();
            }
        }

        private void save(JSONObject o) {
            try {
                Files.write(store().toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
            } catch (Exception ignored) {
            }
        }

        @android.webkit.JavascriptInterface
        public String getItem(String k) {
            JSONObject o = load();
            return o.has(k) ? o.optString(k, null) : null;
        }

        @android.webkit.JavascriptInterface
        public void setItem(String k, String v) {
            JSONObject o = load();
            try {
                o.put(k, v);
                save(o);
            } catch (Exception ignored) {
            }
        }

        @android.webkit.JavascriptInterface
        public void removeItem(String k) {
            JSONObject o = load();
            o.remove(k);
            save(o);
        }

        @android.webkit.JavascriptInterface
        public void clear() {
            save(new JSONObject());
        }

        @android.webkit.JavascriptInterface
        public String key(int i) {
            JSONObject o = load();
            try {
                return o.names().getString(i);
            } catch (Exception e) {
                return null;
            }
        }

        @android.webkit.JavascriptInterface
        public int length() {
            return load().length();
        }

        /** "导出备份"/"保存到本机"落盘到手机"下载"目录，返回是否成功。 */
        @android.webkit.JavascriptInterface
        public boolean saveBackup(String name, String content) {
            try {
                if (name == null || name.length() == 0) name = "礼来我往备份.json";
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentResolver cr = getContentResolver();
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.Downloads.DISPLAY_NAME, name);
                    cv.put(MediaStore.Downloads.MIME_TYPE,
                            name.endsWith(".html") ? "text/html" : "application/json");
                    cv.put(MediaStore.Downloads.IS_PENDING, 1);
                    Uri uri = cr.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                    if (uri == null) return false;
                    OutputStream os = cr.openOutputStream(uri);
                    if (os == null) return false;
                    os.write(content.getBytes(StandardCharsets.UTF_8));
                    os.flush();
                    os.close();
                    ContentValues done = new ContentValues();
                    done.put(MediaStore.Downloads.IS_PENDING, 0);
                    cr.update(uri, done, null, null);
                    return true;
                } else {
                    File dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
                    if (dir != null && !dir.exists()) dir.mkdirs();
                    File f = new File(dir, name);
                    FileOutputStream fos = new FileOutputStream(f);
                    fos.write(content.getBytes(StandardCharsets.UTF_8));
                    fos.flush();
                    fos.close();
                    return true;
                }
            } catch (Exception e) {
                return false;
            }
        }

        /** 导出 PDF 等二进制文件：base64 解码后写入手机「下载」目录，返回是否成功。 */
        @android.webkit.JavascriptInterface
        public boolean saveFile(String name, String base64) {
            try {
                if (name == null || name.length() == 0) name = "礼来我往导出.pdf";
                byte[] data = android.util.Base64.decode(base64, android.util.Base64.DEFAULT);
                String mime = name.endsWith(".pdf") ? "application/pdf" : "application/octet-stream";
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentResolver cr = getContentResolver();
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.Downloads.DISPLAY_NAME, name);
                    cv.put(MediaStore.Downloads.MIME_TYPE, mime);
                    cv.put(MediaStore.Downloads.IS_PENDING, 1);
                    Uri uri = cr.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                    if (uri == null) return false;
                    OutputStream os = cr.openOutputStream(uri);
                    if (os == null) return false;
                    os.write(data);
                    os.flush();
                    os.close();
                    ContentValues done = new ContentValues();
                    done.put(MediaStore.Downloads.IS_PENDING, 0);
                    cr.update(uri, done, null, null);
                    return true;
                } else {
                    File dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
                    if (dir != null && !dir.exists()) dir.mkdirs();
                    File f = new File(dir, name);
                    FileOutputStream fos = new FileOutputStream(f);
                    fos.write(data);
                    fos.flush();
                    fos.close();
                    return true;
                }
            } catch (Exception e) {
                return false;
            }
        }
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        webView = new WebView(this);
        setContentView(webView);

        webView.getSettings().setJavaScriptEnabled(true);
        webView.getSettings().setDomStorageEnabled(true);
        webView.getSettings().setDatabaseEnabled(true);
        webView.getSettings().setAllowFileAccess(false);
        webView.getSettings().setAllowContentAccess(false);

        webView.addJavascriptInterface(new StorageBridge(), "AndroidStorage");

        webView.setWebViewClient(new WebViewClient());

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view,
                                            ValueCallback<Uri[]> filePathCallback,
                                            FileChooserParams fileChooserParams) {
                if (mFilePathCallback != null) {
                    mFilePathCallback.onReceiveValue(null);
                }
                mFilePathCallback = filePathCallback;
                try {
                    Intent intent = fileChooserParams.createIntent();
                    startActivityForResult(intent, REQ_FILE);
                    return true;
                } catch (ActivityNotFoundException e) {
                    mFilePathCallback = null;
                    return false;
                }
            }
        });

        webView.loadUrl("file:///android_asset/index.html");
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == REQ_FILE) {
            if (mFilePathCallback != null) {
                Uri[] results = null;
                if (resultCode == Activity.RESULT_OK && data != null) {
                    Uri uri = data.getData();
                    if (uri != null) {
                        results = new Uri[]{uri};
                    }
                }
                mFilePathCallback.onReceiveValue(results);
                mFilePathCallback = null;
            }
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
    }
}
