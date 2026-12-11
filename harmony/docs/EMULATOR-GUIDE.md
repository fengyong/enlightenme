# 没有真机怎么开发：模拟器 + 云调试方案

> 结论：**可以完成开发。** 鸿蒙模拟器支持虚拟麦克风与虚拟传感器，只有「相机」一项模拟器是 Mock 的，需要用 AGC 云调试（华为真实真机池，免费 24 小时）补验。

## 一、能力对照表

| 能力 | 模拟器 | AGC 云调试（真机） | 说明 |
|---|---|---|---|
| UI 布局 / ArkUI 组件 / 路由 | ✅ | ✅ | |
| Canvas 2D 绘制（本项目核心视觉） | ✅ | ✅ | 模拟器就是开发 Canvas 的主战场 |
| Preferences / 文件沙箱 / JSON | ✅ | ✅ | |
| 权限申请弹窗 / 拒绝路径 | ✅ | ✅ | 可测「拒绝后不崩溃」 |
| **麦克风采集 + 实时电平** | ✅ **虚拟麦克风**（需电脑接麦） | ✅ | AudioCapturer 在模拟器可用 |
| **加速度计 / 翻面检测** | ✅ **虚拟传感器可注入** | ✅ | 模拟器有虚拟传感器面板 |
| 摄像头拍照 | ⚠️ Mock Camera HAL | ✅ | 模拟器 `getCameraList()` 返回空，`CameraPicker` 多数情况失败 |
| 摄像头录像 | ❌ | ✅ | 必须在真机验证 |
| 息屏 / 常亮 / 真实功耗 | ⚠️ 近似 | ✅ | |
| 折叠屏 / 多形态适配 | ✅（模拟折叠屏镜像） | ✅ | 本项目只做 phone，可忽略 |
| 上架前真实设备回归 | ❌ | ✅（邀请测试，不占审核名额） | |

## 二、模拟器环境准备（macOS Apple Silicon）

### 2.1 下载 ARM 版 DevEco Studio

**必须下载 ARM 版**。x86 版在 Rosetta 下运行会导致模拟器不可用（官方明确要求 macOS(ARM) 环境）。

- 下载页：https://developer.huawei.com/consumer/cn/download/
- 需要华为开发者账号并完成实名认证（个人即可）——这是下载 SDK 与后续签名上架的前提
- 当前正式版约 26.0.0（自带 Node 24 / ohpm 26 / Hvigor 6.26 / CodeLinter 6）

### 2.2 硬件与环境要求

| 项 | 最低 | 建议 |
|---|---|---|
| 系统 | macOS 12.5+ | macOS 14+ |
| 内存 | 8 GB | 16 GB（DevEco + 模拟器 + 索引） |
| 磁盘 | 20 GB | 50 GB+（SDK + 镜像 + oh_modules 增长很快） |
| 图形 | OpenGL 4.1+ | — |
| 其它 | **不支持在虚拟机里跑模拟器** | 路径不能含中文与空格 |

### 2.3 创建模拟器

`Tools > Device Manager` → `Local Emulator` → `New Emulator` → 选设备模板（Phone）→ 下载系统镜像 → 配置内存（**建议 4 GB**）→ Finish。

存储路径：
- 模拟器实例：`~/.Huawei/Emulator/deployed`
- 系统镜像：`~/Library/Huawei/Sdk`

### 2.4 Apple Silicon 头号坑：Hypervisor not available

macOS 13.5+ 默认禁用 Hypervisor.framework，模拟器可能报 `Hypervisor not available` / `Failed to initialize HVF backend`。

**处理顺序**：

1. DevEco Studio → `Settings > DevEco Device Manager > Emulator` → 勾选 **Use Hypervisor Framework**
2. 给 DevEco Studio 与模拟器二进制完全磁盘访问权限：
   `/Applications/DevEco Studio.app/Contents/tools/emulator/qemu-darwin/hvemulator`
3. 仍失败 → 恢复模式执行 `csrutil enable --without hypervisor`，重启后重试
   （会放宽部分系统保护，仅限开发机，别在办公主系统长期开）
4. 首次启动被 Gatekeeper 拦：`xattr -d com.apple.quarantine "/Applications/DevEco Studio.app"`，或在「系统设置 > 隐私与安全性」点「仍要打开」
5. macOS 27 上若仍异常，可先用 DevEco Studio 的 **Previewer** 做纯 UI 预览，模拟器等稳定版再上

### 2.5 调试命令

```bash
hdc list targets
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b com.ord.enlightenme
hdc shell hilog | grep -i candle
hdc file recv /data/app/el2/100/base/com.ord.enlightenme/haps/entry/files/ ./out
```

## 三、模拟器上的三个硬件能力怎么用

### 3.1 虚拟麦克风（任务 04）

模拟器会把**你电脑的麦克风**透传给应用。

