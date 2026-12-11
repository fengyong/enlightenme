import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { CandleSession } from '../model/CandleSession';

function abilityContext(): common.UIAbilityContext {
  const context: common.UIAbilityContext = AppStorage.get<common.UIAbilityContext>('context') as common.UIAbilityContext;
  return context;
}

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

  load(): void {
    const path: string = sessionsPath();
    if (!fs.accessSync(path)) {
      this.sessions = [];
      return;
    }
    try {
      const text: string = fs.readTextSync(path);
      const parsed: Object = JSON.parse(text) as Object;
      if (!Array.isArray(parsed)) {
        this.sessions = [];
        return;
      }
      const list: CandleSession[] = parsed as CandleSession[];
      list.sort((a: CandleSession, b: CandleSession): number => b.createdAt - a.createdAt);
      this.sessions = list;
    } catch (error) {
      this.sessions = [];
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
}
