# 鸿蒙 API 速查（已核实，2026-12）

> **这是给执行模型的事实来源**：照抄这里的写法，不要臆造 API 名。
> 若某段代码在真机上报错，先查 SDK 的 `.d.ts` 类型定义（`$DEVECO_SDK/ets/api/@ohos.*.d.ts`），**不要凭印象改 API 名**。

## 0. 导入速查

```ts
import { abilityAccessCtrl, common, Want } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { cameraPicker } from '@kit.MediaKit';
import { camera } from '@kit.MediaKit';
import { sensor } from '@kit.SensorServiceKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';
import { router, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
```

> 老写法（`@ohos.multimedia.audio` 等）也能编译，但统一用 `@kit.*`。
> `@ohos.multimedia.cameraPicker` 的 Picker 用法见第 5 节。

## 1. 权限申请（`@kit.AbilityKit`）

```ts
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;

// 查询
const res = await atManager.checkAccessToken('ohos.permission.MICROPHONE');
const granted: boolean = res === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;

// 申请（必须一次只弹一个窗口）
try {
  const result = await atManager.requestPermissionsFromUser(context, ['ohos.permission.MICROPHONE']);
  const ok = result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
} catch (err) {
  const e = err as BusinessError;
  // 201: 权限未授予；用户拒绝后再次申请会直接返回拒绝，不会再弹窗
}
```

跳系统设置：

```ts
import { common, Want } from '@kit.AbilityKit';
const want: Want = { bundleName: 'com.ohos.scenemanager', abilityName: 'com.ohos.scenemanager.userpicker' };
// 更稳的方式：
const ctx = getContext(this) as common.UIAbilityContext;
ctx.startAbility({ action: 'action.system.settings' }).catch(() => {});
```

## 2. 麦克风采集 + 实时电平（`@kit.AudioKit`）

```ts
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';

const streamInfo: audio.AudioStreamInfo = {
  channels: audio.AudioChannel.CHANNEL_1,
  samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
  sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
  encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
};
const capturerInfo: audio.AudioCapturerInfo = {
  usage: audio.StreamUsage.STREAM_USAGE_VOICE_COMMUNICATION,
  sourceType: audio.SourceType.SOURCE_TYPE_VOICE_COMMUNICATION,
  rendererFlags: 0,
};
const options: audio.AudioCapturerOptions = {
  streamInfo: streamInfo,
  capturerInfo: capturerInfo,
};

const capturer: audio.AudioCapturer = await audio.createAudioCapturer(options);

capturer.on('readData', (buffer: ArrayBuffer) => {
  // buffer 是 S16LE 单声道 PCM，byteLength 为偶数
  const view = new Int16Array(buffer);
  let sum: number = 0;
  for (let i = 0; i < view.length; i++) {
    const s: number = view[i] / 32768;
    sum += s * s;
  }
  const rms: number = Math.sqrt(sum / Math.max(1, view.length));
  // → 交给 LevelMapper.map(rms)
});

// 开始 / 停止 / 释放
await capturer.start();
await capturer.stop();
capturer.off('readData');
await capturer.release();
```

**坑**

- 同一时刻系统只能有一个录音线程；`AudioCapturer` 与 `AVRecorder` 不要同时开。
- `readData` 回调在音频线程上触发，**回调里不要做耗时操作**（写文件请丢给异步任务或自己做缓冲）。
- `SAMPLE_FORMAT_S16LE` 的取值范围是 `-32768..32767`，除以 `32768` 归一化。

## 3. 写 WAV 文件（`@kit.CoreFileKit`）

```ts
import { fileIo as fs } from '@kit.CoreFileKit';

// 写：fd 用完必须 close
const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
// fs.writeSync(file.fd, arrayBuffer);              // 追加
// 回写文件头见下面的「⚠️ 回写文件头必须先归零」
fs.closeSync(file);
```

### ⚠️ 回写文件头必须先 `lseek` 归零

`WriteOptions.offset` 的语义在 SDK 里**两处文档自相矛盾**：

| 出处 | 措辞 |
|---|---|
| `WriteOptions.offset` 字段注释（`@ohos.file.fs.d.ts:5741`） | Start position of the file to write (**current filePointer plus offset**) |
| `writeSync()` 自己的 `@param` 注释（`@ohos.file.fs.d.ts:3624`） | **offset**: start position to write the data **in the file**, in bytes |

写 PCM 时文件指针已经被推到文件末尾，两种解释都落不到文件开头：
按前者会追加到文件尾，按后者……实测也没写进去（`writeSync` 抛异常被 catch 吞掉）。

