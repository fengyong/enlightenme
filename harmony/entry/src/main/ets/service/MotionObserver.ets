import { sensor } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { abilityContext } from './AppContext';
import { PermissionUtil } from './PermissionUtil';
import { PrivacyStore } from './PrivacyStore';

/**
 * 监测手机是否翻面朝下（屏幕朝向桌面）。
 *
 * 与 iOS 版 MotionObserver.swift 的对应关系：
 * - iOS 取 CoreMotion 重力向量在设备坐标系 z 轴上的分量：屏幕朝上约 -1、屏幕朝下约 +1，
 *   判定阈值是 z > 0.85（判为朝下）/ z < 0.6（判回朝上），进出阈值不对称用于避免斜放、手抖时来回跳。
 * - 鸿蒙加速度计读的是「固有加速度」：屏幕朝上平放 z ≈ +9.8、屏幕朝下 z ≈ -9.8，
 *   符号方向与 iOS 相反，所以这里阈值取负值。
 *
 * 传感器不可用（模拟器无陀螺仪、设备异常）或用户拒绝权限时，
 * 一律降级为「不支持自动翻面」，其余功能照常：不抛异常、不崩溃、不反复申请权限。
 */
export class MotionObserver {
  /** 当前是否翻面朝下。 */
  isFaceDown: boolean = false;
  /** 状态变化时通知上层（只在真的变了的时候回调）。 */
  onFaceDownChanged?: (faceDown: boolean) => void;

  /** 判定为翻面朝下的 z 轴阈值（m/s²）。 */
  static readonly FACE_DOWN_Z: number = -6.5;
  /** 判定为翻回朝上的 z 轴阈值（m/s²）。 */
  static readonly FACE_UP_Z: number = -4.0;
  /** 采样间隔：100ms，与 iOS 的 deviceMotionUpdateInterval = 0.1 保持一致。 */
  static readonly INTERVAL_NS: number = 100000000;

  private subscribed: boolean = false;
  /** 本次会话是否已被用户拒绝过权限——拒绝后不再重复申请。 */
  private permissionDenied: boolean = false;

  /**
   * 开始订阅加速度计。
   * 返回是否成功订阅：权限被拒或传感器不可用时返回 false（降级，不抛异常）。
   */
  async start(): Promise<boolean> {
    if (this.subscribed) {
      return true;
    }
    if (this.permissionDenied) {
      return false;
    }
    // 上架红线：用户同意隐私政策之前不得申请任何权限，这里是加速度计那一道门。
    try {
      const accepted: boolean = await PrivacyStore.isAccepted(abilityContext());
      if (!accepted) {
        console.info('尚未同意隐私政策，不申请传感器权限');
        return false;
      }
    } catch (error) {
      console.error(`读取隐私同意状态失败：${(error as Error).message}`);
      return false;
    }
    try {
      const granted: boolean = await PermissionUtil.request(
        abilityContext(), ['ohos.permission.ACCELEROMETER']);
      if (!granted) {
        this.permissionDenied = true;
        console.info('未获得加速度计权限，自动翻面功能不可用');
        return false;
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`申请加速度计权限失败：${err.code} ${err.message}`);
      this.permissionDenied = true;
      return false;
    }

    try {
      // 先解绑一次，防止重复订阅导致回调多次触发。
      sensor.off(sensor.SensorId.ACCELEROMETER);
      const options: sensor.Options = {
        interval: MotionObserver.INTERVAL_NS
      };
      sensor.on(sensor.SensorId.ACCELEROMETER, (data: sensor.AccelerometerResponse) => {
        this.update(data.z);
      }, options);
      this.subscribed = true;
      return true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`订阅加速度计失败：${err.code} ${err.message}`);
      this.subscribed = false;
      return false;
    }
  }

  /** 停止订阅并复位状态。 */
  stop(): void {
    if (this.subscribed) {
      try {
        sensor.off(sensor.SensorId.ACCELEROMETER);
      } catch (error) {
        console.error(`解绑加速度计失败：${(error as Error).message}`);
      }
      this.subscribed = false;
    }
    this.isFaceDown = false;
  }

  /**
   * 迟滞判定：只有跨越阈值才改变状态，斜放/手抖时不会来回跳。
   * 传感器回调里只做算术，不做耗时操作、不直接改 UI。
   */
  private update(z: number): void {
    if (z < MotionObserver.FACE_DOWN_Z) {
      this.setFaceDown(true);
    } else if (z > MotionObserver.FACE_UP_Z) {
      this.setFaceDown(false);
    }
  }

  /** 状态真变了才通知上层。 */
  private setFaceDown(faceDown: boolean): void {
    if (this.isFaceDown === faceDown) {
      return;
    }
    this.isFaceDown = faceDown;
    if (this.onFaceDownChanged !== undefined) {
      this.onFaceDownChanged(faceDown);
    }
  }
}
