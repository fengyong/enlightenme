import { router } from '@kit.ArkUI';

/** 路由参数：媒体 uri 与类型。 */
interface DetailParams {
  uri: string;
  kind: 'photo' | 'video';
}

/**
 * 全屏查看打卡留念。
 *
 * 媒体 URI 指向系统相册里的真实文件：用户手动删掉相册照片后 URI 会失效，
 * 因此必须有失效兜底文案，不能白屏。
 */
@Entry
@Component
struct CheckInDetail {
  @State private uri: string = '';
  @State private kind: 'photo' | 'video' = 'photo';
  @State private unavailable: boolean = false;

  aboutToAppear(): void {
    try {
      const params: DetailParams = router.getParams() as DetailParams;
      if (params !== undefined && params !== null && params.uri) {
        this.uri = params.uri;
        this.kind = params.kind;
      } else {
        this.unavailable = true;
      }
    } catch (error) {
      console.error(`读取打卡参数失败：${(error as Error).message}`);
      this.unavailable = true;
    }
  }

  private close(): void {
    router.back();
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        if (this.unavailable) {
          Text('打卡媒体已不可用')
            .fontSize(15)
            .fontColor('rgba(255,255,255,0.85)')
        } else if (this.kind === 'video') {
          Video({ src: this.uri })
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .onError(() => {
              this.unavailable = true;
            })
        } else {
          Image(this.uri)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .onError(() => {
              this.unavailable = true;
            })
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#000000')

      Button('完成')
        .fontSize(15)
        .fontColor('#000000')
        .backgroundColor('#FF9500')
        .borderRadius(18)
        .padding({ left: 20, right: 20, top: 8, bottom: 8 })
        .margin({ top: 16, right: 16 })
        .onClick(() => {
          this.close();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