**实测（模拟器，HarmonyOS 7.0.0）**：只写 `fs.writeSync(fd, header, { offset: 0, length: 44 })`，
产出的文件 `RIFF` 长度 = 36、`data` 长度 = 0，而实际 PCM 有 1.8 MB ——
标准读取器（`afinfo`）读出来是 `estimated duration: 0.000000 sec / audio bytes: 0`，**放不出声音**。

**正确写法**：先 `fs.lseek(fd, 0, fs.WhenceType.SEEK_SET)` 把文件指针归零，再带 `offset: 0` 写。
**归零之后「绝对位置」和「filePointer + offset」两种解释都落在 0**，不依赖任何一版文档的措辞。

```ts
fs.lseek(fd, 0, fs.WhenceType.SEEK_SET);          // 归零
fs.writeSync(fd, header, { offset: 0, length: 44 });
// 建议再回读 44 字节校验一下长度字段
```

> `fs` 模块**没有** `lseekSync`，`fs.lseek(fd, offset, whence?)` 是同步的，返回新位置（`@since 11`）。

44 字节 WAV 头（PCM / 单声道 / 16bit / 16000Hz）：

```ts
function buildWavHeader(dataBytes: number, sampleRate: number): ArrayBuffer {
  const header = new ArrayBuffer(44);
  const view = new DataView(header);
  const writeStr = (offset: number, s: string): void => {
    for (let i = 0; i < s.length; i++) { view.setUint8(offset + i, s.charCodeAt(i)); }
  };
  writeStr(0, 'RIFF');
  view.setUint32(4, 36 + dataBytes, true);
  writeStr(8, 'WAVE');
  writeStr(12, 'fmt ');
  view.setUint32(16, 16, true);      // fmt chunk size
  view.setUint16(20, 1, true);       // PCM
  view.setUint16(22, 1, true);       // 单声道
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true);  // byte rate
  view.setUint16(32, 2, true);       // block align
  view.setUint16(34, 16, true);      // bits per sample
  writeStr(36, 'data');
  view.setUint32(40, dataBytes, true);
  return header;
}
```

流程：开始时写 44 字节占位头 → 持续写 PCM → 结束时 **`lseek` 归零后**回写真实长度 → 回读校验。

**如果回写失败**，允许退化为存 `.pcm` 裸文件并用 `AudioRenderer` RAW 模式播放（见第 6 节）——但必须在交付说明里写明走了哪条路。

## 4. 传感器：判断手机是否翻面朝下（`@kit.SensorServiceKit`）

```ts
import { sensor } from '@kit.SensorServiceKit';

sensor.on(sensor.SensorId.ACCELEROMETER, (data: sensor.AccelerometerResponse) => {
  // data.x / data.y / data.z 单位 m/s²
  // 屏幕朝上平放：z ≈ +9.8；屏幕朝下：z ≈ -9.8
});
sensor.off(sensor.SensorId.ACCELEROMETER);
```

判定阈值（带迟滞，避免临界抖动）：

| 状态 | 条件 |
|---|---|
| 判定为翻面朝下 | `z < -6.5` |
| 判定为翻回朝上 | `z > -4.0` |

**必须真机标定**：在桌面静止 10 秒打印 `z` 值确认符号方向。若真机读到的是相反方向，只需把两个阈值取反，不要改判定逻辑。

- 需要 `ohos.permission.ACCELEROMETER`（user_grant），运行时申请；用户拒绝时**降级为「不支持自动翻面」**，其余功能照常。
- 订阅频率用 `sensor.on` 默认值即可；每次 `start()` 前先 `off()` 一次，避免重复订阅。
- 必须在 `aboutToDisappear` 和停止燃烧时 `off()`。

## 5. 相机打卡（`@ohos.multimedia.cameraPicker`）

```ts
import { cameraPicker } from '@ohos.multimedia.cameraPicker';
import { camera } from '@ohos.multimedia.camera';
import { common } from '@kit.AbilityKit';

const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
const profile: cameraPicker.PickerProfile = {
  cameraPosition: camera.CameraPosition.CAMERA_BACK,
  mediaType: cameraPicker.CameraMediaType.PHOTO,   // VIDEO = 录像
};
const picker = new cameraPicker.Picker();
picker.pick(context, profile, (err: BusinessError, result: cameraPicker.PickerResult) => {
  if (err) {
    // 用户取消 / 系统相机不可用
    return;
  }
  const uri: string = result.resultUri;   // 形如 file://media/Photo/...
});
```

**关键点**

