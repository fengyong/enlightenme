# 验收标准（我来执行的部分）

每次你说「任务 NN 完成」，我按本文件逐条核。分三档：

- **L0 静态检查**：我直接读代码 + 跑 grep，不需要编译环境，秒级完成。
- **L1 编译**：需要你在 DevEco 环境里跑，把结果贴回来。
- **L2 运行验证**：分两层——
  - **L2a 模拟器**：你在我指定的模拟器上跑（麦克风、传感器有虚拟支持）
  - **L2b 云调试真机**：仅相机相关（任务 10）与提审前回归需要，用 AGC 云调试的免费真机额度

判定规则：L0 有 ❌ → 直接驳回，不进 L1；L0 全过 → 我给你 L1 命令；L1 通过 → 我给 L2 清单；L2a 通过 → 放行（相机项除外，转 L2b）。

---

## 一、全局静态检查（每个任务都跑一遍）

| # | 检查项 | 判定 |
|---|---|---|
| G1 | 文件树与 `CONTRACT.md` 第 1 节一致，无多余/缺失文件 | ❌ 即驳回 |
| G2 | `entry/oh-package.json5` 的 `dependencies` 为空 `{}` | ❌ 即驳回 |
| G3 | 全仓无 `http://` `https://` `fetch(` `axios` `request(` 网络调用 | ❌ 即驳回 |
| G4 | 全仓无 `any`、`as any` | ❌ 即驳回 |
| G5 | `module.json5` 无 `ohos.permission.INTERNET`、无 `ohos.permission.CAMERA` | ❌ 即驳回 |
| G6 | 全仓无 `iOS`、`iPhone`、`App Store`、`Apple`、`安卓` 等平台名（代码注释里出现也要求删） | ❌ 即驳回 |
| G7 | 全仓无脏文案「ord暂停」「吾乃贤者」 | ❌ 即驳回 |
| G8 | `setInterval` / `sensor.on` / `capturer.on` 均有对应的清理（`clearInterval` / `sensor.off` / `capturer.off`） | ❌ 即驳回 |
| G9 | 对象字面量均有显式类型声明（无 `= { ... }` 直接赋给函数参数） | ❌ 即驳回 |
| G10 | 公共方法签名与 `CONTRACT.md` 完全一致（名字、参数、返回值） | ❌ 即驳回 |
| G11 | 文件末尾无 `TODO(待确认)` 未处理项；有则必须在交付说明里列出 | ⚠️ 需说明 |
| G12 | `git status` 无多余临时文件（`.log`、`.hsp`、截图临时件） | ❌ 即驳回 |
| G13 | `main_pages.json` 里列出的页面**都已存在**（防止列出未创建页面导致运行期报错） | ❌ 即驳回 |
| G14 | 工程根有 `build-profile.json5` / `hvigorfile.ts` / `oh-package.json5` 三件套 | ❌ 即驳回 |

执行命令（我在仓库根跑）：

```bash
cd /Users/ola/github-fengyong/enlightenme
G="harmony"

# G3 网络调用
grep -rnE "https?://|fetch\(|axios|@ohos\.net\.http|http\.createHttp" $G --include=*.ets --include=*.json5
# G4 any
grep -rnE "\bany\b|as any" $G --include=*.ets
# G5 权限
grep -n "permission" $G/entry/src/main/module.json5
# G6 平台名
grep -rnE "iOS|iPhone|App Store|Apple|安卓|Android" $G --include=*.ets --include=*.json --include=*.json5
# G7 脏文案
grep -rn "ord暂停\|吾乃贤者" $G
# G8 定时器清理
grep -rn "setInterval\|sensor.on\|capturer.on\|on('readData'" $G --include=*.ets
grep -rn "clearInterval\|sensor.off\|capturer.off\|off('readData'" $G --include=*.ets
# G12 临时文件
git status --porcelain
```

---

## 一·五、弱模型专项防线（执行模型能力弱时启用）

弱模型最常见的失败不是「写错」，而是**「写得像完成了」**：功能做了个骨架、注释里写着 TODO、参数悄悄改成更简单的、任务书条目只实现一半。下列检查专门抓这类假完成：

| # | 检查项 | 判定 |
|---|---|---|
| W1 | 任务书「必须完成」的每一条**逐条**对照代码确认（我人工核对，不靠 grep） | 缺一条即驳回 |
| W2 | 新增代码里没有 `TODO` / `待实现` / `暂不支持` / `简化` / `先不` | ❌ 即驳回 |
| W3 | 没有用「更简单的实现」偷换需求：包络必须 25Hz 重采样、必须真录 PCM、必须写 WAV 头、必须带迟滞判定 | ❌ 即驳回 |
| W4 | 关键文件行数下限（防止交空壳）：`CandleCanvas.ets` ≥ 400、`CandleMath.ets` ≥ 80、`CandlePalette.ets` ≥ 100、`CandleViewModel.ets` ≥ 200 | ❌ 即驳回 |
| W5 | `CandlePalette` 的 RGB 数值仍是 **40 组**（10 字段 × 4 套，不是 48，也不是 12/24），且与 iOS 逐值相同 | ❌ 即驳回 |
| W6 | 提交里确实有新文件（`git show --stat` 能看到 A 状态文件），不是只改了文档 | ❌ 即驳回 |
| W7 | 交付说明里「自检输出」是**真实命令输出**，不是复制的模板 | 造假即驳回并终止协作 |
| W8 | 页面创建后同步更新了 `main_pages.json` | ❌ 即驳回 |
| W9 | 没有把 `CONTRACT.md` 里的签名私自改掉（我 diff 检查契约文件是否被改） | ❌ 即驳回 |

