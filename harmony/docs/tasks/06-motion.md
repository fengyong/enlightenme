# 任务 06 · 翻面检测（传感器）

**依赖**：任务 03 ｜ **产出**：`service/MotionObserver.ets`

## 必须完成

### `service/MotionObserver.ets`

- 字段：`isFaceDown: boolean`、`onFaceDownChanged?: (faceDown: boolean) => void`
- `start(): Promise<boolean>`
  1. 先检查 `ohos.permission.ACCELEROMETER` 是否已授权（`PermissionUtil.check`）；未授权则尝试 `PermissionUtil.request`；用户拒绝 → **返回 false，不抛异常**（降级为不支持自动翻面）
  2. `sensor.off(sensor.SensorId.ACCELEROMETER)`（先解绑一次，防重复订阅）
  3. `sensor.on(sensor.SensorId.ACCELEROMETER, (data: sensor.AccelerometerResponse) => {...})`
  4. 回调里按阈值判定并做**迟滞**（避免临界抖动）：

| 状态 | 条件 |
|---|---|
| 变为翻面朝下 | `data.z < -6.5` |
| 变回朝上 | `data.z > -4.0` |

  5. 状态变化时才回调 `onFaceDownChanged`（值真的变了才通知）
- `stop()`：`sensor.off(sensor.SensorId.ACCELEROMETER)`，`isFaceDown = false`

### 标定说明（必须写进交付说明）

鸿蒙加速度计的 z 轴符号约定与 iOS 的 CoreMotion **不一定相同**：

- Android/OHOS 惯例：屏幕朝上平放时 `z ≈ +9.8`，屏幕朝下时 `z ≈ -9.8`
- iOS CoreMotion `gravity.z`：屏幕朝下时为 **正值**（iOS 代码里用的是 `z > 0.85`）

因此鸿蒙版阈值取负值。**必须真机标定确认**：

```ts
// 临时调试代码，输出 z 值
sensor.on(sensor.SensorId.ACCELEROMETER, (data) => {
  console.info(`z=${data.z}`);
});
```

把手机屏幕朝上平放 5 秒、再屏幕朝下扣在桌上 5 秒，记录两个方向的 z 值。
- 若「朝下」时 z ≈ −9.8 → 保持上表阈值
- 若「朝下」时 z ≈ +9.8 → 把阈值取反为 `z > 6.5` / `z < 4.0`，并在交付说明里写明「已按真机取反」

## 禁止

- 不要在前台持续高频订阅（只用默认频率即可）。
- 不要在传感器回调里做耗时操作或直接改 UI 状态（通过回调交给上层）。
- 权限被拒时不要反复弹窗申请（一次拒绝后本会话不再申请）。

## 自检

```bash
cd harmony
grep -n "ACCELEROMETER\|6.5\|4.0\|off(" entry/src/main/ets/service/MotionObserver.ets
grep -n "ACCELEROMETER" entry/src/main/module.json5
grep -rnE "\bany\b|as any" entry/src/main/ets || true
```

## L1 编译

同前。

## L2a 模拟器（虚拟传感器可注入）

模拟器扩展菜单 → **虚拟传感器** 面板，可注入加速度/姿态/重力数据。

1. 点燃蜡烛 → 在虚拟传感器面板把 z 轴改成负值（模拟屏幕朝下）→ 应自动暂停
2. 改回正值（屏幕朝上）→ 自动继续
3. 手动点「暂停」后改姿态 → **不应** 自动恢复（手动暂停优先）
4. `hdc shell hilog | grep z=` 观察 z 值与符号方向，确认阈值方向（若相反就在交付说明里写「已按模拟器取反」）

## L2b 云调试真机（真实翻面终验）

真机上把手机实际扣在桌面 → 自动暂停；翻回 → 自动继续。这是审核员真机体验的关键路径，务必在云调试真机上过一遍。

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 06 · 翻面检测（传感器）」。

必读：
- harmony/docs/CONTRACT.md 第 3 节（MotionObserver 签名）
- harmony/docs/API-NOTES.md 第 4 节（sensor 用法与阈值）
- harmony/docs/tasks/06-motion.md

硬约束：
1. 权限被拒绝时必须降级（返回 false），绝不崩溃、绝不循环申请权限。
2. 必须 sensor.off 清理，且重复 start 不会重复订阅。
3. 判定必须带迟滞（-6.5 / -4.0），真机标定后如需取反要在交付说明里写明。
4. 禁止 any / as any；对象字面量先声明类型。

完成后输出：文件清单、关键代码、构建输出、自检输出、真机 z 值标定说明、不确定点列表。
```
