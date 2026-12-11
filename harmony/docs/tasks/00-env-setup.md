# 任务 00 · 环境安装与验证（一次性）

**依赖**：无 ｜ **产出**：能编译出 HAP 的本机环境

> 这一步做错，后面每一轮都卡住：**x86 版 IDE 装错、SDK 版本与工程声明不一致、hvigor 版本对不上**，三者任一都会让 `assembleHap` 直接失败，而报错信息往往看不出根因。
>
> 版本号会随时间变化，**以官网下载页与 IDE 实际显示为准**，本文只给判断规则。

## 一、下载

1. 打开 https://developer.huawei.com/consumer/cn/download/
2. 需要**华为开发者账号**（免费注册）；**完成实名认证**（个人即可）才能下载 SDK 与后续签名上架
3. DevEco Studio 下载页提供多个版本与多种系统包：
   - **本机是 Apple Silicon（arm64）→ 必须选 macOS ARM 包**
   - ⚠️ 选了 x86 包，在 Rosetta 下运行会导致**模拟器不可用**（IDE 能开、模拟器起不来）
   - 选官网标注的最新正式版（Release），不要选 Beta/Beta1（模拟器镜像与签名工具链不稳定）

## 二、安装

1. 安装到默认路径 `/Applications/DevEco Studio.app`（路径**不能含中文与空格**，hvigor/hdc 对路径敏感）
2. 首次启动若被 Gatekeeper 拦截：

```bash
xattr -d com.apple.quarantine "/Applications/DevEco Studio.app"
```

或「系统设置 > 隐私与安全性 > 仍要打开」
3. IDE 自带 JDK（JBR），**不需要**另外装 Java；但命令行跑 `hvigorw` 需要指到它：

```bash
export JAVA_HOME="/Applications/DevEco Studio.app/Contents/jbr/Contents/Home"
```

4. 若双击无反应或报 `Library not loaded: @rpath/libjvm.dylib`：说明装成了 x86 包或 JDK 不匹配 → 重装 ARM 包

## 三、SDK 与工程版本对齐（最容易踩的坑）

IDE 首次启动会引导安装 SDK（SDK Manager）。本工程里写死了版本号，**必须与实际安装的 SDK 对齐**：

| 工程文件 | 字段 | 规则 |
|---|---|---|
| `harmony/build-profile.json5` | `products[0].compatibleSdkVersion` | 填**你实际安装的最低 API**（例：`5.0.0(12)` = HarmonyOS 5.0） |
| `harmony/build-profile.json5` | `products[0].runtimeOS` | 必须是 `"HarmonyOS"` |
| `harmony/entry/build-profile.json5` | `targets[0].runtimeOS` | 必须是 `"HarmonyOS"` |
| `harmony/oh-package.json5` | `devDependencies.@ohos/hvigor` | 版本号必须与 IDE 自带的 Hvigor 大版本一致 |

**大版本对应关系**（会变，以 IDE 的 `Help > About` 显示为准）：

| DevEco Studio | Hvigor / ohpm |
|---|---|
| 5.0.x | 5.0.x |
| 6.x | 6.x |
| 26.x | 6.26.x |

对齐动作（**先查 IDE 版本，再改这两个文件**）：

```bash
# 看 IDE 自带工具版本
cat "/Applications/DevEco Studio.app/Contents/tools/hvigor/bin/hvigor-config.json" 2>/dev/null | head -20
ls "/Applications/DevEco Studio.app/Contents/tools" | head -20
```

然后改：

1. `harmony/oh-package.json5` 的 `devDependencies` 两个版本号 → 与 IDE 自带一致
2. `harmony/build-profile.json5` 的 `compatibleSdkVersion` → 与 SDK Manager 里已安装的 API 一致
   - 若只装了 HarmonyOS 6.x 的 API（20/23），就把它改成对应值，`compileSdkVersion` 用最高已装 API
   - 若 SDK Manager 能装旧版，直接装 API 12，工程文件就不用动

3. 改完必须**重新**拉一次依赖：

```bash
cd /Users/ola/github-fengyong/enlightenme/harmony
ohpm install
```

> `ohpm install` 失败多半是网络/代理问题（ohpm 走华为 npm 源），不是工程问题。

## 四、编译验证（必须跑到这一步）

```bash
cd /Users/ola/github-fengyong/enlightenme/harmony
export JAVA_HOME="/Applications/DevEco Studio.app/Contents/jbr/Contents/Home"
ohpm install
./hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
```

