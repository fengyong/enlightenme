import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AudioStore } from '../service/AudioStore';
import { SessionStore } from '../service/SessionStore';
import { CandleViewModel } from '../viewmodel/CandleViewModel';

/** ViewModel 放在 AppStorage 里，与首页共用同一个实例。 */
const VM_KEY: string = 'candleVm';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    // 服务层通过 AppStorage 取沙箱路径（Preferences / filesDir），必须尽早写入。
    AppStorage.setOrCreate('context', this.context);
    this.cleanupOrphanRecordings();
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

  /** 回到前台：按当前燃烧状态重新设置屏幕常亮。 */
  onForeground(): void {
    const vm: CandleViewModel | undefined = AppStorage.get<CandleViewModel>(VM_KEY);
    if (vm !== undefined) {
      vm.applyIdleTimer();
    }
  }

  /** 切到后台：交还系统自动锁屏（与原版 didEnterBackground 的处理一致）。 */
  onBackground(): void {
    this.setKeepScreenOn(false);
  }

  /** 设置窗口常亮。 */
  private setKeepScreenOn(keepOn: boolean): void {
    window.getLastWindow(this.context).then((win: window.Window) => {
      win.setWindowKeepScreenOn(keepOn);
    }).catch((err: BusinessError) => {
      console.error(`设置屏幕常亮失败：${err.code} ${err.message}`);
    });
  }

  /**
   * 清理没有对应会话的孤儿录音。
   *
   * 只在进程刚启动时做：此时不可能有正在进行的录音，删的都是上次异常退出留下的残骸。
   *
   * ⚠️ 两种情况必须跳过：
   * 1. 索引文件解析失败（`loadFailed`）——此时的「空列表」不代表真的没有会话；
   * 2. 存在损坏索引的留存副本（`candle_sessions.corrupt.json`）——说明历史上丢过索引，
   *    现在的会话列表不一定完整，「没被引用」不等于「是孤儿」。
   *    这两种情况下宁可让沙箱里多留几个文件，也不能删掉用户的录音。
   */
  private cleanupOrphanRecordings(): void {
    try {
      if (SessionStore.hasQuarantinedIndex()) {
        console.info('存在损坏的会话索引副本，跳过孤儿录音清理');
        return;
      }
      const store: SessionStore = new SessionStore();
      store.load();
      if (store.loadFailed) {
        console.error('历史记录解析失败，跳过孤儿录音清理');
        return;
      }
      const removed: number = AudioStore.purgeOrphans(store.referencedAudioNames());
      if (removed > 0) {
        console.info(`清理了 ${removed} 个没有对应记录的录音文件`);
      }
    } catch (error) {
      console.error(`清理孤儿录音失败：${(error as Error).message}`);
    }
  }
}