- 走系统相机 **不需要申请 CAMERA 权限**，这是本项目少一条敏感权限的关键优势。
- `mediaType: VIDEO` 用于录像；部分设备/模拟器不支持录像（模拟器基本不可用），必须真机验证。
- 返回的 `uri` 指向系统相册里的文件，长期有效；直接存进会话 JSON 即可（`CheckInMedia.uri`）。
- 兜底：`picker.isSupported()`（API 12+）可先判断当前设备是否支持，不支持时给出提示而不是崩溃。

## 6. 录音回放（`@kit.MediaKit` 的 AVPlayer）

> ⚠️ **本节原先写的 `audio.createAudioPlayer` 在本机 API 26 SDK 里根本不存在**——
> `@kit.AudioKit` 的 audio 模块只有 `createAudioCapturer` / `createAudioRenderer` /
> `createAudioLoopback` 三个工厂函数，没有播放器。文件播放要走 **`media.AVPlayer`**。

主路径（文件播放，支持变速）：

```ts
import { fileIo as fs } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';

const player: media.AVPlayer = await media.createAVPlayer();
// url 只能在 idle 状态设置；本地文件用 fd:// 协议，不需要网络权限。
const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
player.url = 'fd://' + file.fd;
await player.prepare();               // → 'prepared'
player.setVolume(0.5);                // 0.00~1.00
player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_2_00_X);
player.seek(1000);                    // 毫秒；只在 prepared/playing/paused/completed 可用
await player.play();
await player.pause();
await player.release();               // 释放后务必 closeSync(file.fd)
```

- 支持的音频格式：M4A / AAC / MP3 / OGG / **WAV** / FLAC / AMR / APE（本项目录的就是 WAV）。
- `seek(timeMs, mode?)` 与 `setSpeed(...)` 返回 `void`，不是 Promise；`mode` 只在视频播放时传。
- `PlaybackSpeed` 是**离散枚举**，最大只有 `SPEED_FORWARD_3_00_X`（3×）。
  `setPlaybackRate(rate: number)` 能到 8×，但它是 **API 20 才有的接口**，
  本工程 `compatibleSdkVersion = 5.0.0(12)`，**不能用**。
- 状态机：`idle →（设 url）→ initialized →（prepare）→ prepared →（play）→ playing`。
  `stop()` 之后要 `reset()` 重新 `prepare()` 才能再播；本工程用「暂停 + seek(0)」实现「停止」，
  保持 `paused` 状态，随时可播。

兜底路径（裸 PCM 流式播放，速度不支持）：

```ts
const rendererInfo: audio.AudioRendererInfo = {
  usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
  rendererFlags: 0,
};
const options: audio.AudioRendererOptions = {
  streamInfo: {
    samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
    channels: audio.AudioChannel.CHANNEL_1,
    sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
    encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
  },
  rendererInfo: rendererInfo,
};
const renderer = await audio.createAudioRenderer(options);
renderer.on('writeData', (buffer: ArrayBuffer) => { /* 读文件写进去 */ });
await renderer.start();
```

> 倍率 10× 时：引擎最高只到 3×（iOS 侧 AVAudioPlayerNode 最高 4×），超出部分原声会慢于画面进度
> ——这与 iOS 版行为一致，属预期，**不需要修**。
> 另注：本 SDK 的 `fs` 模块**没有** `lseekSync`，`fs.lseek(fd, offset, whence)` 是同步的，返回新位置。

## 7. 本地存储

```ts
import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';

// Preferences
const pref = await preferences.getPreferences(context, { name: 'candle_prefs' });
await pref.put('burnDurationMinutes', 30);
await pref.flush();
const v = await pref.get('burnDurationMinutes', 30);

// 文件
const dir = context.filesDir;
const text = fs.readTextSync(path);       // 读文本
fs.writeTextSync(path, text);            // 写文本（不存在会自动创建）
fs.mkdirSync(dir + '/Recordings');       // 目录
fs.fileExistsSync(path);
fs.unlinkSync(path);
fs.statSync(path).size;
```

- 会话 JSON 存 `context.filesDir + '/candle_sessions.json'`。
- 录音存 `context.filesDir + '/Recordings/<sessionId>.wav'`。
- 打卡媒体**不复制**，直接存 CameraPicker 的 `uri`。

## 8. Canvas 2D 渲染（烛火）

```ts
@Component
struct CandleCanvas {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private width: number = 0;
  private height: number = 0;
  private timerId: number = -1;

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        this.width = Number(area.width);
        this.height = Number(area.height);
      })
      .onReady(() => { this.startLoop(); })
  }

  aboutToDisappear(): void { this.stopLoop(); }
}
```

