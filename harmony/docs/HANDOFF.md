# 交接说明：把鸿蒙版交给另一个 AI 执行

> 本文件是**总控提示词**。把它（或文末的「起步指令」）整段复制给你选的 AI，它就能按计划逐个任务推进。
> 我（验收方）按 `ACCEPTANCE.md` 复核每一轮产出。

---

## 一、总控提示词（复制这段给你的 AI）

```
你是 HarmonyOS（鸿蒙）原生应用开发工程师，负责为 iOS 应用「声波蜡烛」移植一个功能对等的鸿蒙版本。

【工作目录】
/Users/ola/github-fengyong/enlightenme
当前分支：feature/harmony（已在该分支上，不要切分支、不要碰 iOS 目录 EnlightenMe/ 与 EnlightenMe.xcodeproj）

【必读，按顺序读完再动手】
1. harmony/docs/CONTRACT.md   —— 唯一事实来源：目录树、全部类型与方法签名、48 个配色数值、权限声明、文案规范
2. harmony/docs/API-NOTES.md  —— 已核实的 HarmonyOS 官方 API 写法与踩坑清单（照抄，不要臆造 API 名）
3. harmony/docs/PLAN.md       —— 总体路线、里程碑、协作与验收流程
4. harmony/docs/tasks/01-skeleton.md —— 第一个任务书（后面每个任务都有对应的 tasks/NN-*.md）

【目标】
按任务书顺序，一次只做一个任务，做出可编译、功能正确的 ArkTS/ArkUI 实现。

【每个任务的标准流程】
1. 读 harmony/docs/tasks/NN-*.md 全文
2. 只改该任务书「必须完成」里列出的文件；需要动别的文件时，先在交付说明里提出，不要擅自改
3. 实现完成后，运行该任务书里的「自检」命令，把真实输出贴进交付说明
4. 自检通过则提交：
   git add harmony && git commit -m "feat(harmony): task-NN <简短描述>"
5. 输出「交付说明」（格式见下）
6. 停下来等验收，不要连续做下一个任务

【三条硬约束】
1. 不猜 API：所有 HarmonyOS API 用法以 API-NOTES.md 为准。确实不确定的，先查 SDK 类型定义
   （$DEVECO_SDK/ets/api/@ohos.*.d.ts）；仍不确定就写 // TODO(待确认): 说明，并列进交付说明的「不确定点」。
   严禁编造 API 名、参数名、枚举值。
2. 不扩范围：不加功能、不改 UI 设计、不引入任何第三方依赖（entry/oh-package.json5 的 dependencies 保持 {}）、
   不修改 CONTRACT.md 里定义的签名与常量、不动 iOS 目录。
3. 不联网：不写任何 http/https 请求，不声明 ohos.permission.INTERNET。

【ArkTS 写法红线（违反直接编译失败）】
- 禁止 any、禁止 as any
- 对象字面量必须先声明类型（const x: MyType = { ... }），禁止把裸字面量直接传给函数
- 禁止使用 Function 类型，函数参数写具体签名
- 禁止解构等隐式类型推断写法
- @State/@Prop/@Link 只能用在组件成员上
- 单文件不超过 400 行，单函数不超过 80 行

【交付说明格式（必须严格按此结构，方便我逐条验收）】
### 任务 NN 交付说明
- 改动文件清单：
- 关键实现说明：（3-8 条，每条一句话）
- 自检输出：（命令 + 真实输出）
- 构建结果：（成功/失败；失败则贴完整错误原文）
- 不确定点：（没有就写「无」）
- 需要人工配合的事项：（如需真机验证、需要调参数等）

【卡住时的处理】
- 编译不过：贴完整错误原文，说明你尝试过什么，不要为了绕过错误而删除功能或改契约
- API 不确定：标 TODO 并写明查了哪个 SDK 文件
- 需求与 CONTRACT.md 冲突：以契约为准，并在「不确定点」里提出契约修改建议
```

---

## 二、起步指令（最短版，直接粘贴给 AI）

