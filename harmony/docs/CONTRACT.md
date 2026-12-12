# 鸿蒙版实现契约（CONTRACT）

> 这是所有任务共同遵守的唯一事实来源。**任何任务都不得擅自改动这里定义的类型名、方法名、文件路径、常量值。**
> 需求变更 = 改本文件 → 再改代码。

## 0. 基础约束

| 项 | 值 |
|---|---|
| 工程根目录 | `harmony/`（用 DevEco Studio 直接打开这个目录） |
| 应用名（桌面显示） | 声波蜡烛 |
| bundleName | `com.ord.enlightenme` |
| 开发语言 | ArkTS（`.ets`），Stage 模型 |
| 目标 API | compileSdk / targetSdk `5.0.0(12)`；compatibleSdk `5.0.0(12)` |
| 设备类型 | **仅 `phone`**（不得出现 `tablet`，否则会被要求做平板适配） |
| 依赖 | **零第三方依赖**：`entry/oh-package.json5` 的 `dependencies` 必须为空对象 `{}` |
| 网络 | **完全不联网**：不得声明 `ohos.permission.INTERNET`，不得出现任何 http 客户端 |
| 第三方 SDK | 无（不得引入统计/推送/广告 SDK） |
| 深色模式 | 全局锁定深色（`window.setWindowSystemBarProperties` + `ColorMode.ForceDark` 不适用；页面自身全是深色底） |

### ArkTS 写法红线（违反会直接编译失败）

1. 禁止 `any`、禁止 `as any`。类型不确定时用 `Object` + 显式断言，或查 SDK 类型定义。
2. **对象字面量必须对应已声明的 interface 或 class**。禁止直接写 `{ a: 1 }` 传给函数参数——先 `const x: MyType = { a: 1 }`（`MyType` 必须是 interface 或 class）。
3. 禁止使用 `Function` 类型，函数参数一律写具体签名：`(level: number) => void`。
4. 模型类必须 `implements` 对应 interface，或直接写成 class。
5. 禁止解构 rest 之外的任何"结构化类型推断"写法；对象属性访问需先声明类型。
6. 循环、数组泛型要显式：`number[]`、`string[]`。
7. `@State` / `@Prop` / `@Link` 只能用于组件成员，不能在普通类里用。
8. 定时器、监听器必须在 `aboutToDisappear` / `aboutToBeDeleted` 里清理。
9. 单文件超过 400 行要拆分；单函数超过 80 行要拆分。

### API 版本红线（弱模型最容易踩）

本机只安装了 **API 26（HarmonyOS 26.0.1）** 的 SDK，而工程的 `compatibleSdkVersion` 是 **`5.0.0(12)`**。

这意味着：**编译器不会拦你用 API 13～26 的新接口，但装在 HarmonyOS 5.0（API 12）设备上会直接崩。**

规则：

1. **只使用 API 12 及以前引入的接口**。拿不准某个 API 的引入版本时，查 SDK 类型定义里的 `@since` 注释：
   ```bash
   grep -rn "@since 1[3-9]\|@since 2[0-9]" "/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/api/@ohos.multimedia.audio.d.ts" | head
   ```
2. 本工程用到的能力及其 API 门槛（都已 ≤ 12）：
   | 能力 | API |
   |---|---|
   | `audio.createAudioCapturer` / `AudioPlayer` / `AudioRenderer` | 9~10 |
   | `sensor.on(ACCELEROMETER)` | 9 |
   | `preferences.getPreferences` | 10 |
   | `fileIo` 沙箱读写 | 9 |
   | `cameraPicker.Picker.pick` | 11（`isSupported` 为 12，用前判空） |
   | `window.setWindowKeepScreenOn` | 9 |
   | `window.setWindowSystemBarProperties` | 9 |
   | `arkweb`/`Video` 组件 | 9~10 |
3. 用了高版本 API 又无法降级时，在交付说明的「不确定点」里写明，**由验收方决定是否接受**。

