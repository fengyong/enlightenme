# 任务 12 · 模拟器 L2 走查记录（合规回归 + 全流程取证）

**走查时间**：2026-12-12 01:26 ~ 01:36
**设备**：DevEco Studio 26.0 内置模拟器 `Mate 90 Pro`（HarmonyOS 7.0.0 / API 26.0.1，arm64，1280×2832，4GB）
**包**：任务 12 修改后的 `entry-default-unsigned.hap`（全新安装）

> 本文只记录**任务 12 这次改动之后**的回归结果。任务 11 的 16 项基础验收见 `L2-VERIFY.md`。

---

## 一、任务 12 的改动清单与对应验证

| # | 改动 | 验证方式 | 结果 |
|---|---|---|---|
| 1 | 隐私弹窗链接改指鸿蒙专用政策页 | 全新安装 → 首启 → 点「完整隐私政策」 | ✅ 页面 HTTP 200，文案与弹窗逐条对齐 |
| 2 | 隐私弹窗相机文案补充「不申请相机权限」 | 截图 | ✅ 见 §2 首启截图 |
| 3 | 火苗渐弱 `setTimeout` 页面销毁时清理 | 代码走查 + 全流程无异常 | ✅ |
| 4 | 左滑露出的「删除」按钮加 `.onClick` | 左滑 → 点删除 → 二次确认 → 删除 | ✅ 修复前点按钮无反应（已记为缺陷） |
| 5 | 文字对比度检查脚本化 | `python3 harmony/tools/check-contrast.py` | ✅ 18 组配对全过 |
| 6 | 离线签名链路 | `./tools/gen-signing.sh` + `./tools/sign-release.sh` 前置校验 | ✅ 密钥库+CSR 已生成；签名需 AGC 的 `.cer`/`.p7b` |

---

## 二、首启隐私弹窗

- 全新安装 → 冷启动 → **立即弹出**「隐私政策」自绘弹窗（不等用户任何操作）
- 「同意并继续」/「不同意」两条路径都在
- **点「不同意」→ 弹窗消失，首页只剩一个「同意隐私政策」按钮，页面上根本不存在「点燃蜡烛」**
- **强制停止并重启 App → 不再弹窗**（`privacyAsked` 与 `privacyAccepted` 分开存的效果）
- 未同意时点「同意隐私政策」→ 弹窗**会重现**（用户主动触发，不是循环弹窗）；同意后按钮变回「点燃蜡烛」
- **未同意前不申请任何权限**：此时页面上没有「点燃蜡烛」可点，
  即使强行走 `ignite()`，`CandleViewModel.ets:126-138` 与 `MotionObserver.ets:42-55` 两道门都会直接 return

> 依据：`Index.ets:61-75`（`showPrivacyGate = !accepted && !asked`）、
> `PrivacyStore.ets:54-84`（accept / decline 分开写两个标记，decline **显式写 false**）、
> `Index.ets` 的 `controlBar()`（未同意时只渲染「同意隐私政策」按钮）、
> `CandleViewModel.ets:126-138`（未同意直接 return，不申请权限）、
> `MotionObserver.ets:42-55`（加速度计那一道门）。

### 本次发现并修掉的一个真问题

第一次跑「不同意 → 点燃蜡烛」时，系统麦克风授权框**弹了出来**。
排查后确认是**上一轮安装的残留数据**：`uninstall` 没有清掉 `preferences`，
`privacyAccepted=true` 被带进了新安装。

修复方式不是「再跑一遍验证」，而是把门控改成**结构性**的：

| 改动 | 位置 |
|---|---|
| 未同意时首页**不渲染**「点燃蜡烛」，只渲染「同意隐私政策」 | `Index.ets` `controlBar()` |
| 未同意时状态文案改成「请先同意隐私政策」 | `Index.ets` `statusCaption()` |
| `decline()` **显式**写 `privacyAccepted=false`，不再依赖「键不存在」 | `PrivacyStore.ets` |
| 加速度计权限申请也加隐私门控（双保险） | `MotionObserver.ets` `start()` |

复测：全新安装 → 不同意 → 首页只有「同意隐私政策」，
设备上 `preferences` 内容为
`<bool key="privacyAccepted" value="false"/><bool key="privacyAsked" value="true"/>`，
**任何路径都弹不出麦克风授权框**。

---

## 三、全流程 18 步走查（全新安装）

