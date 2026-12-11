import { CheckInMedia } from '../model/CheckInMedia';

export class MediaStore {
  static pathFor(media: CheckInMedia): string {
    return media.uri;
  }

  static exists(media: CheckInMedia): boolean {
    // 系统相册 URI 的可用性由 UI 层（Image/Video 的 onError）判断，
    // 这里不要用 fs 探测，否则会把存在的媒体误判为不可用。
    return true;
  }

  static delete(media: CheckInMedia): void {
    // 打卡媒体存放在系统相册，属于用户资产。
    // 删除会话时只清掉记录里的引用，不删除用户相册中的文件。
  }
}