---

## 1. 目录结构（必须完全一致）

```
harmony/
├── build-profile.json5
├── hvigorfile.ts
├── oh-package.json5
├── AppScope/
│   ├── app.json5
│   └── resources/base/
│       ├── element/string.json
│       └── media/app_icon.png          # 1024x1024，从 iOS 图标复制
├── entry/
│   ├── build-profile.json5
│   ├── hvigorfile.ts
│   ├── oh-package.json5
│   └── src/main/
│       ├── module.json5
│       ├── ets/
│       │   ├── entryability/EntryAbility.ets
│       │   ├── model/
│       │   │   ├── CandlePalette.ets
│       │   │   ├── CandleSession.ets
│       │   │   └── CheckInMedia.ets
│       │   ├── service/
│       │   │   ├── PermissionUtil.ets
│       │   │   ├── LevelMapper.ets
│       │   │   ├── AudioEngine.ets
│       │   │   ├── AudioWriter.ets
│       │   │   ├── SessionRecorder.ets
│       │   │   ├── MotionObserver.ets
│       │   │   ├── SessionStore.ets
│       │   │   ├── AudioStore.ets
│       │   │   ├── MediaStore.ets
│       │   │   └── PlaybackEngine.ets
│       │   ├── viewmodel/
│       │   │   └── CandleViewModel.ets
│       │   ├── component/
│       │   │   ├── PrivacyGate.ets
│       │   │   ├── CandleMath.ets
│       │   │   ├── CandleRenderer.ets
│       │   │   ├── CandleCanvas.ets
│       │   │   └── MiniCandle.ets
│       │   └── pages/
│       │       ├── Index.ets
│       │       ├── BurnSettings.ets
│       │       ├── CheckIn.ets
│       │       ├── History.ets
│       │       ├── Playback.ets
│       │       └── CheckInDetail.ets
│       └── resources/base/
│           ├── element/string.json
│           ├── element/color.json      # start_window_background
│           ├── media/                  # app_icon.png（entry 层也要一份）
│           └── profile/main_pages.json
└── docs/                              # 本文档与任务说明，不参与编译
```

## 2. 模型层

### `model/CheckInMedia.ets`

```ts
export interface CheckInMedia {
  kind: 'photo' | 'video';
  uri: string;          // CameraPicker 返回的 resultUri
}
```

### `model/CandleSession.ets`

```ts
export interface CandleSession {
  id: string;              // 16 位随机 hex
  createdAt: number;       // epoch 毫秒
  duration: number;        // 秒
  sampleRate: number;      // 固定 25
  levels: number[];        // 0..255，25Hz 包络
  checkin?: CheckInMedia;
  audioFileName?: string;  // filesDir/Recordings/<name>.wav
  paletteID?: string;
}
```

### `model/CandlePalette.ets`

```ts
export class CandlePalette {
  id: string;
  name: string;
  bodyShade: number[];   // [r,g,b] 0..1
  bodyMid: number[];
  bodyLight: number[];
  bodyShadeRight: number[];
  poolTop: number[];
  poolMid: number[];
  poolBottom: number[];
  dripLight: number[];
  dripShade: number[];
  dripDrop: number[];
  // ...
}
```

- 4 套配色，顺序与 iOS 一致：`honey(琥珀蜜)`、`crimson(胭脂红)`、`plum(桑葚紫)`、`champagne(香槟米白)`，默认 `crimson`。
- 每套配色是 **10 个颜色字段**（`bodyShade` / `bodyMid` / `bodyLight` / `bodyShadeRight` / `poolTop` / `poolMid` / `poolBottom` / `dripLight` / `dripShade` / `dripDrop`），**4 套共 40 组 RGB**，每组的 RGB 数值必须与 iOS `CandlePalette.swift` 逐个相同（源文件：`EnlightenMe/Models/CandlePalette.swift`）。
  > 早期版本写的「12 组 × 4 套 = 48」是**错的**，实际是 10 × 4 = 40。执行模型如实按源文件抄录并提出疑问，做法正确。