| # | 步骤 | 结果 | 证据 |
|---|---|---|---|
| 1 | 卸载重装 → 冷启动 | ✅ | 首启即弹隐私窗 |
| 2 | 点「同意并继续」 | ✅ | 进入首页，30:00 |
| 3 | 点「点燃蜡烛」 | ✅ | **系统麦克风授权框弹出**，且弹框里显示的就是 `module.json5` 里的 reason 文案「用于感知环境音量以驱动烛火，并录制燃烧过程的声音。」 |
| 4 | 点「允许」 | ✅ | 进入燃烧态，倒计时 29:56 |
| 5 | 烛火渲染 | ✅ | 三层火焰 + 蓝色焰心底 + 蜡泪 + 烛台金边 + 暖光晕，实时动画 |
| 6 | 抓 12 帧连续截图 | ✅ | 火焰区域裁切后 12 帧的 MD5 **两两不同**；第 1/5/9 帧并排可见焰形与倾斜明显不同 → 证明是实时绘制而非贴图 |
| 7 | 点「设置」 | ✅ | 时长卡片 + 4 套迷你蜡烛 |
| 8 | 切「桑葚紫」 | ✅ | 蜡体变色，火焰与光晕仍是暖色 |
| 9 | 点「完成」返回 | ✅ | **倒计时从 29:56 继续走到 29:34**（走了 22 秒真实时间）→ 证明 `Index.aboutToDisappear()` 没有在 `router.pushUrl` 时被触发，**返回后麦克风与倒计时都还在正常工作** |
| 10 | 点「熄灭」 | ✅ | 自动跳转打卡页 |
| 11 | 点「拍照」 | ✅ 降级 | 模拟器无相机应用，8 秒后提示「系统相机启动较慢；若长时间无响应，可返回后重试」，**只提示不打断** |
| 12 | 点「跳过」 | ✅ | 回到首页，复位 30:00 |
| 13 | 点「记录」 | ✅ | 历史页，日历**周日开头**，2026-12-01 落在「二」列（周二），12 日高亮 |
| 14 | 点会话行 → 回放页 | ✅ | 00:00 / 00:35、「含原声录音」、倍率 1/2/4/10×、🔊 静音 |
| 15 | 点「播放」 | ✅ | AVPlayer 状态机实证：`initialized → prepared → playing → paused`（hilog） |
| 16 | 切 4× | ✅ | 3 秒走到 00:18（≈4×） |
| 17 | 左滑 → 点「删除」 | ✅ | 二次确认弹窗「删除这条记录？」→ 确认后列表清空、`candle_sessions.json` 变成 `[]`、`Recordings/` 下 1.1MB 的 `.wav` 被删除、空状态显示「暂无记录」 |
| 18 | 底部按钮避让导航条 | ✅ | 控件树实测：「点燃蜡烛」底边 y=2692，系统导航条区域从 y≈2778 开始（数值取自 `snapshot_display` 截图与控件树量取），**按钮未被遮挡** |

---

## 四、A3 三项的实测数据

| 项 | 判据 | 实测 | 结论 |
|---|---|---|---|
| 冷启动到首页 | ≤ 2 秒（首屏不做重活） | `aa start` 发起 → 系统 `NotifyCompleteFirstFrameDrawing` = **0.238 秒**（ArkCompiler 报 `app cold start just finished` 在 2.09 秒，是 ArkTS 运行时后台收尾，不影响首帧） | ✅ |
| 切后台再回前台 | 倒计时要按时间戳重算，不能靠累加 | 点燃后 29:57（墙钟 01:57:29）→ 按 Home 切后台 40 秒 → 切回 29:09（墙钟 01:58:17）。**实耗 48 秒，倒计时正好减 48 秒**，燃烧态与麦克风采集都还在 | ✅ |
| 退出页面清理资源 | 定时器 / 传感器 / 播放器都要停 | `Index.aboutToDisappear` → `vm.dispose()`（停倒计时 + 释放麦克风 + 停传感器）；`Playback.aboutToDisappear` → `engine.dispose()`（释放 AVPlayer / AudioRenderer）；`CandleCanvas.aboutToDisappear` → `renderer.dispose()`；火苗渐弱的 `setTimeout` 本轮也补了清理 | ✅ |

> 后台恢复为什么能对上：`CandleViewModel.tick()` 每 500ms 用 `Date.now() - burnStartMs` 重算剩余时间，
> 暂停时长在 `resume()` 里补回 `burnStartMs`。后台期间定时器被系统节流甚至停掉，
> 回来后一拍就按真实时间戳纠正，不会累积漂移。

---

## 五、素材产出

- **全流程视频**：`harmony/docs/assets/l2-task12-flow.mp4`（由 32 张 1280×2832 截图按时间轴合成，720×1593 / 12fps）
- **商店截图**：`harmony/store-screenshots/` 6 张 1080×1920 JPEG

---

## 六、本次仍未闭环的项（需真机 / 云调试）

| 项 | 原因 | 建议 |
|---|---|---|
| 相机拍照 / 录像 / 回显 | 模拟器镜像未内置相机应用（`bm dump -a` 无 camera 条目） | AGC 云调试真机，每日 24h 免费额度 |
| 真实麦克风出声、音量条随环境声变化 | 模拟器无音频输入/输出链路 | 同上；AVPlayer 已由状态机日志证实真的在解码播放 |
| 加速度计翻面自动暂停 / 翻回自动继续 | 模拟器虚拟传感器阈值与真机不同，CLI 也无传感器注入能力（`Emulator -h` 无 sensor 相关参数） | 真机标定 z 轴阈值；代码阈值 `z < -6.5` / `z > -4.0` |
| 「燃尽打卡」的完整自动触发 | 最短可选时长 5 分钟，本次用「熄灭」走到打卡页 | 真机回归时设 5 分钟让它自然燃尽 |

> 模拟器 CLI 不支持注入传感器数据（`Emulator -h` 中无 sensor/gyro/accel 参数），
> 设备端也没有 `screenrecord` 可用，故本次「录屏」以截图序列合成 MP4 的形式交付。

---

## 七、复现命令

```bash
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
T=127.0.0.1:5555
cd harmony
./tools/build.sh
$HDC -t $T uninstall com.ord.enlightenme
$HDC -t $T install -r entry/build/default/outputs/default/entry-default-unsigned.hap
$HDC -t $T shell aa start -a EntryAbility -b com.ord.enlightenme

# 截图
$HDC -t $T shell "snapshot_display -f /data/local/tmp/s.jpeg"
$HDC -t $T file recv /data/local/tmp/s.jpeg /tmp/s.png

# 控件树 / 点击
/Applications/DevEco-Studio.app/Contents/tools/emulator/Emulator -instance "Mate 90 Pro" -uiLayout
$HDC -t $T shell "uitest uiInput click 640 2149"     # 比 Emulator -click 可靠
$HDC -t $T shell "uinput -M -g 1100 1410 650 1410 600"  # 左滑（必须用平滑拖拽）
```
