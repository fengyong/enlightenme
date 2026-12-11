import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

interface SystemBarStyle {
  statusBarColor: string;
  statusBarContentColor: string;
}

export default class EntryAbility extends UIAbility {
  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    windowStage.loadContent('pages/Index');
    const win = await window.getLastWindow(this.context);
    const barStyle: SystemBarStyle = {
      statusBarColor: '#000000',
      statusBarContentColor: '#FFFFFF'
    };
    win.setWindowSystemBarProperties(barStyle);
  }
}
