import { fileIo as fs } from '@kit.CoreFileKit';
import { CandleSession } from '../model/CandleSession';
import { abilityContext } from './AppContext';

function sessionsPath(): string {
  const path: string = abilityContext().filesDir + '/candle_sessions.json';
  return path;
}

function writeSessions(sessions: CandleSession[]): void {
  const path: string = sessionsPath();
  const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
  fs.writeSync(file.fd, JSON.stringify(sessions));
  fs.closeSync(file.fd);
}

export class SessionStore {
  sessions: CandleSession[] = [];
  /**
   * 上次 load() 是否读到了完整可用的历史。
   *
   * ⚠️ 这条标志是「清理孤儿录音」的安全闸：文件存在但解析失败时，
   * sessions 会被兜底成空数组，这时候如果还按「没有会话引用的文件都是孤儿」
   * 去清理，就会把用户所有录音删光。解析失败时必须跳过清理。
   */
  loadFailed: boolean = false;

  load(): void {
    const path: string = sessionsPath();
    this.loadFailed = false;
    if (!fs.accessSync(path)) {
      this.sessions = [];
      return;
    }
    try {
      const text: string = fs.readTextSync(path);
      const list: CandleSession[] = JSON.parse(text) as CandleSession[];
      if (!Array.isArray(list)) {
        this.sessions = [];
        this.loadFailed = true;
        return;
      }
      list.sort((a: CandleSession, b: CandleSession): number => b.createdAt - a.createdAt);
      this.sessions = list;
    } catch (error) {
      console.error(`读取历史记录失败：${(error as Error).message}`);
      this.sessions = [];
      this.loadFailed = true;
    }
  }

  save(session: CandleSession): void {
    this.sessions.unshift(session);
    writeSessions(this.sessions);
  }

  update(session: CandleSession): void {
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === session.id) {
        this.sessions[i] = session;
        break;
      }
    }
    writeSessions(this.sessions);
  }

  delete(id: string): void {
    const remaining: CandleSession[] = [];
    for (let i: number = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id !== id) {
        remaining.push(this.sessions[i]);
      }
    }
    this.sessions = remaining;
    writeSessions(this.sessions);
  }

  /** 被会话引用着的录音文件名（用于清理孤儿录音）。 */
  referencedAudioNames(): string[] {
    const names: string[] = [];
    for (let i: number = 0; i < this.sessions.length; i++) {
      const name: string | undefined = this.sessions[i].audioFileName;
      if (name !== undefined && name.length > 0) {
        names.push(name);
      }
    }
    return names;
  }
}