- 提供静态方法 `CandlePalette.all(): CandlePalette[]` 与 `CandlePalette.palette(id?: string): CandlePalette`（未知 id 回落默认）。
  - `all()` **必须做模块级缓存**（只创建一次 4 个实例），不要每次调用都 new：Canvas 每帧会取配色，反复 new 会持续制造垃圾。
- 提供 `swatch(): string` 返回 `#RRGGBB` 字符串（取 `bodyMid`），供日历圆点使用。
- 提供模块级函数 `rgbToCss(rgb: number[], alpha?: number): string` 输出 `rgba(r,g,b,a)`（a 取 0..1）。
- **不要**提供 `toRgbArray()`：Canvas 直接用各个具名字段（`palette.bodyShade` 等），语义更明确。

## 3. 服务层（方法签名固定）

```ts
// service/LevelMapper.ets —— 与 iOS LevelMapper 数值一致
export class LevelMapper {
  attack: number = 0.55;
  release: number = 0.09;
  gain: number = 5.0;
  floor: number = 0.02;
  map(rawRMS: number): number;
  reset(): void;
}

// service/AudioEngine.ets
export class AudioEngine {
  onLevel?: (level: number) => void;         // 0..1，60Hz 级别
  onEnvelope?: (level: number, timeMs: number) => void;
  onBuffer?: (pcm: ArrayBuffer) => void;    // S16LE 单声道
  requestPermission(): Promise<boolean>;
  start(): Promise<void>;
  stop(): Promise<void>;
  release(): Promise<void>;
}
// 采样率 16000，声道 1，SAMPLE_FORMAT_S16LE，ENCODING_TYPE_RAW

// service/AudioWriter.ets —— 写 WAV（44 字节头 + PCM）
export class AudioWriter {
  start(path: string): Promise<void>;
  write(pcm: ArrayBuffer): void;   // 追加写
  finish(): Promise<number>;       // 返回写入的 PCM 字节数
  stop(): Promise<void>;
}

// service/SessionRecorder.ets
export class SessionRecorder {
  readonly sampleRate: number = 25;
  start(paletteID: string): void;
  write(pcm: ArrayBuffer): void;
  sample(level: number, timeMs: number): void;
  markPause(timeMs: number): void;
  markResume(timeMs: number): void;
  finish(): CandleSession;         // 同步返回，levels 已重采样到 25Hz
}

// service/MotionObserver.ets
export class MotionObserver {
  isFaceDown: boolean = false;     // 通过回调 onFaceDownChanged 通知
  onFaceDownChanged?: (faceDown: boolean) => void;
  start(): Promise<boolean>;       // 返回是否成功订阅
  stop(): void;
}

// service/SessionStore.ets
export class SessionStore {
  sessions: CandleSession[] = [];
  load(): void;
  save(session: CandleSession): void;
  update(session: CandleSession): void;
  delete(id: string): void;
}

// service/AudioStore.ets
export class AudioStore {
  static directory(): string;       // filesDir/Recordings
  static pathFor(name: string): string;
  static exists(name: string): boolean;
  static delete(name: string): void;
  static totalSize(): number;
}

// service/MediaStore.ets
// ⚠️ 打卡媒体是系统相机(CameraPicker)返回的 file://media/... URI，指向用户相册里的真实文件。
//    因此：
//    1) 不能用 fs.accessSync 判断它是否存在（对媒体 URI 不可靠，会误判为不存在）；
//    2) 删除会话时**不要**去删它——那是用户相册里的照片，不该被 App 悄悄删掉。
export class MediaStore {
  static pathFor(media: CheckInMedia): string;   // 直接返回 media.uri
  static exists(media: CheckInMedia): boolean;   // 恒返回 true，真实可用性由 UI 层 onError 兜底
  static delete(media: CheckInMedia): void;      // no-op：只清引用，不动用户相册
}

// service/PlaybackEngine.ets
export class PlaybackEngine {
  level: number = 0;               // 回放时按 levels 插值驱动火焰
  progress: number = 0;            // 0..1
  isPlaying: boolean = false;
  hasAudio: boolean = false;
  isMuted: boolean = false;
  speed: number = 1;               // 1 / 2 / 4 / 10
  isScrubbing: boolean = false;    // 正在拖进度条：时间轴暂停推进
  load(session: CandleSession): void;
  play(): void;
  pause(): void;
  stop(): void;
  seek(fraction: number): void;
  setMuted(muted: boolean): void;  // 改值的同时把音量应用到播放器
  setSpeed(speed: number): void;   // 改值的同时把倍率应用到播放器
  dispose(): void;                 // clearInterval + release + closeSync(fd)
}
```