绘制要点：

```ts
// 线性渐变
const g = this.ctx.createLinearGradient(x0, y0, x1, y1);
g.addColorStop(0, '#ff9800');
g.addColorStop(1, 'rgba(0,0,0,0)');
this.ctx.fillStyle = g;
this.ctx.fill(path);

// 径向渐变（椭圆要用「先压扁坐标系」的办法）
this.ctx.save();
this.ctx.translate(cx, cy);
this.ctx.scale(1, ry / rx);
const rg = this.ctx.createRadialGradient(0, 0, 0, 0, 0, rx);
rg.addColorStop(0, 'rgba(255,180,90,0.9)');
rg.addColorStop(1, 'rgba(255,180,90,0)');
this.ctx.fillStyle = rg;
this.ctx.beginPath();
this.ctx.arc(0, 0, rx, 0, Math.PI * 2);
this.ctx.fill();
this.ctx.restore();

// 加色混合（对应 iOS 的 .plusLighter）
this.ctx.globalCompositeOperation = 'lighter';
// ... 绘制 ...
this.ctx.globalCompositeOperation = 'source-over';

// 透明度
this.ctx.globalAlpha = 0.5;

// 变换（蜡烛倒下时绕底部旋转）
this.ctx.save();
this.ctx.translate(cx, baseY);
this.ctx.rotate(angle);
this.ctx.translate(-cx, -baseY);
// ... 绘制 ...
this.ctx.restore();
```

**坑**

- `Path2D` **不支持** SVG 字符串构造，只能用 `moveTo/lineTo/quadraticCurveTo/bezierCurveTo/arc/closePath`。
- `globalCompositeOperation = 'lighter'` 在部分设备上支持有限；不支持时画面只是少了辉光，不会崩。
- 每帧必须先 `this.ctx.clearRect(0, 0, w, h)` 再整幅重绘。
- 动画循环用 `setInterval(..., 33)`（约 30fps），在 `aboutToDisappear` 里 `clearInterval`。
- 颜色用 CSS 字符串：`'#RRGGBB'`、`'rgba(r,g,b,a)'`（a 取 0..1）。

## 9. 页面与窗口

```ts
import { router, window } from '@kit.ArkUI';

// 跳页
router.pushUrl({ url: 'pages/BurnSettings' });
router.back();

// 常亮
const win = await window.getLastWindow(getContext(this));
win.setWindowKeepScreenOn(true);   // 熄灭时设回 false
```

- 深色背景：页面根节点 `.backgroundColor('#000000')`；状态栏用 `window.getLastWindow().setWindowSystemBarProperties({ statusBarColor: '#000000', statusBarContentColor: '#FFFFFF' })`。
- 底部导航条适配：**不要**给页面根节点加 `.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])`；需要沉浸式背景时只扩展顶部。

## 10. Preferences 存隐私同意

```ts
const pref = await preferences.getPreferences(context, { name: 'candle_prefs' });
const accepted = await pref.get('privacyAccepted', false);
await pref.put('privacyAccepted', true);
await pref.flush();
```

## 11. 编译与运行命令

```bash
# 在 harmony/ 目录下编译 HAP（需先把 DevEco 的 hvigor 加入 PATH，或用 DevEco GUI）
./hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon

# 安装到真机
hdc list targets
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap

# 启动
hdc shell aa start -a EntryAbility -b com.ord.enlightenme

# 看日志
hdc shell hilog -x | grep -i candle

# 授权/撤销权限（调试用）
hdc shell aa grant com.ord.enlightenme ohos.permission.MICROPHONE
hdc shell aa revoke com.ord.enlightenme ohos.permission.MICROPHONE
```

## 12. 模拟器与真机的能力差异

| 能力 | 模拟器 | 云调试真机 |
|---|---|---|
| UI / Canvas / 存储 / 权限流程 | ✅ | ✅ |
| 麦克风采集与电平 | ✅ 虚拟麦克风（透传电脑麦克风） | ✅ |
| 加速度计 / 翻面 | ✅ 虚拟传感器面板可注入 | ✅ |
| 相机拍照 | ⚠️ Mock HAL，多数情况失败 | ✅ |
| 相机录像 | ❌ | ✅ |

模拟器使用细节、虚拟传感器注入方法、云调试申请流程见 `EMULATOR-GUIDE.md`。

**代码里必须实现的降级路径**（模拟器上就能验）：
1. 麦克风不可用 → 提示去设置，不崩溃
2. 传感器不可用 → 静默关闭翻面功能
3. 相机不可用 → 提示不支持相机，打卡页可跳过
