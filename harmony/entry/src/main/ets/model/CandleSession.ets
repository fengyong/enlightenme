import { CheckInMedia } from './CheckInMedia';

export interface CandleSession {
  id: string;
  createdAt: number;
  duration: number;
  sampleRate: number;
  levels: number[];
  checkin?: CheckInMedia;
  audioFileName?: string;
  paletteID?: string;
}

export function createSessionId(): string {
  const digits: string[] = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f'];
  let id: string = '';
  for (let i: number = 0; i < 16; i++) {
    const index: number = Math.floor(Math.random() * digits.length);
    id = id + digits[index];
  }
  return id;
}
