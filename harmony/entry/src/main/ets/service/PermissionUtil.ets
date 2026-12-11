import { abilityAccessCtrl, bundleManager, common, Permissions, PermissionRequestResult, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 权限申请与查询。
 *
 * 全部走运行时申请（user_grant），且必须先完成隐私政策同意（见 PrivacyStore）。
 * 用户拒绝时一律返回 false，不抛异常、不循环弹窗。
 *
 * 说明：AtManager.checkAccessToken 需要传 tokenId，而 tokenId 只能从
 * bundleManager 的 ApplicationInfo.accessTokenId 取；查询「本应用是否已授权」
 * 用它代价偏高，因此 check() 单独取一次包信息并缓存 tokenId。
 */
export class PermissionUtil {
  /** 本应用的 tokenId，取一次就够。 */
  private static tokenId: number = -1;

  /** 查询权限是否已授予（不会弹窗）。 */
  static async check(context: common.UIAbilityContext, permission: string): Promise<boolean> {
    try {
      const tokenId: number = PermissionUtil.selfTokenId(context);
      if (tokenId <= 0) {
        return false;
      }
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const status: abilityAccessCtrl.GrantStatus =
        await atManager.checkAccessToken(tokenId, permission as Permissions);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      console.error(`检查权限 ${permission} 失败：${(error as Error).message}`);
      return false;
    }
  }

  /**
   * 申请一组权限。
   * 一次只申请一个权限：系统同一时间只允许一个授权弹窗，多个一起申请会被拒绝。
   * 已授权时系统直接返回授权结果，不会再弹窗。
   * 返回是否全部授予。
   */
  static async request(context: common.UIAbilityContext, permissions: string[]): Promise<boolean> {
    for (let i: number = 0; i < permissions.length; i++) {
      const permission: string = permissions[i];
      try {
        const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
        const result: PermissionRequestResult =
          await atManager.requestPermissionsFromUser(context, [permission as Permissions]);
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

  /** 取本应用的 accessTokenId（缓存）。 */
  private static selfTokenId(context: common.UIAbilityContext): number {
    if (PermissionUtil.tokenId > 0) {
      return PermissionUtil.tokenId;
    }
    const bundleInfo: bundleManager.BundleInfo = bundleManager.getBundleInfoSync(
      context.abilityInfo.bundleName, bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
    const appInfo: bundleManager.ApplicationInfo = bundleInfo.appInfo;
    PermissionUtil.tokenId = appInfo.accessTokenId;
    return PermissionUtil.tokenId;
  }
}