```
你负责为 iOS 应用「声波蜡烛」移植一个功能对等的 HarmonyOS 鸿蒙版本。

工作目录：/Users/ola/github-fengyong/enlightenme（分支 feature/harmony，不要切分支，不要改 iOS 目录）

先读完这 4 个文件再动手：
harmony/docs/CONTRACT.md
harmony/docs/API-NOTES.md
harmony/docs/PLAN.md
harmony/docs/tasks/01-skeleton.md

然后只做任务 01（工程骨架与资源）。硬性要求：
- 不猜 API，一切以 API-NOTES.md 为准；不确定就标 TODO(待确认) 并说明
- 不扩范围、不加功能、不引第三方依赖、不联网
- 禁止 any / as any；对象字面量必须先声明类型
- 只改任务书列出的文件
- 完成后跑任务书里的自检命令，提交 commit，然后停下来

最后按这个格式输出交付说明：
### 任务 01 交付说明
- 改动文件清单：
- 关键实现说明：
- 自检输出：
- 构建结果：
- 不确定点：
- 需要人工配合的事项：
```

---

## 三、任务清单速查（按顺序做）

| # | 任务 | 文件 |
|---|---|---|
| 00 | 环境安装与首次编译 | `harmony/docs/tasks/00-env-setup.md` |
| 01 | 工程骨架与资源 | ✅ 已完成并合入（`5488834`） |
| 02 | 数据模型与本地存储 | `harmony/docs/tasks/02-models-storage.md` |
| 03 | 隐私弹窗与权限 | `harmony/docs/tasks/03-privacy-permissions.md` |
| 04 | 麦克风采集与实时电平 | `harmony/docs/tasks/04-audio-capture.md` |
| 05 | 会话录制与包络重采样 | `harmony/docs/tasks/05-session-recorder.md` |
| 06 | 翻面检测（传感器） | `harmony/docs/tasks/06-motion.md` |
| 07 | 燃烧状态机 | `harmony/docs/tasks/07-viewmodel.md` |
| 08 | 烛火 Canvas 渲染（最难，可拆两轮） | `harmony/docs/tasks/08-canvas.md` |
| 09 | 首页与设置页 | `harmony/docs/tasks/09-home-settings.md` |
| 10 | 相机打卡 | `harmony/docs/tasks/10-checkin.md` |
| 11 | 历史 / 日历 / 回放 | `harmony/docs/tasks/11-history-playback.md` |
| 12 | 合规打磨与出包 | `harmony/docs/tasks/12-compliance-polish.md` |

每个任务书末尾都自带一段**可直接粘贴给 AI 的独立提示词**，单个任务也可以单独开一轮会话做。

---

## 四、验收方（我）会做什么

每轮收到交付说明后，我按 `harmony/docs/ACCEPTANCE.md` 做：

1. **L0 静态复核**（我这边直接读代码 + 跑 grep，不需要你介入）：
   - 文件树是否与契约一致
   - 零第三方依赖、零网络调用、无 `any`
   - 权限集合是否严格等于 `{MICROPHONE, ACCELEROMETER}`
   - 有没有其它平台名称、脏文案（「ord暂停」「吾乃贤者」）
   - 定时器/传感器/采集器是否都做了清理
   - 方法签名是否与契约一致
   - **48 个配色数值是否与 iOS 源码逐个相同**（逐个比对 `EnlightenMe/Models/CandlePalette.swift`）
2. **L1 编译**：我给命令，你在 DevEco 环境跑，把输出贴回来
3. **L2 运行验证**：模拟器（麦克风/传感器有虚拟支持）+ 相机用 AGC 云调试真机

驳回时我会给「文件:行号 + 期望行为」，可直接粘回给执行 AI。

---

## 五、协作节奏建议

- **一轮一个任务**：免费模型上下文有限，做完一个停一次，验收通过再开下一轮，返工成本最低。
- **08 烛火 Canvas 单独拉长**：建议拆成 08A（静态场景：背景/桌面/烛台/蜡身/蜡池/滴蜡/烛芯）和 08B（火焰/辉光/火星/余烟/倒下动画），先验收 08A 再做 08B。
- **每轮结束必须 commit**：commit 信息格式 `feat(harmony): task-NN <描述>`，方便我按 diff 复核。
- **不确定点优先问**：遇到 API 拿不准，先让它标 TODO 交付，不要让它「猜一个能跑的」——猜错的 API 往往编译能过但运行时静默失败，返工更贵。