- 前置：MacBook 自带麦克风，或外接耳机/USB 麦；系统「系统设置 > 隐私与安全性 > 麦克风」里允许 DevEco Studio / 终端访问
- 应用侧无需改代码，`AudioCapturer` 直接工作
- 官方给模拟器的推荐流参数是 `48000Hz / 2ch / S16LE / PCM`；本项目用 `16000Hz / 1ch / S16LE`，若模拟器报参数不支持，改成 48000/2 再试（只影响参数，其余逻辑不变）
- 音量电平从 Mac 麦克风输入 → 说话时电平条应明显跳动

### 3.2 虚拟传感器（任务 06）

模拟器扩展菜单 → **虚拟传感器** 面板：

- 可模拟运动数据：加速度、陀螺仪、重力感应
- 做法：手动改 z 轴数值，或用「设备姿态/旋转」把设备摆成屏幕朝下，观察 `sensor.on(ACCELEROMETER)` 回调里的 `data.z` 是否为负
- 这正好用来验证任务 06 的阈值（`-6.5 / -4.0`）与符号方向
- 若面板只提供旋转姿态：用「翻转」把手机摆成扣桌状态，读 z 值即可

### 3.3 相机（任务 10）——模拟器不可用，走云调试

- 模拟器只有 Mock Camera HAL：`getCameraList()` 返回空数组、`createCamera` 抛 `ERROR_DEVICE_NOT_AVAILABLE`
- DevEco 5.1.0 起 Camera Kit 在模拟器上支持预览与拍照，26.0 模拟器支持虚拟相机；但**系统 `CameraPicker` 在模拟器上仍大概率失败**
- 结论：任务 10 的**拍照/录像功能以云调试真机为准**，模拟器上只验证「调用失败时不崩溃、有提示」这条降级路径

## 四、AGC 云调试（真机替代方案）

AppGallery Connect 云调试 = 华为云端真机池，浏览器远程操控真实设备。

- 入口：AGC 控制台 → `质量 > 云调试`（Quality > Cloud Debugging）
- 设备：直屏手机、折叠屏、平板、鸿蒙 PC；HarmonyOS 3.1 / 4.0 / 5.0 等版本；Pura90 系列、Pura X Max 等新机已上线
- 流程：申请设备（30 分钟 / 1 小时 / 2 小时）→ 设备初始化（约 1 分钟）→ 上传安装包 → 浏览器投屏操作 → 在线看 hilog / Shell / 录屏截屏
- 配额：**每个开发者每天 24 小时免费调试时长**；同一账号同时最多占用 2 台设备；时长不足 2 小时时可申请延长
- 这是没有自有真机时的最佳替代：麦克风、相机、传感器全是真实硬件

### 云调试使用步骤（任务 10/12 用）

1. AGC 创建项目并添加 HarmonyOS 应用（与开发者中心同一账号）
2. 准备**调试签名**的包（DevEco Build > Generate Key and CSR + 调试 Profile）
3. `Quality > Cloud Debugging` → 选设备型号 → Start debugging → 选 30 min
4. 上传 `.hap`/`.app` → 安装 → 投屏操作
5. 调试日志在线查看/导出；结束后设备自动重置

### 云测试（自动化回归）

- AGC `质量 > 云测试`：兼容、稳定性、性能、功耗、安全五类自动测试
- 免费额度：**每日 600 分钟**（限折扣机型，24 小时有效）；稳定性测试单账号每日上限 960 分钟
- 每日最多创建 100 个兼容性测试任务
- 提交包后跑一轮兼容 + 稳定性，能提前暴露闪退与卡顿（这些正是审核驳回的高频原因）

## 五、提审前的真机回归

`邀请测试`（邀请测试上限 10000 人）或 `指定设备发布`（最多 100 台设备）：

- **测试版本需审核通过才能上架**，但这不影响我们用它做提审前回归
- 用户在你的真机上安装使用 → 你收集反馈与崩溃日志
- 用「指定设备发布」还能免上架审核就装到最多 100 台设备

## 六、建议的验收节奏

| 阶段 | 环境 | 覆盖任务 |
|---|---|---|
| 主开发 | 模拟器 | 01 02 03 05 07 08 09 11（UI、渲染、状态机、存储、历史、日历） |
| 模拟器专项 | 虚拟麦克风 + 虚拟传感器 | 04（电平/录音）、06（翻面阈值与符号） |
| 真机补验 | AGC 云调试（每天 24h 免费） | 04 06 10（真实麦克风、真实传感器、拍照录像） |
| 提审前 | 云测试 + 邀请测试 | 12（兼容性、稳定性、无崩溃无卡顿） |

### 三个能力的降级要求（写进代码）

1. **麦克风不可用**（权限拒绝 / 采集失败）→ 提示「需要麦克风权限」并给「去设置」，App 仍可浏览
2. **传感器不可用**（权限拒绝 / 无传感器）→ 静默关闭「翻面自动续燃」，其余功能照常
3. **相机不可用**（模拟器 / 无相机 / 用户取消）→ 提示「当前设备不支持相机」，打卡页可正常跳过

这三条降级路径**必须在模拟器上先验通**，这样即使后续没有真机，App 也不会在异常环境崩溃——这本身就是审核看重的稳定性。