播放链路：**`media.AVPlayer`（`@kit.MediaKit`）优先，打不开时退回 `audio.AudioRenderer` 直放裸 PCM**。
本 SDK 的 `@kit.AudioKit` 里**没有** `AudioPlayer`，别按旧文档写 `audio.createAudioPlayer`。
`AVPlayer.setSpeed` 只接受离散枚举、最大 3×；画面时间轴始终按用户选的倍率推进，
原声被钳制属预期（iOS 侧上限 4×，鸿蒙侧 3×）。

// service/PermissionUtil.ets
export class PermissionUtil {
  static async check(context: Context, permission: string): Promise<boolean>;
  static async request(context: Context, permissions: string[]): Promise<boolean>;
  static async openAppSettings(context: Context): Promise<void>;
}
```

## 4. 视图模型层

```ts
// viewmodel/CandleViewModel.ets
@Observed
export class CandleViewModel {
  phase: 'idle' | 'burning' = 'idle';
  level: number = 0;
  remaining: number = 0;            // 秒
  isPaused: boolean = false;
  isFaceDown: boolean = false;
  burnMinutes: number = 30;         // 1..240
  palette: CandlePalette;
  sessions: CandleSession[] = [];
  showPermissionAlert: boolean = false;
  showCheckIn: boolean = false;
  starting: boolean = false;        // 点燃进行中（等权限 + 开麦），用于挡住连点

  readonly totalDuration: number;
  readonly progress: number;
  readonly remainingText: string;    // "MM:SS"

