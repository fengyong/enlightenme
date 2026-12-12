import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { camera, cameraPicker } from '@kit.CameraKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CheckInMedia } from '../model/CheckInMedia';
import { CandleViewModel } from '../viewmodel/CandleViewModel';

const VM_KEY: string = 'candleVm';

/** 系统相机迟迟不接管界面时给出提示的等待时长（毫秒）。 */
const PICKER_HINT_MS: number = 8000;

/**
 * 打卡页：为这一刻留念。
 *
 * 拍照/录像一律走系统相机 `cameraPicker`——由系统应用代拍，
 * 因此本 App **不需要**申请 ohos.permission.CAMERA。
 *
 * 任何异常（设备无相机、用户取消、系统相机起不来）都必须优雅降级：
 * 取消就静默返回，其它情况给一句提示，绝不崩溃。
 */
@Entry
@Component
struct CheckIn {
  @State private previewUri: string = '';
  @State private previewKind: 'photo' | 'video' = 'photo';
  @State private hasPreview: boolean = false;
  /** 本页是否还在前台：系统相机盖上来时为 false，避免误弹「相机启动慢」。 */
  @State private isPageVisible: boolean = true;

  onPageShow(): void {
    this.isPageVisible = true;
  }

  onPageHide(): void {
    this.isPageVisible = false;
  }

  /**
   * 系统返回键 / 返回手势：按「跳过」处理。
   *
   * ⚠️ 打卡页只有「跳过」和「保存打卡」两个出口。用返回键直接退出的话，
   * 跳过/保存都不会执行，ViewModel 里的 showCheckIn 永远不复位，
   * 屏幕常亮就一直开着（耗电）。
   */
  onBackPress(): boolean {
    this.skip();
    return true;
  }

  /** 取共享的 ViewModel；取不到就临时建一个。 */
  private viewModel(): CandleViewModel {
    const vm: CandleViewModel | undefined = AppStorage.get<CandleViewModel>(VM_KEY);
    if (vm !== undefined) {
      return vm;
    }
    return new CandleViewModel();
  }

  private skip(): void {
    this.viewModel().skipCheckin();
    router.back();
  }

  private save(): void {
    const media: CheckInMedia = {
      kind: this.previewKind,
      uri: this.previewUri
    };
    this.viewModel().attachCheckin(media);
    router.back();
  }

  private retake(): void {
    this.previewUri = '';
    this.hasPreview = false;
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      console.error(`提示失败：${(error as Error).message}`);
    }
  }

  /** 用户主动取消系统相机：静默返回，不打扰用户。 */
  private isUserCancel(err: BusinessError): boolean {
    const message: string = (err.message ? err.message : '').toLowerCase();
    return err.code === 13900042 || message.indexOf('cancel') >= 0;
  }

  /** 调起系统相机。 */
  private async openPicker(mediaType: cameraPicker.PickerMediaType): Promise<void> {
    let context: common.UIAbilityContext | undefined = undefined;
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (!hostContext) {
        this.toast('无法获取宿主上下文');
        return;
      }
      context = hostContext as common.UIAbilityContext;
    } catch (error) {
      console.error(`获取宿主上下文失败：${(error as Error).message}`);
      this.toast('无法获取宿主上下文');
      return;
    }

    const profile: cameraPicker.PickerProfile = {
      cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
    };
    // 有些设备（尤其是没有相机应用的模拟器镜像）调起系统相机会一直没反应。
    // 这里只给提示、**不**打断已经开始的调用——否则用户认真拍照久了会被强行取消。
    const hint: number = setTimeout(() => {
      // 只在本页仍在前台时提示：系统相机已经盖上来说明它启动正常。
      if (this.isPageVisible) {
        this.toast('系统相机启动较慢；若长时间无响应，可返回后重试');
      }
    }, PICKER_HINT_MS);
    try {
      const result: cameraPicker.PickerResult =
        await cameraPicker.pick(context, [mediaType], profile);
      clearTimeout(hint);
      if (result.resultCode !== 0 || !result.resultUri) {
        // 用户取消或系统相机没有返回结果：静默回到未拍摄状态。
        return;
      }
      this.previewUri = result.resultUri;
      this.previewKind = mediaType === cameraPicker.PickerMediaType.VIDEO ? 'video' : 'photo';
      this.hasPreview = true;
    } catch (error) {
      clearTimeout(hint);
      const err: BusinessError = error as BusinessError;
      console.error(`调用系统相机失败：${err.code} ${err.message}`);
      if (!this.isUserCancel(err)) {
        this.toast('当前设备不支持相机');
      }
    }
  }

  build() {
    Column() {
      if (this.hasPreview) {
        // 预览区
        Column({ space: 18 }) {
          if (this.previewKind === 'video') {
            Video({ src: this.previewUri })
              .width('100%')
              .height(380)
              .objectFit(ImageFit.Contain)
              .borderRadius(16)
              .backgroundColor('#000000')
          } else {
            Image(this.previewUri)
              .width('100%')
              .height(380)
              .objectFit(ImageFit.Contain)
              .borderRadius(16)
              .backgroundColor('#000000')
          }
          Button('重拍')
            .fontSize(15)
            .fontColor('#FF9500')
            .backgroundColor('rgba(255,149,0,0.16)')
            .borderRadius(22)
            .padding({ left: 28, right: 28, top: 10, bottom: 10 })
            .onClick(() => {
              this.retake();
            })
        }
        .padding({ left: 30, right: 30 })
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        // 未拍摄
        Column({ space: 10 }) {
          Text('📷')
            .fontSize(46)
          Text('为这一刻留念')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
          Text('拍张照片或录段视频，记录本次烛光')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.75)')
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)

        Column({ space: 12 }) {
          Button('拍照')
            .width('100%')
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9500')
            .backgroundColor('rgba(255,149,0,0.16)')
            .borderRadius(26)
            .onClick(() => {
              this.openPicker(cameraPicker.PickerMediaType.PHOTO);
            })
          Button('录视频')
            .width('100%')
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9500')
            .backgroundColor('rgba(255,149,0,0.16)')
            .borderRadius(26)
            .onClick(() => {
              this.openPicker(cameraPicker.PickerMediaType.VIDEO);
            })
          Button('跳过')
            .width('100%')
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .backgroundColor('rgba(255,255,255,0.12)')
            .borderRadius(26)
            .onClick(() => {
              this.skip();
            })
        }
        .padding({ left: 48, right: 48, bottom: 24 })
      }

      if (this.hasPreview) {
        Button('保存打卡')
          .width('100%')
          .height(50)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .backgroundColor('#FF9500')
          .borderRadius(26)
          .margin({ left: 20, right: 20, bottom: 24 })
          .onClick(() => {
            this.save();
          })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