**弱模型协作节奏建议**：一轮一个任务；任务 08 拆 08A/08B；模型输出后先看「改动文件清单」与「自检输出」两段，再决定是否让我做 L0 全量复核。

---

### 任务 01 · 骨架

- [ ] `AppScope/app.json5` 的 `app.label`、`icon` 指向 `resources/base/media/app_icon.png`
- [ ] `entry/src/main/module.json5` 的 `module.name`、`mainElement` 与 `EntryAbility` 一致
- [ ] `deviceTypes` **只有** `["phone"]`
- [ ] `resources/base/profile/main_pages.json` 列出 6 个页面
- [ ] `app_icon.png` 存在且为 1024×1024 PNG（`file harmony/AppScope/resources/base/media/app_icon.png`）
- [ ] 桌面显示名称 = 声波蜡烛

### 任务 02 · 模型与存储

- [ ] `CandlePalette` 的 4 套配色 × **10 组** RGB（合计 40 组）与 `EnlightenMe/Models/CandlePalette.swift` **逐值一致**（我逐个比对）
- [ ] `CandlePalette.all()` 顺序 = honey, crimson, plum, champagne；默认 = crimson
- [ ] `all()` 有模块级缓存，不在每次调用时新建对象
- [ ] 会话 JSON 字段名与 `CONTRACT.md` 一致；读回后 `createdAt` 倒序
- [ ] `Preferences` key = `burnDurationMinutes` / `candlePaletteID`
- [ ] `MediaStore` 不对系统相册 URI 做 `fs.accessSync` 判断；`delete()` 不删用户相册文件

### 任务 03 · 隐私弹窗与权限

- [ ] **Index 的 `aboutToAppear` 里不得出现任何 `requestPermissionsFromUser`**（首次进入只读 `privacyAccepted`）
- [ ] 权限申请只能发生在用户点击「点燃」之后，且在隐私同意之后
- [ ] 弹窗必须有「同意」和「不同意」两条路径；不同意 → 仍进入首页、不崩溃、不循环弹窗
- [ ] `module.json5` 权限项齐全 `reason` + `usedScene`，`reason` 指向 `string.json` 中真实存在的 key
- [ ] `PermissionUtil.openAppSettings` 可用（有跳转兜底）
- [ ] 权限被拒绝时，`ignite()` 走「提示去设置」分支，不崩溃

### 任务 04 · 音频采集

- [ ] `AudioCapturer` 参数 = 16000Hz / CHANNEL_1 / S16LE / ENCODING_TYPE_RAW
- [ ] RMS 计算除以 `32768` 归一化
- [ ] `LevelMapper` 的 4 个常量（0.55 / 0.09 / 5.0 / 0.02）与 iOS 一致
- [ ] `on('readData')` 回调内不做文件 IO 重活（有缓冲或异步）
- [ ] `stop()` 后调用 `off('readData')` + `release()`

### 任务 05 · 会话录制

- [ ] `finish()` 返回的 `levels` 长度 = `round(duration * 25)`
- [ ] 重采样规则：桶内取峰值，空桶沿用前值（与 iOS `resample` 一致）
- [ ] 暂停时长被从时间轴扣除（`markPause` / `markResume`）
- [ ] WAV 头 44 字节，结束时回写长度正确（我用 `file` 命令验 `file xxx.wav` 应显示 `RIFF WAVE`）

### 任务 06 · 传感器

- [ ] 判定阈值 `z < -6.5` / `z > -4.0`（若真机标定为反，阈值取反并在说明里写明）
- [ ] 权限被拒 → 降级为不支持自动翻面，不影响其他功能
- [ ] `stop()` / `aboutToDisappear` 都调用了 `sensor.off`

### 任务 07 · 状态机

- [ ] `ignite` 流程：申请权限 → `audio.resetLevelMapping()` → `start()` → `recorder.start()` → 计时 → 常亮
- [ ] 暂停时停止计时器、停采集、`level` 归零；恢复时补偿暂停时长
- [ ] 燃尽 / 熄灭：停止录音 → `recorder.finish()` → `duration > 0.5` 才保存 → 弹打卡
- [ ] 翻面暂停只由传感器触发，手动暂停不会被翻回自动恢复

### 任务 08 · 烛火 Canvas

