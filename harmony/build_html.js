/**
 * 从网页源文件生成鸿蒙版 index.html：
 *  1) 注入 localStorage → AndroidStorage 桥（数据落到 App 私有 preferences，可备份）
 *  2) 首启跳过隐私政策门禁（SKIP_PRIVACY_GATE）
 * 源文件保持不动（安卓/网页版仍要弹隐私门禁）。
 */
const fs = require('fs');
const path = require('path');

const SRC = process.env.APP_HTML || path.resolve(__dirname, '..', '礼来我往.html');
const OUT = path.join(__dirname, 'entry/src/main/resources/rawfile/index.html');

const SHIM = `<script>
/* 鸿蒙桥接：localStorage 重定向到 App 私有存储，保证数据存本机、可随备份导出 */
(function(){
  if(!window.AndroidStorage) return;
  var A = window.AndroidStorage;
  function LS(){
    this.getItem = function(k){ try{ var v=A.getItem(k); return (v===''||v===undefined)?null:v; }catch(e){ return null; } };
    this.setItem = function(k,v){ try{ A.setItem(k, String(v)); }catch(e){} };
    this.removeItem = function(k){ try{ A.removeItem(k); }catch(e){} };
    this.clear = function(){ try{ A.clear(); }catch(e){} };
    this.key = function(i){ try{ var k=A.key(i); return k===''?null:k; }catch(e){ return null; } };
    Object.defineProperty(this,'length',{ get:function(){ try{ return A.length(); }catch(e){ return 0; } } });
  }
  try{ Object.defineProperty(window,'localStorage',{ value:new LS(), configurable:true, writable:true }); }
  catch(e){ try{ window.localStorage = new LS(); }catch(e2){} }

  /* 文本类 blob 下载改为经桥写入用户选定位置（PDF 走 saveFile，不在此列） */
  if(A.saveBackup){
    var blobMap={};
    var origCreate=URL.createObjectURL;
    URL.createObjectURL=function(blob){ var u=origCreate.call(URL,blob); try{blobMap[u]=blob;}catch(e){} return u; };
    var origClick=HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click=function(){
      try{
        if(this.download && this.href && blobMap[this.href]){
          var b=blobMap[this.href];
          if(b.type && b.type!=='application/json' && b.type.indexOf('text/')!==0 && b.type.indexOf('json')<0){
            return origClick.apply(this,arguments);
          }
          var nm=this.download, rd=new FileReader();
          rd.onload=function(){
            try{
              var ok=A.saveBackup(nm, String(rd.result));
              if(window.toast) window.toast(ok?'已保存到你选择的位置':'导出失败，请重试');
            }catch(e){}
          };
          rd.readAsText(b);
          return;
        }
      }catch(e){}
      return origClick.apply(this,arguments);
    };
  }
})();
</script>`;

let html = fs.readFileSync(SRC, 'utf8');

const headMatch = html.match(/<head[^>]*>/i);
if (!headMatch) throw new Error('找不到 <head>，无法注入桥接脚本');
html = html.replace(headMatch[0], headMatch[0] + '\n' + SHIM);

const gateDecl = "var PRIV_KEY = 'privacy_ok_v1', PRIV_VER = '1';";
if (html.indexOf(gateDecl) < 0) throw new Error('找不到隐私门禁变量声明');
html = html.replace(gateDecl, "var SKIP_PRIVACY_GATE = true;\n  " + gateDecl);

const gateCond = 'if(!privAgreed()){';
if (html.indexOf(gateCond) < 0) throw new Error('找不到隐私门禁条件');
html = html.replace(gateCond, 'if(!SKIP_PRIVACY_GATE && !privAgreed()){');

if (html.indexOf('SKIP_PRIVACY_GATE = true') !== html.lastIndexOf('SKIP_PRIVACY_GATE = true')) {
  throw new Error('SKIP_PRIVACY_GATE 注入重复');
}

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, html, 'utf8');
console.log('OK ->', OUT, Buffer.byteLength(html), 'bytes');
console.log('SKIP_PRIVACY_GATE 出现次数:', (html.match(/SKIP_PRIVACY_GATE/g) || []).length);
