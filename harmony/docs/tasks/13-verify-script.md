# 任务 13 · 自动化验收脚本（交给执行模型，一次性交付）

**依赖**：任务 02 ｜ **产出**：`harmony/tools/verify.py`

> 这个任务**只写脚本，不碰业务代码**。目的是让验收方每次能一条命令跑完全部红线检查，
> 避免人工逐条 grep 消耗时间，也避免漏检。

## 一、脚本规格

### 位置与运行方式

```bash
cd /Users/ola/github-fengyong/enlightenme
python3 harmony/tools/verify.py            # 全量检查
python3 harmony/tools/verify.py --quiet    # 只输出失败项
```

- Python 3 标准库即可，**不装任何第三方包**（不��� numpy/pytest）
- 脚本必须能在仓库任意位置运行（自己按脚本路径推导仓库根，不依赖 cwd）
- **只读**：脚本不得修改、删除、格式化任何文件

### 输出格式

```
声波蜡烛 · 鸿蒙版验收自检
─────────────────────────────
[PASS] G1  文件树与契约一致
[FAIL] G5  权限集合不符合契约
         实际：ohos.permission.CAMERA
         期望：ohos.permission.MICROPHONE, ohos.permission.ACCELEROMETER
         位置：harmony/entry/src/main/module.json5:20
...
─────────────────────────────
结果：12 项通过，1 项失败
```

- 退出码：全部通过 = 0；有失败 = 1
- 每个检查项有编号（与 `ACCEPTANCE.md` 的编号一致），失败时必须给出**文件:行号**

### 必查项（编号与 `ACCEPTANCE.md` 对齐）

| 编号 | 检查内容 | 判定方式 |
|---|---|---|
| G1 | 文件树：`model/` `service/` `viewmodel/` `component/` `pages/` 下应有的文件都存在 | 按 `CONTRACT.md` 第 1 节的清单逐个 `os.path.exists` |
| G2 | `entry/oh-package.json5` 的 `dependencies` 为空 | 解析 JSON5（去掉注释后用 `json.loads`），断言 `dependencies == {}` |
| G3 | 无网络调用 | 正则搜 `http://`、`https://`（**排除** `privacy-policy.html` 这类文档链接）、`fetch(`、`@ohos.net.http`、`createHttp()` |
| G4 | 无 `any` / `as any` | 正则 `\bany\b`、`as any`（排除注释行） |
| G5 | 权限集合严格等于 `{MICROPHONE, ACCELEROMETER}` | 解析 `module.json5` 的 `requestPermissions`，比对集合；同时检查每项都有 `reason` 与 `usedScene` |
| G6 | 无其它平台名 | 正则 `iOS`、`iPhone`、`App Store`、`Android`、`安卓`（排除注释与 docs 目录） |
| G7 | 无脏文案 | 正则 `ord暂停`、`吾乃贤者` |
| G8 | 定时器/采集器清理 | 每个 `setInterval` 都要有对应的 `clearInterval`；`sensor.on` 要有 `sensor.off`；`capturer.on('readData'` 要有 `off('readData'` |
| G9 | 无未捕获的 `Object` 类型 | 正则 `:\s*Object\b`、`as Object` |
| G13 | `main_pages.json` 里列出的页面都存在 | 逐个检查 `pages/X.ets` 文件存在 |
| G14 | 工程根三件套存在 | `build-profile.json5`、`hvigorfile.ts`、`oh-package.json5` |
| W1 | 任务书条目抽查 | 读 `harmony/docs/tasks/` 下每个任务书的「必须完成」章节，统计其中的代码关键词是否在 `entry/src/main/ets` 中出现（**只做关键词提示，不做判定**，输出为 INFO） |
| W2 | 无占位实现 | 正则 `TODO`、`待实现`、`暂不支持`、`先不`、`简化版`（排除 `TODO(待确认)` 这种约定的标记，但要单独列出） |
| W4 | 关键文件行数下限 | `CandleCanvas.ets ≥ 400`、`CandleMath.ets ≥ 80`、`CandlePalette.ets ≥ 100`、`CandleViewModel.ets ≥ 200`（文件不存在时记为「待创建」而不是失败） |
| W5 | 配色 40 组逐值比对 | **复用验收方用过的算法**：从 `EnlightenMe/Models/CandlePalette.swift` 提取每个 `static let X = CandlePalette(...)` 块里的 `rgb(a, b, c)` 序列；从 `harmony/entry/src/main/ets/model/CandlePalette.ets` 提取每个 `new CandlePalette('id', ...)` 块里的序列；按 id 比对，4 套各 10 组必须完全相等 |
| P1 | 权限 reason 字符串真实存在 | `module.json5` 里 `$string:xxx` 引用的 key 必须在 `entry/src/main/resources/base/element/string.json` 中存在 |

### 额外要求

1. 脚本顶部写一段 docstring，说明用途、怎么跑、退出码含义
2. 每个检查项写成独立函数，主函数汇总输出；**单文件不超过 400 行**
3. 解析 json5 的实现要稳：去掉 `//` 行注释与 `/* */` 块注释后交给 `json.loads`；若解析失败，该项判 FAIL 并打印原始错误，**不要让脚本崩掉**
4. 扫描范围默认是 `harmony/entry/src/main/ets`（代码）+ `harmony/entry/src/main/module.json5` 等配置文件，**不要扫 `harmony/docs`**（文档里会出现 iOS 等词）
5. 忽略 `harmony/entry/build/`、`harmony/.hvigor/`、`harmony/oh_modules/` 目录

## 二、验收标准

```bash
cd /Users/ola/github-fengyong/enlightenme
python3 harmony/tools/verify.py; echo "退出码=$?"
```

- 退出码为 0（当前工程应全过）
- 故意破坏一处后脚本能报 FAIL 并指出文件:行号（例如把 `module.json5` 里加一条 `ohos.permission.CAMERA` 看它是否报错，然后撤销）
- 脚本本身不修改任何文件（跑完后 `git status` 无变化）

## 三、可粘贴给执行模型的提示词

```
你负责写一个自动化验收脚本，只写脚本，不改任何业务代码。

必读：
- harmony/docs/tasks/13-verify-script.md   （完整规格，照着实现）
- harmony/docs/ACCEPTANCE.md              （检查项编号与语义）
- harmony/docs/CONTRACT.md                （文件清单与契约）

要求：
- Python 3 标准库，不装任何第三方包
- 只读脚本：不得修改、删除、格式化任何文件
- 解析 json5 要容错（去注释后 json.loads），解析失败要报 FAIL 而不是崩
- 输出格式与编号严格按任务书；有失败时退出码 1，全过退出码 0
- 扫描范围排除 harmony/docs、harmony/entry/build、harmony/.hvigor、harmony/oh_modules
- W5 的配色比对要真正逐值比较 4 套 × 10 组，不是数个数

完成后：
1. 运行 python3 harmony/tools/verify.py，贴真实输出
2. 做一次「故意破坏」自测并贴输出（加一条 CAMERA 权限 → 报 FAIL → 撤销）
3. git add harmony && git commit -m "feat(harmony): task-13 verify script"
4. 按格式输出交付说明
```