- [ ] 场景层次顺序与 iOS 一致：背景渐变 → 环境光 → 桌面+光斑 → 烛台阴影/后壁 → 蜡烛体 → 顶面蜡池 → 滴蜡 → 烛芯 → 辉光 → 火焰 → 火星 → 余烟 → 烛台前缘
- [ ] 火焰三层（外焰/内焰/焰心）+ 蓝色底座 + 缺氧暗区齐全
- [ ] `heatColor` 的 4 段 smoothstep 与 iOS 数值一致
- [ ] `valueNoise` / `hash2` / `hash` 三个数学函数与 iOS 逐行等价
- [ ] 倒下弹簧动画（`springStep` 阻尼 0.42 / ω 9.0）与 iOS 一致
- [ ] 每帧 `clearRect` 后整幅重绘；动画循环 30fps 且可清理
- [ ] 调色板切换只改蜡体颜色，火焰与环境光仍是暖色

### 任务 09 · 首页与设置

- [ ] 首页控件顺序：声音强度条 → 倒计时 + 状态文案 → 按钮区
- [ ] 按钮文案为「点燃蜡烛」「暂停」「继续」「熄灭」
- [ ] 设置页时长可选 5/10/15/20/30/45/60/90 分钟，1–240 范围钳制
- [ ] 配色选择横排 4 个迷你蜡烛，选中态明显
- [ ] 正文文字不透明度 ≥ 0.75，标题 ≥ 0.6（对比度）
- [ ] 底部按钮未被系统导航条遮挡

### 任务 10 · 打卡

- [ ] 用 `cameraPicker` 系统相机，**未申请 CAMERA 权限**
- [ ] `picker.isSupported()` 判空兜底
- [ ] 照片与视频分别能存进 `CheckInMedia` 并在 JSON 里持久化
- [ ] 取消拍摄 / 系统相机不可用 → 不崩溃，给出提示

### 任务 11 · 历史与回放

- [ ] 日历按天聚合打卡圆点，最多 3 个，颜色取该次配色
- [ ] 星期表头固定中文（周日开头）
- [ ] 回放进度条可拖动；`levels` 线性插值驱动火焰
- [ ] 倍率 1/2/4/10 可选；10× 时音频被钳制不报错
- [ ] 删除会话时同步删除音频文件
- [ ] 空列表有友好提示（不是白屏）

### 任务 12 · 合规打磨

- [x] `docs/feasibility.md` 第二节的每一项都有对应处理 → 见 `docs/appgallery-checklist.md` §一总表
- [x] 输出《上架自检对照表》→ `docs/appgallery-checklist.md`
- [x] Release 包构建成功且可安装 → 未签名 Release 包已产出（`debug:false` / `buildMode:release`）；
      **已签名包待 AGC 下发 `.cer` + `.p7b` 后由 `tools/sign-release.sh` 出**（签名不需要真机）

> 任务 12 的模拟器回归记录见 `docs/L2-TASK12.md`（全新安装 18 步全通）。
> 商店截图素材在 `harmony/store-screenshots/`（6 张 1080×1920）。

---

## 三、L2 运行验证清单

### L2a · 模拟器（主战场，你本地就能跑）

请录一段屏或截图回传，覆盖：

1. 冷启动 → 隐私弹窗出现 → 点「不同意」→ 首页可浏览（不崩、不循环弹窗）
2. 清数据重装 → 点「同意」→ 点「点燃」→ 麦克风授权弹窗 → 授权成功
3. **对着电脑麦克风说话 / 拍手** → 火苗明显抖动 + 声音强度条跳动
4. **虚拟传感器面板把设备摆成屏幕朝下** → 自动暂停 → 摆回朝上 → 自动继续
5. 点「熄灭」→ 弹打卡页 → 跳过 → 回首页
6. 历史页 → 打开一条 → 回放时火焰随包络变化 + 倍率切换生效
7. 切后台再回前台 → 状态正常

### L2b · 云调试真机（仅任务 10 与提审前回归）

AGC 控制台 `质量 > 云调试` → 申请真机（30 分钟起步，每日 24 小时免费）。

- [ ] 相机打卡：拍照 → 预览 → 保存打卡 → 历史可见打卡标记
- [ ] 相机打卡：录视频 → 预览可播放 → 保存
- [ ] 真实麦克风：录音文件可回放，音量条随真实环境声变化
- [ ] 真实翻面：手翻手机 → 自动暂停 → 翻回继续
- [ ] 提审前：完整走一遍「点燃 → 声音驱动 → 翻面暂停 → 燃尽打卡 → 历史回放 → 删除记录」

### 降级路径（模拟器上必须验通）

- [ ] 拒绝麦克风权限 → 弹「需要麦克风权限」+「去设置」，App 不崩溃
- [ ] 拒绝传感器权限 → 翻面功能静默关闭，其余功能正常
- [ ] 相机不可用（模拟器）→ 提示「当前设备不支持相机」，打卡页可正常跳过

---

## 四、我每次验收的输出格式

```
【任务 NN 验收】
L0 静态：通过 N 项 / 驳回 M 项
❌ <文件:行号> <问题> → <怎么改>
⚠️ <提醒>
L1/L2 待办：<命令或操作步骤>
结论：✅ 放行 / ❌ 驳回
```

驳回项必须包含**文件、行号、期望行为**三要素，你可以直接粘回给执行模型。
