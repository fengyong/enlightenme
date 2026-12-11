import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 隐私政策同意状态。
 *
 * 两个标记分开存，作用不同：
 * - privacyAccepted：用户是否点了「同意并继续」。只有 true 才允许申请任何权限。
 * - privacyAsked：   是否已经弹过一次隐私窗。
 *   两者分开是为了实现「点了不同意之后不再重复弹窗」，避免审核员看到循环弹窗直接驳回。
 */
const PREF_NAME: string = 'candle_prefs';
const KEY_ACCEPTED: string = 'privacyAccepted';
const KEY_ASKED: string = 'privacyAsked';

export class PrivacyStore {
  static async prefs(context: common.UIAbilityContext): Promise<preferences.Preferences> {
    try {
      return await preferences.getPreferences(context, { name: PREF_NAME });
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`获取 Preferences 失败：${err.code} ${err.message}`);
      throw new Error(`获取 Preferences 失败：${err.code} ${err.message}`);
    }
  }

  /** 是否已同意隐私政策。 */
  static async isAccepted(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const pref: preferences.Preferences = await PrivacyStore.prefs(context);
      const value: preferences.ValueType = await pref.get(KEY_ACCEPTED, false);
      return value === true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`读取隐私同意状态失败：${err.code} ${err.message}`);
      return false;
    }
  }

  /** 是否已经弹过隐私窗（用于避免重复弹窗）。 */
  static async hasAsked(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const pref: preferences.Preferences = await PrivacyStore.prefs(context);
      const value: preferences.ValueType = await pref.get(KEY_ASKED, false);
      return value === true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`读取隐私窗标记失败：${err.code} ${err.message}`);
      return false;
    }
  }

  /** 用户点了「同意并继续」。 */
  static async accept(context: common.UIAbilityContext): Promise<void> {
    try {
      const pref: preferences.Preferences = await PrivacyStore.prefs(context);
      await pref.put(KEY_ACCEPTED, true);
      await pref.put(KEY_ASKED, true);
      await pref.flush();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`保存隐私同意状态失败：${err.code} ${err.message}`);
    }
  }

  /** 用户点了「不同意」：记下已弹过，并显式把同意状态写成 false。 */
  static async decline(context: common.UIAbilityContext): Promise<void> {
    try {
      const pref: preferences.Preferences = await PrivacyStore.prefs(context);
      // 显式写 false，不依赖「键不存在」来表示未同意——
      // 万一有残留数据，也不会把「未同意」误判成「已同意」。
      await pref.put(KEY_ACCEPTED, false);
      await pref.put(KEY_ASKED, true);
      await pref.flush();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`保存隐私弹窗标记失败：${err.code} ${err.message}`);
    }
  }
}
