import { abilityAccessCtrl, common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 权限申请与查询。
 *
 * 全部走运行时申请（user_grant），且必须先完成隐私政策同意（见 PrivacyStore）。
 * 用户拒绝时一律返回 false，不抛异常、不循环弹窗。
 */
export class PermissionUtil {
  /** 查询权限是否已授予。 */
  static async check(context: common.UIAbilityContext, permission: string): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const status: number = await atManager.checkAccessToken(permission);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`检查权限 ${permission} 失败：${err.code} ${err.message}`);
      return false;
    }
  }

  /**
   * 申请一组权限。
   * 一次只申请一个权限：系统同一时间只允许一个授权弹窗，多个一起申请会被拒绝。
   * 返回是否全部授予。
   */
  static async request(context: common.UIAbilityContext, permissions: string[]): Promise<boolean> {
    for (let i: number = 0; i < permissions.length; i++) {
      const permission: string = permissions[i];
      if (await PermissionUtil.check(context, permission)) {
        continue;
      }
      try {
        const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
        const result: abilityAccessCtrl.PermissionRequestResult =
          await atManager.requestPermissionsFromUser(context, [permission]);
        const authResults: number[] = result.authResults;
        if (authResults.length === 0 ||
          authResults[0] !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          return false;
        }
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        console.error(`申请权限 ${permission} 失败：${err.code} ${err.message}`);
        return false;
      }
    }
    return true;
  }

  /** 跳转系统设置页，让用户手动开启权限。 */
  static async openAppSettings(context: common.UIAbilityContext): Promise<void> {
    try {
      const want: Want = {
        action: 'action.system.settings'
      };
      await context.startAbility(want);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`打开系统设置失败：${err.code} ${err.message}`);
    }
  }
}
