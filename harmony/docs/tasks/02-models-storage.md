# 任务 02 · 数据模型与本地存储

**依赖**：任务 01 ｜ **产出**：`model/` 三个文件 + `service/` 存储类

## 必须完成

### 1. `model/CheckInMedia.ets`

```ts
export interface CheckInMedia {
  kind: 'photo' | 'video';
  uri: string;
}
```

### 2. `model/CandleSession.ets`

```ts
export interface CandleSession {
  id: string; createdAt: number; duration: number; sampleRate: number;
  levels: number[]; checkin?: CheckInMedia; audioFileName?: string; paletteID?: string;
}
```
外加一个 `createSessionId(): string`（16 位随机 hex）。

### 3. `model/CandlePalette.ets`

- `export class CandlePalette`，字段与构造函数见 `CONTRACT.md` 第 2 节。
- **RGB 数值必须与 `EnlightenMe/Models/CandlePalette.swift` 完全一致**（12 组 × 4 套 = 48 个数值）。逐个抄，不要自己调色。
- 4 套配色的 id / name：honey 琥珀蜜、crimson 胭脂红、plum 桑葚紫、champagne 香槟米白。
- `CandlePalette.all(): CandlePalette[]` → 顺序 `[honey, crimson, plum, champagne]`
- `CandlePalette.palette(id?: string): CandlePalette` → 未知/空 id 回落 crimson
- `swatch(): string` → `#RRGGBB`
- 另加 `toRgbArray(): number[]` 便于 Canvas 使用；颜色转字符串的辅助函数放这里：`rgbToCss(rgb: number[], alpha: number = 1): string`，输出 `rgba(r,g,b,a)`（r/g/b 取 0..255 整数）。

### 4. `service/SessionStore.ets`

- 存储路径：`context.filesDir + '/candle_sessions.json'`（通过 `getContext(this)` 拿不到时，用 `AppStorage` 传入的 context —— 见下方提示）。
  **提示**：服务层拿 context 的标准做法是 `getContext(this)` 只在组件内可用。服务类请用 `EntryAbility` 里 `AppStorage.setOrCreate('context', this.context)` 存一份，服务里 `AppStorage.get<common.UIAbilityContext>('context')` 取；这样任务 04/06 也能用。
- `load()`：读 JSON 数组；解析失败时保留空数组（不崩溃）；按 `createdAt` 倒序。
- `save(session)`：插到数组首位并写盘。
- `update(session)`：按 id 替换并写盘。
- `delete(id)`：移除并写盘。
- 写盘用 `fs.writeTextSync(path, JSON.stringify(sessions))`。

### 5. `service/AudioStore.ets` 与 `service/MediaStore.ets`

签名见 `CONTRACT.md`。`AudioStore.directory()` 要确保目录存在（`fs.mkdirSync(dir, true)`）。

## 禁止

- 不要引入 `Preferences`（本任务只做文件存储，Preferences 在任务 03/07 用）。
- 不要写任何 UI 页面。

## 自检

```bash
cd harmony
# 配色数值必须与 iOS 完全一致：抽 4 个颜色比对
grep -n "rgb(" entry/src/main/ets/model/CandlePalette.ets
grep -n "rgb(" ../EnlightenMe/Models/CandlePalette.swift
# 禁止 any
grep -rnE "\bany\b|as any" entry/src/main/ets
# JSON 持久化路径
grep -rn "candle_sessions.json" entry/src/main/ets
```

## L1 编译

同任务 01。

## L2 真机

在 `Index.ets` 里临时加一个按钮：「写入测试会话」，点击后 `store.save(...)`，然后用 `hdc file recv` 把 `files/candle_sessions.json` 拉出来看内容；验证完把临时代码删掉（**不要留在最终代码里**）。

---

## 🔧 返修单 R1–R6（验收方发出，任务 02 条件通过，需修完才放行）

> 主体实现是合格的：**40 组 RGB 与 iOS 逐值一致**（我逐组比对通过）、字段与签名符合契约、构建通过、还主动指出了任务书里「48 组」的错误。
> 以下 6 条是必须修的，其中 R3/R4 是**行为性缺陷**，不修会导致真机上打卡媒体误判失效、误删用户相册照片。

### R1 · `CandlePalette.all()` 必须做缓存 🔴

现在每次调用 `all()` / `palette()` 都会 new 出 4 个对象。Canvas 每帧（30fps）取一次配色，会持续制造垃圾。

```ts
// 在 CandlePalette.ets 模块顶层建缓存，只创建一次
const PALETTES: CandlePalette[] = [ /* honey, crimson, plum, champagne */ ];

export class CandlePalette {
  static all(): CandlePalette[] { return PALETTES; }
  static palette(id?: string): CandlePalette { /* 从 PALETTES 里找 */ }
}
```

