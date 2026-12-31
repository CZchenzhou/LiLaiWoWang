import { webview } from '@kit.ArkWeb';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { StorageBridge } from '../common/StorageBridge';

@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: StorageBridge = new StorageBridge();

  aboutToAppear(): void {
    this.bridge.setContext(getContext(this) as common.UIAbilityContext);
  }

  /**
   * 把 Picker 返回的 media/document URI 复制进应用沙箱，再交给 Web 组件。
   * HarmonyOS 6.1.0（API 26）上 ArkWeb 的 FileReader 读不了相册 URI，
   * 需要先落成本应用可读的沙箱路径；复制失败时保留原 URI 作为兜底。
   */
  private stagePickedFile(uri: string, suffix: string): string {
    const ctx = getContext(this) as common.UIAbilityContext;
    const dest: string = `${ctx.cacheDir}/web_file_pick${suffix}`;
    let srcFd: number = -1;
    let dstFd: number = -1;
    try {
      const src = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      srcFd = src.fd;
      const dst = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      dstFd = dst.fd;
      fileIo.copyFileSync(srcFd, dstFd);
      console.info(`[WebFilePick] staged ${uri} -> ${dest}`);
      return dest;
    } catch (e) {
      console.error(`[WebFilePick] stage failed, fallback to uri ${uri}: ${JSON.stringify(e)}`);
      return uri;
    } finally {
      if (srcFd >= 0) {
        try { fileIo.closeSync(srcFd); } catch (e) {}
      }
      if (dstFd >= 0) {
        try { fileIo.closeSync(dstFd); } catch (e) {}
      }
    }
  }

  /**
   * ArkWeb（API 26+）会把 accept="image/*" 展开成扩展名列表
   * （.jpg,.png,.heic,...），字符串里不再含 "image"，所以除了
   * "image" 关键字还要识别常见图片扩展名。
   */
  private wantImage(accept: string): boolean {
    if (accept.indexOf('image') >= 0) {
      return true;
    }
    const exts: string[] = ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif', '.gif', '.bmp', '.avif'];
    for (let i = 0; i < exts.length; i++) {
      if (accept.indexOf(exts[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  /** 从 URI 尾部取扩展名（含点），取不到时用 fallback */
  private suffixOf(uri: string, fallback: string): string {
    const name: string = uri.substring(uri.lastIndexOf('/') + 1);
    const dot: number = name.lastIndexOf('.');
    if (dot > 0 && dot < name.length - 1) {
      return name.substring(dot).toLowerCase();
    }
    return fallback;
  }

  build() {
    Column() {
      Web({ src: $rawfile('index.html'), controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .imageAccess(true)
        .onlineImageAccess(true)
        .zoomAccess(false)
        .darkMode(WebDarkMode.Off)
        .forceDarkAccess(false)
        .horizontalScrollBarAccess(false)
        .verticalScrollBarAccess(false)
        // 图片：只调系统相册选择器（PhotoViewPicker），不提供拍照入口；
        // 其余文件（导入备份的 JSON）走系统文件选择器。
        .onShowFileSelector((event) => {
          const rawAccept: string[] | string = event.fileSelector.getAcceptType();
          let accept: string = '';
          if (typeof rawAccept === 'string') {
            accept = rawAccept;
          } else if (rawAccept instanceof Array) {
            accept = rawAccept.join(',');
          }
          accept = accept.toLowerCase();
          console.info(`[WebFilePick] accept=${accept}`);
          if (this.wantImage(accept)) {
            const opt: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
            opt.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
            opt.maxSelectNumber = 1;
            new photoAccessHelper.PhotoViewPicker().select(opt).then((res: photoAccessHelper.PhotoSelectResult) => {
              const uris: string[] = res.photoUris;
              console.info(`[WebFilePick] photoUris=${JSON.stringify(uris)}`);
              const staged: string[] = uris.map((uri: string) => this.stagePickedFile(uri, this.suffixOf(uri, '.jpg')));
              event.result.handleFileList(staged);
            }).catch((e: BusinessError) => {
              console.error(`[WebFilePick] photo picker failed: ${JSON.stringify(e)}`);
              event.result.handleFileList([]);
            });
            return true;
          }
          const dopt: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
          dopt.maxSelectNumber = 1;
          new picker.DocumentViewPicker(getContext(this)).select(dopt).then((uris: string[]) => {
            console.info(`[WebFilePick] documentUris=${JSON.stringify(uris)}`);
            const staged: string[] = uris.map((uri: string) => this.stagePickedFile(uri, this.suffixOf(uri, '.json')));
            event.result.handleFileList(staged);
          }).catch((e: BusinessError) => {
            console.error(`[WebFilePick] document picker failed: ${JSON.stringify(e)}`);
            event.result.handleFileList([]);
          });
          return true;
        })
        // 扫码收礼：网页 getUserMedia 请求摄像头时，先弹系统授权框，
        // 用户同意后 grant，拒绝或申请失败则 deny；非摄像头请求一律拒绝。
        .onPermissionRequest((event) => {
          if (!event) {
            return;
          }
          const resources: Array<string> = event.request.getAccessibleResource();
          console.info(`[WebPerm] origin=${event.request.getOrigin()} resources=${JSON.stringify(resources)}`);
          if (resources.indexOf('TYPE_VIDEO_CAPTURE') < 0) {
            event.request.deny();
            return;
          }
          const permList: Array<Permissions> = ['ohos.permission.CAMERA'];
          const atManager = abilityAccessCtrl.createAtManager();
          atManager.requestPermissionsFromUser(getContext(this) as common.UIAbilityContext, permList)
            .then((result) => {
              const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
              console.info(`[WebPerm] camera authResults=${JSON.stringify(result.authResults)} granted=${granted}`);
              if (granted) {
                event.request.grant(['TYPE_VIDEO_CAPTURE']);
              } else {
                event.request.deny();
              }
            })
            .catch((e: BusinessError) => {
              console.error(`[WebPerm] requestPermissionsFromUser failed: ${JSON.stringify(e)}`);
              event.request.deny();
            });
        })
        .onConsole((event) => {
          console.info(`[H5] ${event.message.getMessage()}`);
          return false;
        })
        .javaScriptProxy({
          object: this.bridge,
          name: 'AndroidStorage',
          methodList: [
            'getItem',
            'setItem',
            'removeItem',
            'clear',
            'key',
            'length',
            'saveBackup',
            'saveFile'
          ],
          controller: this.controller
        })
        .width('100%')
        .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#f2f5f3')
  }
}
