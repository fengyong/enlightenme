import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 首启隐私政策弹窗（自绘，不用系统 AlertDialog，样式可控、不会被系统折叠）。
 *
 * 由父组件控制显示时机：只有「尚未弹过」且「用户还没同意」时才展示。
 * 「不同意」不阻断使用——只是不允许申请权限，App 其余部分照常可用。
 */
@Component
export struct PrivacyGate {
  /** 用户点了「同意并继续」。 */
  onAgree: () => void = () => {};
  /** 用户点了「不同意」。 */
  onDisagree: () => void = () => {};

  private openPrivacyPolicy(): void {
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (!hostContext) {
        console.error('无法获取宿主上下文，跳过打开隐私政策');
        return;
      }
      const context: common.UIAbilityContext = hostContext as common.UIAbilityContext;
      const want: Want = {
        uri: 'https://fengyong.github.io/enlightenme/privacy-policy-harmony.html'
      };
      context.startAbility(want).catch((err: BusinessError) => {
        console.error(`打开隐私政策失败：${err.code} ${err.message}`);
      });
    } catch (error) {
      console.error(`打开隐私政策失败：${(error as Error).message}`);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 背景遮罩
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(0.92)

      Column({ space: 16 }) {
        Text('隐私政策')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')

        Column({ space: 10 }) {
          Text('本 App 完全离线运行：不联网、不注册、不上传任何数据。')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.85)')
            .lineHeight(22)
          Text('· 麦克风：感知环境音量以驱动烛火，并在燃烧期间录制原声，文件只保存在本机。')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.85)')
            .lineHeight(22)
          Text('· 加速度计：判断手机是否翻面朝下，翻面时自动暂停燃烧。')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.85)')
            .lineHeight(22)
          Text('· 相机：仅在你主动点击「打卡」时调起系统相机，拍摄结果保存在系统相册。')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.85)')
            .lineHeight(22)
          Text('· 本 App 不申请相机权限，也不会读取相册里的其它内容。')
            .fontSize(14)
            .fontColor('rgba(255,255,255,0.85)')
            .lineHeight(22)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Text('完整隐私政策')
          .fontSize(14)
          .fontColor('#FF9500')
          .onClick(() => {
            this.openPrivacyPolicy();
          })

        Column({ space: 10 }) {
          Button('同意并继续')
            .width('100%')
            .height(48)
            .fontSize(16)
            .fontColor('#000000')
            .backgroundColor('#FF9500')
            .onClick(() => {
              this.onAgree();
            })

          Button('不同意')
            .width('100%')
            .height(48)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .backgroundColor('rgba(255,255,255,0.12)')
            .onClick(() => {
              this.onDisagree();
            })
        }
        .width('100%')
      }
      .width('86%')
      .padding(24)
      .backgroundColor('#141414')
      .borderRadius(16)
    }
    .width('100%')
    .height('100%')
  }
}
