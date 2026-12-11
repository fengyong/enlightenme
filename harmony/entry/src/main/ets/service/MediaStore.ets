import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CheckInMedia } from '../model/CheckInMedia';

export class MediaStore {
  static pathFor(media: CheckInMedia): string {
    return media.uri;
  }

  static exists(media: CheckInMedia): boolean {
    const path: string = MediaStore.pathFor(media);
    try {
      return fs.accessSync(path);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      return false;
    }
  }

  static delete(media: CheckInMedia): void {
    const path: string = MediaStore.pathFor(media);
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
    }
  }
}
