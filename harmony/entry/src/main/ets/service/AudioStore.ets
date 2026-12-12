import { fileIo as fs } from '@kit.CoreFileKit';
import { abilityContext } from './AppContext';

export class AudioStore {
  static directory(): string {
    const dir: string = abilityContext().filesDir + '/Recordings';
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir, true);
    }
    return dir;
  }

  static pathFor(name: string): string {
    const path: string = AudioStore.directory() + '/' + name;
    return path;
  }

  static exists(name: string): boolean {
    const path: string = AudioStore.pathFor(name);
    return fs.accessSync(path);
  }

  static delete(name: string): void {
    const path: string = AudioStore.pathFor(name);
    if (fs.accessSync(path)) {
      fs.unlinkSync(path);
    }
  }

  /**
   * 删除没有对应会话的孤儿录音文件，返回删除数量。
   *
   * 孤儿从哪来：录音中途退出进程、点亮失败后残留等。
   * 这些文件没有任何会话引用，用户在界面上也看不到，只能定期清掉，
   * 否则沙箱里的录音只增不减。
   *
   * ⚠️ 只能在「确定没有正在进行的录音」时调用（进程刚启动时最安全）。
   */
  static purgeOrphans(keep: string[]): number {
    const dir: string = AudioStore.directory();
    const names: string[] = fs.listFileSync(dir);
    let removed: number = 0;
    for (let i: number = 0; i < names.length; i++) {
      const name: string = names[i];
      if (!name.endsWith('.wav')) {
        continue;
      }
      if (keep.indexOf(name) >= 0) {
        continue;
      }
      try {
        fs.unlinkSync(AudioStore.pathFor(name));
        removed = removed + 1;
      } catch (error) {
        console.error(`删除孤儿录音失败：${name}`);
      }
    }
    return removed;
  }

  static totalSize(): number {
    const dir: string = AudioStore.directory();
    const names: string[] = fs.listFileSync(dir);
    let total: number = 0;
    for (let i: number = 0; i < names.length; i++) {
      const path: string = AudioStore.pathFor(names[i]);
      if (fs.accessSync(path)) {
        total = total + fs.statSync(path).size;
      }
    }
    return total;
  }
}
