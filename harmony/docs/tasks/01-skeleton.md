# 任务 01 · 工程骨架与资源

**依赖**：无 ｜ **产出**：`harmony/` 可编译可安装的空壳 App

> ✅ **状态：已完成（由执行模型产出，验收方补全 5 处后合入）**
>
> 执行模型产出的部分（已验收通过）：`AppScope/app.json5`、`AppScope/resources/base/element/string.json`（app_name = 声波蜡烛）、
> `entry/src/main/module.json5`（deviceTypes 仅 phone）、`entry/src/main/resources/base/element/string.json`、
> `entry/src/main/ets/entryability/EntryAbility.ets`、`entry/src/main/ets/pages/Index.ets` 占位页、1024×1024 图标。
>
> 验收方补正的 5 处：
> 1. **缺根级三件套**（`build-profile.json5` / `hvigorfile.ts` / `oh-package.json5`）→ 已补，缺了 hvigor 无法构建
> 2. `entry/hvigorfile.ts` 用了 `export default { system, plugins }` → **不是 DevEco 标准写法，会导致构建失败** → 改为 `export { hapTasks } from '@ohos/hvigor-ohos-plugin';`
> 3. `entry/build-profile.json5` 的 target 缺 `runtimeOS: "HarmonyOS"` → 已补
> 4. `module.json5` 缺 `description` / `startWindowIcon` / `startWindowBackground` → 已补，并新增 `resources/base/element/color.json`
> 5. `main_pages.json` 一次性列了 6 个页面但只存在 1 个 → 改为**只列已存在的页面**，每建一页加一条（这是契约本身的修正，不是模型的错）
>
> 另外补强：`EntryAbility.onCreate` 里写入 `AppStorage.setOrCreate('context', this.context)`（任务 02 的服务层要靠它拿沙箱路径），`loadContent` 与状态栏设置都加了错误回调。
>
> **下一个任务从 02 开始。**

## 必须完成

1. 创建 DevEco Studio 工程，根目录就是 `harmony/`：
   - `AppScope/app.json5`、`AppScope/resources/base/element/string.json`
   - `entry/build-profile.json5`、`entry/hvigorfile.ts`、`entry/oh-package.json5`
   - `entry/src/main/module.json5`、`entry/src/main/ets/entryability/EntryAbility.ets`
   - `entry/src/main/resources/base/{element/string.json,profile/main_pages.json,media/}`
2. `app.json5`：
   - `app.label` = `$string:app_name`；`resources/base/element/string.json` 里 `app_name` = `声波蜡烛`
   - `app.icon` = `$media:app_icon`
   - `app.versionName` = `1.0.0`，`app.versionCode` = `1000000`
   - `app.bundleName` = `com.ord.enlightenme`
3. `entry/src/main/module.json5`：
   - `module.type` = `entry`，`mainElement` = `EntryAbility`
   - `deviceTypes` = `["phone"]`（**只能有 phone**）
   - `abilities[0].name` = `EntryAbility`，`srcEntry` 指向 `ets/entryability/EntryAbility.ets`
   - `pages` = `$profile:main_pages`
4. `main_pages.json` 列出 6 个页面（此刻可以先只放 `pages/Index`，但 **key 必须全部列上**，后续任务补文件）：
   `pages/Index`、`pages/BurnSettings`、`pages/CheckIn`、`pages/History`、`pages/Playback`、`pages/CheckInDetail`
5. 图标：把 `EnlightenMe/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` 复制为
   `harmony/AppScope/resources/base/media/app_icon.png`，并在 `entry/src/main/resources/base/media/` 放同名一份。
6. `EntryAbility.ets`：
   - 继承 `UIAbility`，`onWindowStageCreate` 里 `loadContent('pages/Index')`
   - 状态栏深色底白字：`window.getLastWindow(this.context).setWindowSystemBarProperties({ statusBarColor: '#000000', statusBarContentColor: '#FFFFFF' })`
7. `pages/Index.ets`：占位页面即可（黑底 + 「声波蜡烛」文字），`@Entry @Component struct Index`。

## 禁止

- 不要声明任何权限（本任务不加 `requestPermissions`）。
- 不要引入依赖；`oh-package.json5` 的 `dependencies` 必须是 `{}`。
- 不要创建 6 个页面之外的其他 `.ets` 文件。

## 自检（跑完把输出贴回来）

```bash
cd harmony
# 目录树
find . -type f | sort
# 关键字段
grep -n "bundleName\|versionName\|versionCode" AppScope/app.json5
grep -n "deviceTypes\|mainElement\|name" entry/src/main/module.json5 | head -20
cat entry/src/main/resources/base/profile/main_pages.json
# 依赖必须为空
cat entry/oh-package.json5
```

## 编译验收（L1）

DevEco Studio 里 `Build > Build Hap(s)/APP(s)`，或：

```bash
cd harmony && ./hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
```

装机确认：桌面图标显示「声波蜡烛」、图标是蜡烛图、点开是黑底占位页、最近任务列表里名称图标正确。

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请严格按下面的规格实现「任务 01 · 工程骨架」。

必读（先读完再动手）：
- harmony/docs/CONTRACT.md（基础约束、目录结构、ArkTS 红线）
- harmony/docs/API-NOTES.md（官方 API 写法）
- harmony/docs/tasks/01-skeleton.md（本任务书）

硬约束：
1. 只能用 HarmonyOS 官方 @kit.* 能力，禁止任何第三方依赖，oh-package.json5 的 dependencies 保持 {}。
2. 不要臆造 API 名：所有 API 用法以 API-NOTES.md 为准；确实不确定的，写 // TODO(待确认): ... 并在交付说明里列出。
3. 不要超出本任务书列出的文件范围，不要新增功能。
4. bundleName 固定 com.ord.enlightenme，deviceTypes 只有 phone，应用名固定「声波蜡烛」。
5. 遵守 CONTRACT.md 的 ArkTS 红线：禁止 any / as any；对象字面量必须先声明类型再赋值。

完成后输出：
- 新建/修改的文件清单
- 完整构建输出（成功或错误原文）
- 自检命令的实际输出
- 「不确定点」列表（如有）
```
