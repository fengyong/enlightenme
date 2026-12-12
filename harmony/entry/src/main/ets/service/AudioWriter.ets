import { fileIo as fs } from '@kit.CoreFileKit';

/**
 * 把 PCM 写成 WAV 文件（44 字节标准头 + 裸 PCM）。
 *
 * 与 iOS 版 AudioFileWriter.swift 的关键差别：iOS 直接写 AAC(m4a)，
 * 鸿蒙侧 AudioCapturer 只产出 PCM，没有轻量的「PCM→AAC」编码接口，
 * 因此这里写 WAV。WAV 是自描述格式，桌面与真机都能直接播放。
 *
 * 性能约束：write() 可能被音频线程调用，因此只做入队；
 * 真正的落盘由定时器批量完成，避免在音频回调里做同步写阻塞采集。
 */
export class AudioWriter {
  private fd: number = -1;
  private dataBytes: number = 0;
  private pending: ArrayBuffer[] = [];
  private flushTimer: number = -1;
  private sampleRate: number = 16000;

  /** 开始写一个新文件（会覆盖同名文件）。 */
  start(path: string, sampleRate: number): void {
    this.stop();
    this.sampleRate = sampleRate;
    this.dataBytes = 0;
    this.pending = [];
    try {
      const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      this.fd = file.fd;
      // 先写占位头，结束时再回写真实长度
      const header: ArrayBuffer = AudioWriter.buildWavHeader(0, sampleRate);
      fs.writeSync(this.fd, header);
    } catch (error) {
      console.error(`创建 WAV 文件失败：${(error as Error).message}`);
      // openSync 成功但写占位头失败时，文件描述符会泄漏，必须在这里关掉。
      if (this.fd >= 0) {
        try {
          fs.closeSync(this.fd);
        } catch (closeError) {
          console.error(`关闭 WAV 文件失败：${(closeError as Error).message}`);
        }
        this.fd = -1;
      }
    }
  }

  /**
   * 追加一段 PCM。可能在音频线程上被调用，只入队不落盘。
   */
  write(pcm: ArrayBuffer): void {
    if (this.fd < 0 || pcm.byteLength === 0) {
      return;
    }
    this.pending.push(pcm);
    if (this.flushTimer < 0) {
      this.flushTimer = setTimeout(() => {
        this.flushTimer = -1;
        this.flush();
      }, 50);
    }
  }

  /**
   * 结束写入：刷新剩余数据，回写真实长度的 WAV 头，关闭文件。
   * 返回写入的 PCM 字节数（0 表示没有录到内容）。
   */
  finish(): number {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
    this.flush();
    const bytes: number = this.dataBytes;
    if (this.fd >= 0) {
      this.rewriteHeader(bytes);
      try {
        fs.closeSync(this.fd);
      } catch (error) {
        console.error(`关闭 WAV 文件失败：${(error as Error).message}`);
      }
      this.fd = -1;
    }
    return bytes;
  }

  /**
   * 回写真实长度的 WAV 头。
   *
   * ⚠️ 必须先把文件指针归零再写：`writeSync` 的 `offset` 参数在不同实现里语义并不统一
   * （`WriteOptions` 的文档写的是「当前 filePointer + offset」，而 `writeSync` 自己的
   * 注释写的是「文件内的绝对位置」）。不归零就写，头会被追加到文件末尾，
   * 录出来的 WAV 长度字段是 0，通用播放器（Audacity / QuickTime / Windows 播放器）
   * 会认为音频长度为 0 而放不出声音。归零之后两种解释都落在文件开头。
   *
   * 实测：不归零时产出的文件头 RIFF 长度 = 36、data 长度 = 0，
   * 而实际 PCM 有 1.8MB——正是这个坑。
   */
  private rewriteHeader(bytes: number): void {
    const header: ArrayBuffer = AudioWriter.buildWavHeader(bytes, this.sampleRate);
    try {
      fs.lseek(this.fd, 0, fs.WhenceType.SEEK_SET);
      fs.writeSync(this.fd, header, { offset: 0, length: 44 });
    } catch (error) {
      console.error(`回写 WAV 头失败（带偏移）：${(error as Error).message}`);
      // 兜底：不带参数写，从当前指针（已归零）开始写。
      try {
        fs.lseek(this.fd, 0, fs.WhenceType.SEEK_SET);
        fs.writeSync(this.fd, header);
      } catch (fallbackError) {
        console.error(`回写 WAV 头失败（不带偏移）：${(fallbackError as Error).message}`);
        return;
      }
    }
    if (!this.verifyHeader(bytes)) {
      console.error('WAV 头回写后校验不通过，录音文件的长度字段可能不可用');
    }
  }

  /** 读回文件头，确认长度字段确实写对了。 */
  private verifyHeader(bytes: number): boolean {
    try {
      fs.lseek(this.fd, 0, fs.WhenceType.SEEK_SET);
      const probe: ArrayBuffer = new ArrayBuffer(44);
      const read: number = fs.readSync(this.fd, probe, { length: 44 });
      if (read < 44) {
        return false;
      }
      const view: DataView = new DataView(probe);
      const riffSize: number = view.getUint32(4, true);
      const dataSize: number = view.getUint32(40, true);
      return riffSize === 36 + bytes && dataSize === bytes;
    } catch (error) {
      console.error(`校验 WAV 头失败：${(error as Error).message}`);
      return false;
    }
  }

  /** 丢弃当前文件（不写头）。 */
  stop(): void {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
    this.pending = [];
    if (this.fd >= 0) {
      try {
        fs.closeSync(this.fd);
      } catch (error) {
        console.error(`关闭 WAV 文件失败：${(error as Error).message}`);
      }
      this.fd = -1;
    }
    this.dataBytes = 0;
  }

  /** 把队列里的 PCM 落盘。 */
  private flush(): void {
    if (this.fd < 0) {
      this.pending = [];
      return;
    }
    while (this.pending.length > 0) {
      const chunk: ArrayBuffer = this.pending.shift() as ArrayBuffer;
      try {
        fs.writeSync(this.fd, chunk);
        this.dataBytes = this.dataBytes + chunk.byteLength;
      } catch (error) {
        console.error(`写 PCM 失败：${(error as Error).message}`);
        this.pending = [];
        return;
      }
    }
  }

  /** 生成 44 字节 WAV 头（PCM / 单声道 / 16bit）。 */
  static buildWavHeader(dataBytes: number, sampleRate: number): ArrayBuffer {
    const header: ArrayBuffer = new ArrayBuffer(44);
    const view: DataView = new DataView(header);
    const writeString = (offset: number, text: string): void => {
      for (let i: number = 0; i < text.length; i++) {
        view.setUint8(offset + i, text.charCodeAt(i));
      }
    };
    writeString(0, 'RIFF');
    view.setUint32(4, 36 + dataBytes, true);
    writeString(8, 'WAVE');
    writeString(12, 'fmt ');
    view.setUint32(16, 16, true);
    view.setUint16(20, 1, true);            // PCM
    view.setUint16(22, 1, true);            // 单声道
    view.setUint32(24, sampleRate, true);
    view.setUint32(28, sampleRate * 2, true); // byte rate = 采样率 × 块大小
    view.setUint16(32, 2, true);            // block align
    view.setUint16(34, 16, true);           // bits per sample
    writeString(36, 'data');
    view.setUint32(40, dataBytes, true);
    return header;
  }
}
