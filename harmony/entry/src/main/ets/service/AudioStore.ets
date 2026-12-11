import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';

function abilityContext(): common.UIAbilityContext {
  const context: common.UIAbilityContext = AppStorage.get<common.UIAbilityContext>('context') as common.UIAbilityContext;
  return context;
}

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
