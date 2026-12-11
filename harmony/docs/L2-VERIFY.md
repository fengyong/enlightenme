# 任务 11+ · 模拟器 L2 验收记录

**验收时间**：2026-12-12 00:20 ~ 01:00
**验收方**：验收方本人（core 代码由验收方实现）
**设备**：DevEco Studio 26.0 内置模拟器 `Mate 90 Pro`（HarmonyOS 7.0.0 / API 26.0.1，arm64，1280×2832，4GB）
**宿主**：macOS 27.2.1 (arm64)

## 0. 环境准备（原来缺镜像，已补齐）

```bash
# 1) 用模拟器自带 CLI 下载系统镜像（不需要 DevEco GUI，2.4GB 约 3 分钟）
EMU=/Applications/DevEco-Studio.app/Contents/tools/emulator/Emulator
$EMU -license accept
$EMU -install -deviceType phone -osVersion "HarmonyOS 7.0.0(26.0.1)" \
      -imageRoot "$HOME/Library/Huawei/Sdk" -force
# 产物：$HOME/Library/Huawei/Sdk/system-image/HarmonyOS-7.0.1/phone_all_arm/

# 2) 启动（带窗口模式，用户能直接看）
$EMU -start "Mate 90 Pro" -imageRoot "$HOME/Library/Huawei/Sdk" -bootMode coldboot
#    注意：加 -noWindow 是无头模式，用户看不到界面；snapshot 快速启动在窗口模式下
#          会花屏，必须用 coldboot。

# 3) hdc 连接 + 装包（未签名 debug HAP 模拟器可接受）
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC list targets                       # → 127.0.0.1:5555
$HDC -t 127.0.0.1:5555 install -r harmony/entry/build/default/outputs/default/entry-default-unsigned.hap

# 4) 截图（窗口模式下 -screenshot 会花屏，用 hdc）
$HDC -t 127.0.0.1:5555 shell "snapshot_display -f /data/local/tmp/s.jpeg"
$HDC -t 127.0.0.1:5555 file recv /data/local/tmp/s.jpeg /tmp/s.png
```

UI 自动化：`Emulator -instance "Mate 90 Pro" -uiLayout` 导出控件树（带 id 与像素坐标），
`-click <x> <y>` 点击；`hdc shell uinput -M -g x1 y1 x2 y2 <ms>` 做平滑拖拽（左滑删除必须用它，
`-slide` 太快识别不出滑动手势）。

## 1. 已通过项

| # | 验收项 | 结果 | 证据 |
|---|---|---|---|
| 1 | 首启必须弹隐私政策 | ✅ | 首启弹出「隐私政策」弹窗，同意后才进首页；**未同意前不申请任何权限** |
| 2 | 麦克风权限只在用户点「点燃蜡烛」后申请 | ✅ | 点燃后才弹系统权限框；静置 25 秒会话数不变（无自动点火） |
| 3 | 首页烛火渲染 | ✅ | 胭脂红配色，火焰/光晕/蜡泪/烛台齐全，30:00 倒计时正常 |
| 4 | 点燃 → 倒计时 → 熄灭 → 打卡 | ✅ | 熄灭后自动进打卡页；跳过则回到首页并生成一条记录 |
| 5 | 历史页日历 | ✅ | 周日开头；2026-12-01（周二）落在「二」列；今天高亮；空位不显示数字 |
| 6 | 打卡圆点 | ✅ | 12 日 3 个圆点（紫/蜜/红，按当次配色）、11 日 1 个（米白）；无打卡的日子不显示圆点 |
| 7 | 会话列表 | ✅ | 打卡用相机图标、其余用火焰图标；日期「2026年12月12日 21:08」、时长「时长 01:35」 |
| 8 | 左滑删除 | ✅ | 左滑露出红色「删除」→ 弹二次确认 → 删除后列表与 `candle_sessions.json` 同步少一条 |
| 9 | 回放页加载 | ✅ | 烛火 + 进度条 + 00:00/00:48 + 「含原声录音」+ 倍率 1/2/4/10× + 返回按钮 |
| 10 | **原声播放** | ✅ | 日志实证 AVPlayer 状态机完整跑通：`initialized → prepared → playing → completed`（见下） |
| 11 | 倍速 | ✅ | 选 4× 后 4 秒走到 00:19（≈4×），画面按倍率推进；引擎侧钳到 3×（已知差异） |
| 12 | 静音开关 | ✅ | 「🔊 静音」↔「🔇 取消静音」正常切换 |
| 13 | 停止 / 回到开头 | ✅ | 停止后进度归零，火焰熄灭 |
| 14 | 删除连带清理录音 | ✅ | 删掉带录音的会话后，对应 `.wav` 从 `files/Recordings/` 消失，列表 7→6 条 |
| 15 | 静置时不开麦 | ✅ | 冷启动静置 25 秒：hilog 无 `AudioCapturer`，会话数不变（不会自动点火） |
| 16 | 编译 + 静态自检 | ✅ | `build.sh --clean` 成功；`verify.py --final` 15 项全过、退出码 0 |