  ignite(): Promise<void>;
  extinguish(): void;
  togglePause(): void;
  updateBurnMinutes(minutes: number): void;
  updatePalette(p: CandlePalette): void;
  deleteSession(id: string): void;
  attachCheckin(media: CheckInMedia): void;
  skipCheckin(): void;
}
```

- 时长范围 1–240 分钟，默认 30，写 `Preferences`（key `burnDurationMinutes`）。
- 配色 id 写 `Preferences`（key `candlePaletteID`）。
- 会话列表写 `filesDir/candle_sessions.json`（JSON 数组，按 `createdAt` 倒序）。
- 倒计时用 `setInterval(500)`，暂停/结束时必须 `clearInterval`。

### 4.1 状态机不变量（2026-12-12 深度复核后补）

这几条是踩过坑之后写下来的，**改状态机时必须一起遵守**：

1. **点燃必须加 in-flight 锁**：`ignite()` 全程异步（等权限 → 开麦），
   这段时间 `phase` 仍是 `'idle'`，界面上的「点燃蜡烛」还能再点。
   连点会开出两个 `AudioCapturer`、把正在写的录音 `finish()` 掉，并弹出假的「需要麦克风权限」。
   → 用 `starting` 标志加锁，界面同时把按钮 `enabled(false)`。
2. **计时器记账必须同步完成**：`pause()` / `resume()` 里
   `stopCountdown()` / `startCountdown()` 与状态字段要一起**同步**改完，
   `await audio.stop()` / `await audio.start()` 放在其后。
   如果放在 `await` 之后，快速「暂停→继续」时两条链并发推进，
   定时器会被永久清掉——界面显示在烧、时间轴却停了，蜡烛再也烧不完。
3. **`isFaceDown` 要跟着 `reset()` 一起复位**：`MotionObserver.stop()` 只改它自己那份、
   **不回调** `onFaceDownChanged`，所以 ViewModel 这边必须自己清零，
   否则熄火后 `isFaceDown` 永久卡在 `true`：点蜡身暂停失灵、燃烧中屏幕不再常亮。
   （iOS 侧靠 `@Published` 自动传播，鸿蒙侧没有这个机制。）
4. **状态切换前先同步释放 `this.capturer`**：`AudioEngine.stop()` 里要把
   `this.capturer = undefined` 放在第一个 `await` 之前，
   否则「刚暂停就继续」时新旧采集器会同时抢麦克风（mic busy）。
5. **失败路径不留孤儿文件**：点燃失败时把已写进内容的 `.wav` 删掉；
   进程启动时清理没有对应会话的残留录音（`AudioStore.purgeOrphans`）。

## 5. 页面职责

| 页面 | 路由名 | 职责 |
|---|---|---|
| Index | `pages/Index` | 首页：全屏烛火 + 声音强度条 + 倒计时 + 点燃/暂停/熄灭按钮 + 设置/历史入口 |
| BurnSettings | `pages/BurnSettings` | 时长选择 + 配色选择（迷你蜡烛横排） |
| CheckIn | `pages/CheckIn` | 拍照/录视频/跳过，结果预览与保存 |
| History | `pages/History` | 打卡日历 + 会话列表 + 删除 |
| Playback | `pages/Playback` | 进度条 + 播放/停止 + 倍率 + 查看打卡 |
| CheckInDetail | `pages/CheckInDetail` | 全屏查看打卡照片/视频 |

`main_pages.json` **只列已存在的页面**；每创建一个页面文件，就往 `src` 里加一条对应路径。
（早期版本要求「6 个页面一次性全列」是错的——列出尚未创建的页面会在构建/运行期报找不到页面。）

工程根目录还必须有三份文件（缺一不可，缺了 hvigor 无法构建）：

```
harmony/
├── build-profile.json5     # app.products + modules
├── hvigorfile.ts           # export { appTasks } from '@ohos/hvigor-ohos-plugin';
└── oh-package.json5        # 根级依赖声明
```

## 6. 权限与隐私

`module.json5` 的 `requestPermissions` **有且仅有**这两项：

```json5
{ "name": "ohos.permission.MICROPHONE",
  "reason": "$string:permission_microphone_reason",
  "usedScene": { "abilities": ["EntryAbility"], "when": "inuse" } },
{ "name": "ohos.permission.ACCELEROMETER",
  "reason": "$string:permission_accelerometer_reason",
  "usedScene": { "abilities": ["EntryAbility"], "when": "inuse" } }
```

- **禁止**声明 `ohos.permission.CAMERA`（打卡走系统 `CameraPicker`，免权限）。
- **禁止**声明 `ohos.permission.INTERNET`。
- 首启必须先弹 `PrivacyGate`：用户点「同意」后才允许调用任何 `requestPermissionsFromUser`；点「不同意」仍可浏览首页（不能崩溃、不能循环弹窗）。
- 隐私同意状态存 `Preferences`（key `privacyAccepted`，boolean）。

## 7. 文案规范

- 全部中文。**禁止**出现 iOS 版里的脏文案「ord暂停」「吾乃贤者」，统一用「暂停」「熄灭」。
- 禁止出现 `iOS`、`iPhone`、`App Store`、`Apple` 等其他平台名称（商店信息与截图里也不允许）。
- 橙色主色 `#FF9500`；正文文字与背景对比度 ≥ 4.5:1，标题/图标 ≥ 3:1（白字透明度不低于 0.6，正文不低于 0.75）。
- 底部控件必须避开系统导航条（用 `.expandSafeArea` / 安全区内布局，默认不扩展到底部导航条区域）。
