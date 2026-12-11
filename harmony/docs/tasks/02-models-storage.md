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
