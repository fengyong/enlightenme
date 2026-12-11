import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    // 服务层通过 AppStorage 取沙箱路径（Preferences / filesDir），必须尽早写入。
    AppStorage.setOrCreate('context', this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        console.error(`加载首页失败：${err.code} ${err.message}`);
      }
    });
    window.getLastWindow(this.context).then((win: window.Window) => {
      const barStyle: window.SystemBarProperties = {
        statusBarColor: '#000000',
        statusBarContentColor: '#FFFFFF'
      };
      win.setWindowSystemBarProperties(barStyle);
    }).catch((err: BusinessError) => {
      console.error(`设置状态栏失败：${err.code} ${err.message}`);
    });
  }
}
