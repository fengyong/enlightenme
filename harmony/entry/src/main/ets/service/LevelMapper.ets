/**
 * 音量映射器：把麦克风 RMS 映射成 0..1 的直观强度。
 *
 * 参数与 iOS 版 LevelMapper.swift 完全一致，改动会导致烛火手感变化。
 */
export class LevelMapper {
  /** 上升沿系数：声音变大时快速跟上去。 */
  attack: number = 0.55;
  /** 下降沿系数：声音变小时缓慢回落。 */
  release: number = 0.09;
  /** 增益：把很小的环境音量放大到可见范围。 */
  gain: number = 5.0;
  /** 底噪门限：低于这个值视为静音。 */
  floor: number = 0.02;

  private smoothed: number = 0;

  map(rawRMS: number): number {
    const boosted: number = Math.min(1, Math.max(0, (rawRMS - this.floor) * this.gain));
    const coefficient: number = boosted > this.smoothed ? this.attack : this.release;
    this.smoothed = this.smoothed + (boosted - this.smoothed) * coefficient;
    return this.smoothed;
  }

  reset(): void {
    this.smoothed = 0;
  }
}