**通过标准**：产出 `entry/build/default/outputs/default/entry-default-signed.hap`，且日志里没有 ERROR。

失败时按这个表排查：

| 报错关键词 | 根因 | 处理 |
|---|---|---|
| `compileSdkVersion` / `compatibleSdkVersion` mismatch | SDK 版本与工程声明不一致 | 第三节，对齐后重新 `ohpm install` |
| `Cannot find module '@ohos/hvigor'` | hvigor 版本号不对 | 改 `oh-package.json5` 的 devDependencies，重装 |
| `Failed to resolve SDK` / `SDK not found` | 没装对应 API | SDK Manager 里装，或改工程版本号 |
| `hvigorw: command not found` | 没在工程根目录执行 | `cd` 到含 `hvigorw` 的目录 |
| `Java not found` | JAVA_HOME 没设 | 用 IDE 自带 JBR 的路径 |
| `signingConfig` 相关报错 | 没有签名配置 | 构建期先用调试签名；发布签名在任务 12 处理 |

## 五、模拟器（可选，但建议装）

```bash
# 在 IDE 里：Tools > Device Manager > Local Emulator > New Emulator
# - 设备类型：Phone
# - 系统镜像：选与已装 SDK 同代的镜像
# - 内存：建议 4 GB
```

- 镜像存 `~/Library/Huawei/Sdk`，模拟器实例存 `~/.Huawei/Emulator/deployed`
- **Apple Silicon 头号坑**：macOS 13.5+ 默认禁用 Hypervisor.framework，模拟器可能报 `Hypervisor not available`
  1. IDE → `Settings > DevEco Device Manager > Emulator` → 勾选 **Use Hypervisor Framework**
  2. 给 DevEco Studio 与 `.../Contents/tools/emulator/qemu-darwin/hvemulator` 完全磁盘访问权限
  3. 仍失败 → 恢复模式执行 `csrutil enable --without hypervisor` 后重启（会放宽部分系统保护，仅限开发机）
- 验证：`hdc list targets` 能看到 `emulator` 设备

## 六、hdc 装到 PATH

```bash
# 把 hdc 加入 PATH（推荐写进 ~/.zshrc）
export PATH="$PATH:/Applications/DevEco Studio.app/Contents/sdk/default/openharmony/toolchains:$PATH"
export PATH="$PATH:/Applications/DevEco Studio.app/Contents/tools:$PATH"
hdc list targets
```

## 七、交付说明格式

```
### 任务 00 交付说明
- DevEco Studio 版本与包架构：
- SDK 已安装版本（API 列表）：
- ohpm / hvigor 版本：
- 工程里改动的版本字段：
- ohpm install 输出：
- assembleHap 输出（成功则给出 hap 路径）：
- 模拟器：是否创建成功 / hdc list targets 输出：
- 不确定点：
```

## 八、给执行模型的开场提示词

```
你负责把 HarmonyOS 开发环境在本机装好并跑通首次编译。

本机：macOS 27.2.1，Apple Silicon（arm64），工作目录 /Users/ola/github-fengyong/enlightenme

先读：
harmony/docs/tasks/00-env-setup.md
harmony/docs/EMULATOR-GUIDE.md

关键要求：
1. 必须下载 macOS ARM 版 DevEco Studio（x86 版会导致模拟器不可用）
2. 安装到默认路径 /Applications（路径不能含中文空格）
3. 装完后先查 IDE 自带 hvigor/ohpm 版本，再对齐工程里两个文件：
   - harmony/oh-package.json5 的 devDependencies 版本号
   - harmony/build-profile.json5 的 compatibleSdkVersion
4. 然后必须跑到 ./hvigorw ... assembleHap 成功，产出 entry-default-signed.hap
5. 不确定的版本号以 IDE 与 SDK Manager 的实际显示为准，不要猜

完成后按任务书第七节的格式输出交付说明，并贴出完整构建日志。
```

---

## 九、交互注意

- **下载需要人**：IDE 与 SDK 的下载要登录华为账号，可能需要人脸/短信验证，遇到登录页请停下来让用户接手，别自己乱试。
- **安装系统级改动**：`csrutil enable --without hypervisor` 会重启机器并放宽系统保护，**必须先征得用户同意**。
- **不要为了跑通而删功能或改契约**：构建失败就贴错误原文，说明卡在哪一步。