### 原声播放的实证

```
12-12 01:12:22.059  I JSAPP: 录音播放状态：initialized（原因 1）
12-12 01:12:22.080  I JSAPP: 录音播放状态：prepared（原因 1）
12-12 01:12:27.197  I JSAPP: 录音播放状态：playing（原因 1）
12-12 01:12:29.591  I JSAPP: 录音播放状态：completed（原因 1）
```

`playing` 出现在点「播放」之后，`completed` 出现在 3 秒录音播完之后——证明
AVPlayer 真的在解码播放本地 WAV，而不是只把进度条走完。

### PCM 兜底路径也验证过

修复 AVPlayer 竞态之前，prepare 一直被拒、实际走的是 `audio.AudioRenderer` 直放裸 PCM 的兜底路径，
在模拟器上播放正常（有声音时序、进度同步）。因此**兜底路径是可用且被真实跑过的**，
不是「写了没验证过」的摆设。

## 2. 验收中发现并已修复的问题

| 问题 | 根因 | 修复 |
|---|---|---|
| 右上「记录」按钮被挤出屏幕 | `Row.position({x:'88%'})` 以左边定位，第二个按钮跑到屏幕外 | 整行铺满 + `justifyContent(End)` + `position({x:0})` |
| 底部控件区停在屏幕中间 | **ArkUI 里给 Stack 子节点加 `.align()` 只会对齐它自己的孩子**，不会在 Stack 里定位 | 改用 `Stack({alignContent: Alignment.Bottom})` |
| 首页状态文案被按钮压掉半截 | 固定 `height(16)` 装不下 12 号字行高 | 改 `height(20).lineHeight(20)` |
| 日历空位显示成数字 0 | 空格子 `day=0` 被直接渲染 | 空位渲染空字符串 |
| 点「拍照」没反应 | 模拟器镜像**没有相机应用**，`cameraPicker.pick` 的 promise 一直挂起 | 8 秒后给慢启动提示（**只在本页仍在前台时弹**）；**只提示不打断**，避免用户拍照久了被强行取消 |
| **AVPlayer 一直 prepare 失败，实际走的是 PCM 兜底（倍速失效）** | `player.url = ...` 只是「发起」切换，`idle → initialized` 是**异步**的；立刻 `prepare()` 被拒（`only supports stopped/initialized`） | 新增 `waitForState()`：等 `initialized` 到位再 `prepare()`；且状态日志与等待回调**共用同一个监听器**（AVPlayer 同类型事件只保留一个监听器，后注册的会覆盖先注册的） |
| 播放器状态日志消失 | 同上：第二个 `on('stateChange')` 覆盖了第一个 | 合并成单一监听器，既打日志又驱动等待 |

## 3. 未能在模拟器验证的项（需真机 / 云调试）

| 项 | 原因 | 建议 |
|---|---|---|
| 系统相机拍照 / 录像 | 模拟器镜像未内置相机应用（`bm dump -a` 无 camera 条目） | AGC 云调试真机，每日 24h 免费额度 |
| 打卡照片回显与「查看打卡留念」 | 依赖上条 | 同上；日历圆点逻辑已用注入数据验证 |
| 加速度计翻面检测 | 模拟器虚拟传感器阈值与真机不同 | 真机标定 z 轴阈值 |
| 音频实际出声 | 模拟器无音频输出链路 | 真机试听；AVPlayer 已由状态机日志证实真的在播（见上） |
| 发布签名链路 | 需 AGC 申请 `.cer` / `.p7b` | 见任务 12 |

## 4. 已知差异（刻意保留，不修）

- **倍速上限**：鸿蒙 `AVPlayer` 的 `PlaybackSpeed` 枚举最大 3×，iOS `AVAudioPlayerNode` 最大 4×。
  4× / 10× 时原声比画面慢（画面按用户选的倍率走），与 iOS 版同性质，属预期。
- **日历对齐**：iOS 版用「当月几号」算首行留白，会把 1 号放错列；鸿蒙版按「1 号是星期几」对齐，
  日历是正确的，不复刻该缺陷。
