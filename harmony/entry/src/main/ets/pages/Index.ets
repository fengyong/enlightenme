import { common } from '@kit.AbilityKit';
import { PrivacyGate } from '../component/PrivacyGate';
import { PrivacyStore } from '../service/PrivacyStore';

/**
 * 首页。
 *
 * 当前是任务 03 的中间态：只接了隐私弹窗，主体界面在任务 09 重做。
 *
 * ⚠️ 上架红线：aboutToAppear 里只能「读状态」，绝不能申请权限。
 * 用户同意隐私政策之前不得弹出任何权限申请框，否则应用市场审核会直接驳回。
 */
@Entry
@Component
struct Index {
  @State private showPrivacyGate: boolean = false;

  aboutToAppear(): void {
    this.refreshPrivacyState();
  }

  /** 取宿主 UIAbility 上下文（getContext 已废弃，改用 UIContext）。 */
  private hostContext(): common.UIAbilityContext | undefined {
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      return undefined;
    }
    return hostContext as common.UIAbilityContext;
  }

  /** 读取隐私同意状态，决定是否展示隐私窗。 */
  private async refreshPrivacyState(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (!context) {
        return;
      }
      const accepted: boolean = await PrivacyStore.isAccepted(context);
      const asked: boolean = await PrivacyStore.hasAsked(context);
      // 只在「从未弹过」且「尚未同意」时弹一次，避免循环弹窗
      this.showPrivacyGate = !accepted && !asked;
    } catch (error) {
      console.error(`读取隐私状态失败：${(error as Error).message}`);
      this.showPrivacyGate = false;
    }
  }

  private async handleAgree(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (context) {
        await PrivacyStore.accept(context);
      }
    } catch (error) {
      console.error(`记录隐私同意失败：${(error as Error).message}`);
    }
    this.showPrivacyGate = false;
  }

  private async handleDisagree(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.hostContext();
      if (context) {
        await PrivacyStore.decline(context);
      }
    } catch (error) {
      console.error(`记录隐私弹窗标记失败：${(error as Error).message}`);
    }
    // 不同意也允许继续使用，只是后续不能申请麦克风
    this.showPrivacyGate = false;
  }

  build() {
    Stack() {
      Column() {
        Text('声波蜡烛')
          .fontSize(32)
          .fontColor('#FFFFFF')
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
      .justifyContent(FlexAlign.Center)

      if (this.showPrivacyGate) {
        PrivacyGate({
          onAgree: () => {
            this.handleAgree();
          },
          onDisagree: () => {
            this.handleDisagree();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
