# 任务 09 · 首页与设置页

**依赖**：任务 07、08 ｜ **产出**：`pages/Index.ets`、`pages/BurnSettings.ets`

## 必须完成

### `pages/Index.ets`

结构与 iOS `EnlightenMe/Views/HomeView.swift` 对齐：

- 全屏 `Stack`：
  - 底层：`CandleCanvas`（全屏铺满，`bottomReserve` = 底部控件高度 + 安全区底部，`topReserve` = 安全区顶部 + 40）
  - 顶层：底部控件区（`Column`，`justifyContent: FlexAlign.End`）
- 底部控件区顺序（**顺序不能变**）：
  1. 声音强度条：高度 6 的圆角条，背景 `rgba(255,255,255,0.12)`，前景黄→橙渐变，宽度 = `level * 100%`
  2. 状态区：倒计时（等宽数字，橙色 `#FF9500`）+ 状态文案
     - 空闲：`MM:00` + 「轻触点燃，烛光将随声音摇曳」
     - 燃烧中：剩余时间 `MM:SS`；文案在翻面时为「已翻面 · 翻回手机继续」，暂停时为「已暂停」，正常燃烧时为**空字符串但保留高度**
  3. 按钮区：
     - 空闲：一个通栏按钮「点燃蜡烛」（带火焰图标或纯文字）
     - 燃烧中：两个并排按钮「暂停 / 继续」「熄灭」
- 右上角两个图标按钮：设置、记录（跳 `pages/BurnSettings` / `pages/History`）
- 左滑/右滑切换配色（`gesture` 或 `onTouch` 判方向，横向位移 > 40 且大于纵向位移）
- 倒计时文案使用等宽数字（`fontFamily: 'HarmonyOS Sans'`，避免跳动；可用 `.fontFeatureSettings` 或固定宽度容器）
- 点火 → `vm.ignite()`；火苗渐弱熄灭：`isFlameDying = true` → 1.2 秒后 `vm.extinguish()`
- 权限被拒 → 弹窗「需要麦克风权限」+「去设置 / 取消」，去设置走 `PermissionUtil.openAppSettings`

### `pages/BurnSettings.ets`

> 创建页面后，**必须**把 `pages/BurnSettings` 加进 `entry/src/main/resources/base/profile/main_pages.json` 的 `src` 数组。

- 顶部标题「设置」
- 第一块：燃烧时长选择（5/10/15/20/30/45/60/90 分钟），用 `Slider` + `step` 或 `Picker` 滚轮，选中即生效
- 第二块：蜡烛颜色，4 个迷你蜡烛横排（`MiniCandle`），选中态高亮，下方显示配色名
- 底部说明文字：「左右滑动切换蜡烛；只改变蜡体颜色，火焰与光晕保持真实的烛火暖色。」
- 燃烧中修改时长：显示提示「正在燃烧中，时长修改将在下次点燃时生效；颜色随时可换。」
- 「完成」按钮返回

### 视觉与合规（会被审核检查）

- 背景 `#000000`；主色 `#FF9500`
- **正文文字与背景对比度 ≥ 4.5:1，标题/图标 ≥ 3:1**
  - ⚠️ iOS 版用了 `white.opacity(0.35)` 的星期表头和 `opacity(0.5)` 的说明文字，**鸿蒙版要提高**：
    - 说明文字用 `rgba(255,255,255,0.75)` 或更亮
    - 标题至少 `rgba(255,255,255,0.85)`
- 底部按钮必须落在系统导航条之上（不要 `expandSafeArea` 到 BOTTOM）
- 按钮文案：`点燃蜡烛`、`暂停`、`继续`、`熄灭`（**禁止**「ord暂停」「吾乃贤者」）

## 禁止

- 不要用系统 AlertDialog 做权限提示（用自定义弹窗）。
- 不要出现 `iOS` 等其它平台名称。
- 不要把 `burnMinutes` 范围放开到 240 以外（钳制 1..240）。

## 自检

```bash
cd harmony
grep -n "点燃蜡烛\|暂停\|继续\|熄灭" entry/src/main/ets/pages/Index.ets
grep -rn "ord暂停\|吾乃贤者\|iOS\|iPhone" entry/src/main/ets || true
grep -n "rgba(255,255,255" entry/src/main/ets/pages/Index.ets entry/src/main/ets/pages/BurnSettings.ets
grep -rn "expandSafeArea" entry/src/main/ets || true
```

## L1 编译

同前。

## L2 真机

- 首页视觉与 iOS 接近（烛火位置、控件排布）
- 点燃 → 倒计时走 → 暂停/继续/熄灭都工作
- 左右滑动换色生效且写入 Preferences
- 设置页改时长 → 回到首页倒计时初始值更新
- 底部按钮不被导航条遮挡

---

## 可粘贴给执行模型的提示词

```
你是一个只会用 ArkTS/ArkUI 写 HarmonyOS 应用的开发助手。请实现「任务 09 · 首页与设置页」。

必读：
- harmony/docs/CONTRACT.md 第 5、7 节（页面职责与文案规范）
- harmony/docs/API-NOTES.md 第 9 节（页面与窗口）
- harmony/docs/tasks/09-home-settings.md
- 参照实现：EnlightenMe/Views/HomeView.swift、BurnSettingsView.swift

硬约束：
1. 控件顺序必须是：声音强度条 → 倒计时与状态文案 → 按钮区。
2. 燃烧中状态文案为空时要保留高度（用固定高度容器），避免暂停时蜡烛跳位。
3. 文字对比度：正文不低于 rgba(255,255,255,0.75)，标题不低于 0.85，主色 #FF9500。
4. 底部按钮不得被系统导航条遮挡（不要 expandSafeArea 到 BOTTOM）。
5. 文案只用：点燃蜡烛 / 暂停 / 继续 / 熄灭 / 设置 / 回放记录。
6. 禁止 any / as any；对象字面量先声明类型。

完成后输出：文件清单、关键代码、构建输出、自检输出、不确定点列表。
```