注意：常量必须仍与现在完全一致（40 组 RGB 一个都不许动），只改创建方式。

### R2 · 删除 `toRgbArray()` 🔴

契约已改：Canvas 直接用 `palette.bodyShade` / `palette.poolMid` 等具名字段，不再需要这个方法。删掉它，**不要**保留一个语义不明的公开 API。

### R3 · `MediaStore.exists()` 不要用 `fs.accessSync` 判断系统相册 URI 🔴

打卡媒体是 CameraPicker 返回的 `file://media/...` URI，指向用户相册里的真实文件。对这种 URI 调 `fs.accessSync` 不可靠（可能抛异常或误判为不存在），结果就是**历史里明明有打卡照片，点进去却显示「打卡媒体已不可用」**。

正确做法：

```ts
static exists(media: CheckInMedia): boolean {
  // 系统相册 URI 的可用性由 UI 层（Image/Video 的 onError）判断，
  // 这里不要用 fs 探测，否则会把存在的媒体误判为不可用。
  return true;
}
```

### R4 · `MediaStore.delete()` 不得删除用户相册里的照片 🔴

删除一条燃烧记录时**不应该**把用户拍的照片从系统相册里删掉——那是用户自己的东西，App 静默删除既不合规也让人意外。改为只清引用：

```ts
static delete(media: CheckInMedia): void {
  // 打卡媒体存放在系统相册，属于用户资产。
  // 删除会话时只清掉记录里的引用，不删除用户相册中的文件。
}
```

（函数体留注释即可，不要删掉方法本身——契约里有它。）

### R5 · `abilityContext()` 加空值保护 🟡

`SessionStore.ets` 和 `AudioStore.ets` 里各写了一份一模一样的 helper。现在 `AppStorage.get('context')` 取不到时会返回 `undefined`，后面 `.filesDir` 直接抛 TypeError。

- 把 helper **抽到一个共用文件** `entry/src/main/ets/service/AppContext.ets`（新增这个文件是允许的）：

```ts
import { common } from '@kit.AbilityKit';

export function abilityContext(): common.UIAbilityContext {
  const context = AppStorage.get<common.UIAbilityContext>('context');
  if (!context) {
    throw new Error('AppStorage 中缺少 context，EntryAbility.onCreate 未执行');
  }
  return context;
}
```

- 两个 Store 都改成 import 它，不要各自复制一份。
- 抛出的错误信息要能一眼看出原因（EntryAbility.onCreate 没跑），别用无信息的空指针异常。

### R6 · `SessionStore.load()` 去掉 `Object` 中转 🟡

```ts
const parsed: Object = JSON.parse(text) as Object;
```

`Object` 作类型在 ArkTS 里不合规（严格模式下应避免）。直接断言成目标类型即可，异常已经有 try/catch 兜住：

```ts
const list: CandleSession[] = JSON.parse(text) as CandleSession[];
```

`Array.isArray` 的判断可以保留（防止文件被写坏时解析出非数组）。

### 修完后的验收

```bash
cd /Users/ola/github-fengyong/enlightenme/harmony
grep -n "PALETTES" entry/src/main/ets/model/CandlePalette.ets
grep -rn "toRgbArray" entry/src/main/ets || echo "OK 已删除"
grep -rn "accessSync\|unlinkSync" entry/src/main/ets/service/MediaStore.ets || echo "OK 媒体不再用 fs 探测"
grep -rn "Object" entry/src/main/ets/service/SessionStore.ets || echo "OK 无 Object 中转"
grep -rn "abilityContext" entry/src/main/ets/service/*.ets
./hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
git add harmony && git commit -m "feat(harmony): task-02 返修 R1-R6"
```

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 02 · 数据模型与本地存储」。

必读：
- harmony/docs/CONTRACT.md 第 2、3 节
- harmony/docs/API-NOTES.md 第 7 节（文件与 Preferences）
- harmony/docs/tasks/02-models-storage.md
- 参照实现（必须逐值抄配色）：EnlightenMe/Models/CandlePalette.swift

硬约束：
1. 严格遵守 CONTRACT.md 的 ArkTS 红线：禁止 any / as any；对象字面量必须先声明类型；禁止 Function 类型。
2. CandlePalette 的 48 个 RGB 数值必须与 iOS 源文件逐个一致，一个都不要自己调。
3. 文件路径与方法签名必须与 CONTRACT.md 完全一致，后续任务依赖它们。
4. 不要引入第三方依赖，不要加 UI，不要加网络。
5. 服务层通过 AppStorage 里存的 UIAbilityContext 获取沙箱路径。

完成后输出：
- 文件清单与关键代码片段
- 自检命令输出
- 构建输出
- 「不确定点」列表
```
