import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { fileIo } from '@kit.CoreFileKit';
import { promptAction } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';

const STORE_NAME: string = 'ledger_store';
const IDX_KEY: string = '__ledger_idx';

/**
 * 与网页版同一份 HTML 的原生存储桥。
 * HTML 里会把 window.localStorage 重定向到本对象（名字固定为 AndroidStorage），
 * 所以这里只需实现 getItem / setItem / removeItem / clear / key / length / saveBackup
 * 这几个和安卓壳一致的方法，就能复用同一套页面代码。
 */
export class StorageBridge {
  private ctx: common.UIAbilityContext | null = null;
  private pref: preferences.Preferences | null = null;

  setContext(ctx: common.UIAbilityContext): void {
    this.ctx = ctx;
    this.ensure();
  }

  private ensure(): void {
    if (this.pref !== null || this.ctx === null) {
      return;
    }
    try {
      this.pref = preferences.getPreferencesSync(this.ctx, { name: STORE_NAME });
    } catch (e) {
      console.error('[StorageBridge] getPreferencesSync failed: ' + JSON.stringify(e));
      this.pref = null;
    }
  }

  private idx(): string[] {
    this.ensure();
    if (this.pref === null) {
      return [];
    }
    try {
      const raw = this.pref.getSync(IDX_KEY, '') as string;
      if (!raw) {
        return [];
      }
      const arr = JSON.parse(raw) as string[];
      return Array.isArray(arr) ? arr : [];
    } catch (e) {
      return [];
    }
  }

  private saveIdx(list: string[]): void {
    if (this.pref === null) {
      return;
    }
    try {
      this.pref.putSync(IDX_KEY, JSON.stringify(list));
      this.pref.flushSync();
    } catch (e) {
      console.error('[StorageBridge] saveIdx failed: ' + JSON.stringify(e));
    }
  }

  getItem(key: string): string {
    this.ensure();
    if (this.pref === null) {
      return '';
    }
    try {
      if (!this.pref.hasSync(key)) {
        return '';
      }
      const v = this.pref.getSync(key, '');
      return typeof v === 'string' ? v : String(v);
    } catch (e) {
      return '';
    }
  }

  setItem(key: string, value: string): boolean {
    this.ensure();
    if (this.pref === null) {
      return false;
    }
    try {
      this.pref.putSync(key, value);
      this.pref.flushSync();
      const list = this.idx();
      if (list.indexOf(key) < 0) {
        list.push(key);
        this.saveIdx(list);
      }
      return true;
    } catch (e) {
      console.error('[StorageBridge] setItem failed: ' + JSON.stringify(e));
      return false;
    }
  }

  removeItem(key: string): boolean {
    this.ensure();
    if (this.pref === null) {
      return false;
    }
    try {
      this.pref.deleteSync(key);
      this.pref.flushSync();
      const list = this.idx().filter((k: string) => k !== key);
      this.saveIdx(list);
      return true;
    } catch (e) {
      return false;
    }
  }

  clear(): boolean {
    this.ensure();
    if (this.pref === null) {
      return false;
    }
    try {
      this.pref.clearSync();
      this.pref.flushSync();
      this.saveIdx([]);
      return true;
    } catch (e) {
      return false;
    }
  }

  key(index: number): string {
    const list = this.idx();
    if (index < 0 || index >= list.length) {
      return '';
    }
    return list[index];
  }

  length(): number {
    return this.idx().length;
  }

  /** 导出备份 / 导出文本：弹系统「保存到」面板，由用户选位置 */
  saveBackup(fileName: string, text: string): boolean {
    this.persistText(fileName, text).catch((e: Error) => {
      console.error('[StorageBridge] saveBackup failed: ' + e.message);
    });
    return true;
  }

  /** 导出 PDF 等二进制：base64 解码后写入用户选定的位置 */
  saveFile(fileName: string, base64: string): boolean {
    if (this.ctx === null) {
      return false;
    }
    try {
      const helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(base64);
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [fileName];
      const viewPicker = new picker.DocumentViewPicker(this.ctx);
      viewPicker.save(options).then((uris: string[]) => {
        if (uris === undefined || uris.length === 0) {
          return;
        }
        const f = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          fileIo.writeSync(f.fd, bytes.buffer as ArrayBuffer);
          promptAction.showToast({ message: '已保存', duration: 1800 });
        } finally {
          fileIo.closeSync(f);
        }
      }).catch((e: Error) => {
        console.error('[StorageBridge] saveFile picker failed: ' + e.message);
      });
      return true;
    } catch (e) {
      console.error('[StorageBridge] saveFile failed: ' + JSON.stringify(e));
      return false;
    }
  }

  private async persistText(fileName: string, text: string): Promise<void> {
    if (this.ctx === null) {
      return;
    }
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    const viewPicker = new picker.DocumentViewPicker(this.ctx);
    const uris = await viewPicker.save(options);
    if (uris === undefined || uris.length === 0) {
      return;
    }
    const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, text);
      promptAction.showToast({ message: '已保存', duration: 1800 });
    } finally {
      fileIo.closeSync(file);
    }
  }
}
