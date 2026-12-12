import { fileIo as fs } from '@kit.CoreFileKit';
import { CandleSession } from '../model/CandleSession';
import { abilityContext } from './AppContext';

/** 会话索引文件。 */
function sessionsPath(): string {
  const path: string = abilityContext().filesDir + '/candle_sessions.json';
  return path;
}

/** 写临时文件用（原子写：先写临时文件，再改名覆盖）。 */
function sessionsTempPath(): string {
  const path: string = abilityContext().filesDir + '/candle_sessions.json.tmp';
  return path;
}

/** 解析失败的索引文件的留存副本。 */
function sessionsBackupPath(): string {
  const path: string = abilityContext().filesDir + '/candle_sessions.corrupt.json';
  return path;
}

/**
 * 原子写会话索引。
 *
 * ⚠️ 不能直接 `openSync(TRUNC)` 再 `writeSync`：进程如果在「截断」和「写完」之间被杀掉，
 * 索引文件会留下一个空文件或半截 JSON，下次启动就再也读不出历史了。
 * 先写临时文件、再 `renameSync` 覆盖，中断时要么是旧文件、要么是新文件，不会出现半截。
 */
function writeSessions(sessions: CandleSession[]): void {
  const path: string = sessionsPath();
  const temp: string = sessionsTempPath();
  try {
    const file: fs.File = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    try {
      fs.writeSync(file.fd, JSON.stringify(sessions));
    } finally {
      fs.closeSync(file.fd);
    }
    fs.renameSync(temp, path);
  } catch (error) {
    console.error(`写会话索引失败：${(error as Error).message}`);
    try {
      if (fs.accessSync(temp)) {
        fs.unlinkSync(temp);
      }
    } catch (cleanError) {
      console.error(`清理临时索引文件失败：${(cleanError as Error).message}`);
    }
  }
}

export class SessionStore {
  sessions: CandleSession[] = [];
  /**
   * 上次 load() 是否读到了完整可用的历史。
   *
   * ⚠️ 这条标志是「清理孤儿录音」的安全闸，原因有两层：
   * 1. 解析失败时 sessions 会被兜底成空数组，这时候如果还按「没有会话引用的文件都是孤儿」
   *    去清理，就会把用户所有录音删光。
   * 2. 更隐蔽的一层：索引损坏后，下一次保存会用新列表覆盖旧索引，
   *    旧会话就从索引里消失了——如果之后再执行清理，那些录音会被当成孤儿删掉。
    *    所以解析失败时不仅要跳过清理，还要把坏文件留成副本，作为「曾经存在过会话」的证据。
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
        this.markLoadFailed(path);
        return;
      }
      list.sort((a: CandleSession, b: CandleSession): number => b.createdAt - a.createdAt);
      this.sessions = list;
    } catch (error) {
      console.error(`读取历史记录失败：${(error as Error).message}`);
      this.sessions = [];
      this.markLoadFailed(path);
    }
  }

  /**
   * 索引解析失败：把坏文件留成副本，不要删。
   *
   * 副本存在的意义是「证明这里曾经有会话」，
   * 有了它，清理孤儿录音就会保守起来，不会误删那些已经失去索引的录音。
   */
  private markLoadFailed(path: string): void {
    this.loadFailed = true;
    const backup: string = sessionsBackupPath();
    try {
      if (fs.accessSync(backup)) {
        fs.unlinkSync(backup);
      }
      fs.renameSync(path, backup);
      console.error(`会话索引已损坏，原文件保留为 ${backup}`);
    } catch (error) {
      console.error(`保留损坏的会话索引失败：${(error as Error).message}`);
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

  /**
   * 是否存在「曾经损坏过」的索引副本。
   *
   * 有副本 = 历史上丢过索引 = 现在手上的会话列表不一定完整，
   * 这时候**不能**按「没被引用就是孤儿」去删录音。
   */
  static hasQuarantinedIndex(): boolean {
    try {
      return fs.accessSync(sessionsBackupPath());
    } catch (error) {
      return false;
    }
  }
}
