# dsh-file-integrity-check

**中文** · [English](./README.en.md)

DSH 在 Windows 上运行受限工作区时，会将目录完整性级别降为 Low，并写入非继承的显式 `S-1-4-*` 沙箱授权 ACE 以允许受限令牌写入。这些标记保存在目录的磁盘 ACL 中，在会话结束、工作区从 DSH 移除或 DSH 升级后仍可能残留，进而导致安装器、IDE、备份工具等后续程序访问异常。

本插件提供一条可控的清理路径：直接读取 **DSH 实时工作区列表**（不做全盘遍历），默认只读扫描并展示命中目录与命中类型，经用户确认后仅清理沙箱残留，并在修复完成后复扫校验。每个工作区保留一条可替换的 ACL 回滚记录，支持回滚上一次修复或永久删除记录。

本工具识别三类目录残留：

- **Low 完整性标签**：SACL Mandatory Label（`S-1-16-4096`）。
- **非继承的显式 `S-1-4-*` 沙箱授权 ACE**：不包括从外部父目录继承的条目。
- **伴生 `Everyone:(DENY)(DC)`**：仅当同一目录已命中 Low 标签或显式 `S-1-4-*` 时，才移除纯 `FILE_DELETE_CHILD` 拒绝项；单独出现的 `Everyone` 拒绝项或混合权限拒绝项保持原样。

正常的用户授权（例如显式完全控制 `(F)`）不会被修改。除 DSH 侧边栏界面外，仓库同时提供可脱离 DSH 独立运行的 PowerShell 引擎。

## 功能概览

- **实时工作区映射**：直接读取 DSH 实时工作区列表，每个工作区对应一张卡片；在 DSH 中移除工作区后对应卡片同步消失。
- **只读扫描与精准修复**：支持扫描单个工作区或一键扫描全部工作区；界面修复前要求二次确认，独立命令行 `-Action fix` 必须传入 `-Apply` 才会写入。
- **根目录直属文件清理**：修复工作区根目录时，同时检查并清理根目录下一层直属文件的 `Low` 标签（不递归扫描全盘文件）。
- **继承态区分展示**：单独统计并提示从外部父目录继承的 `S-1-4-*` 授权（`inheritedSid`），不修改外部父目录，也不阻塞校验通过。
- **失败明细与不误报**：无法读取的目录（`root.errors`）与修复、回滚失败项（`changes.failed`、`result.failed`）逐条列出，存在错误时标记为扫描不完整或未通过，不计入成功数；修复遇到拒绝访问等权限错误时给出管理员提权提示。
- **主题与响应式布局**：适配 DSH 浅色与暗色主题变量，长命中列表按每页 200 条分页加载，窄屏（`<= 760px`）自动切换单栏布局。
- **单条可替换回滚记录**：每次成功修复并校验通过后暂存并替换该工作区的回滚记录，支持一键回滚或永久删除。
- **零第三方依赖**：基于 Windows PowerShell 5.1 / PowerShell 7、内联 C# P/Invoke、系统 `icacls.exe` 与 Node.js 内置模块，无构建步骤。

## 安装与升级

### 从 GitHub 源安装

在 DSH 命令行中直接添加本仓库：

```text
dsh plugin add github:matrixc7/dsh-file-integrity-check
```

若使用多 profile，可按需附加 `--profile <name>`（例如 `--profile desktop`）。安装完成后重启 DSH 使宿主路由与侧边栏入口生效。

### 从本地源码安装

克隆本仓库或解压发行压缩包后，通过 DSH 的 `plugin_manager` 以本地 bundle 方式安装：

```text
plugin_manager action=install_bundle target="<仓库路径>\dsh-file-integrity-check"
```

安装完成后刷新 DSH Web 界面，侧边栏会出现盾牌图标 **文件完整性检查**。若更新涉及 Host 端（`index.js` 或 PowerShell 引擎），需要完全退出并重新打开 DSH，仅刷新页面只会更新 Client 端。

### 从 v1.3.x 及更早版本升级（Breaking Change）

自 `v1.4.0` 起，包名由旧名 `@local/dsh-file-integrity-check` 改为无 scope 的 `dsh-file-integrity-check`。由于 DSH 要求安装目录键名与 `package.json` 的 `name` 一致，且新旧版本共用同一个 loader 行 ID `dsh-file-integrity-check`，已安装旧版的用户无法原地直接更新（dsh-market 会自动拦截并回滚到旧版），也不支持新旧两包共存。

旧版迁移步骤如下：

- 先卸载旧包 `@local/dsh-file-integrity-check`（在插件市场卸载，或在终端执行 `dsh plugin --profile desktop remove @local/dsh-file-integrity-check`）。
- 重新安装 `dsh-file-integrity-check`（使用上方 GitHub 源命令或本地 `install_bundle`）。
- 完全退出并重新打开 DSH。

既有回滚记录目录（`%LOCALAPPDATA%\dsh-lowlabel-fix\rollback\`）、界面选中状态键（`dsh.file-integrity-check.selected`）与 HTTP 路由（`/api/dsh-file-integrity-check/v2`）均沿用旧版固定值，不随本次包名变更而改变，卸载重装不会影响已有数据。

## 界面使用

1. 点击 DSH 侧边栏中的 **文件完整性检查** 打开页面。
2. 左侧列表按 DSH 实时工作区展示卡片，点击任意卡片可在右侧查看详情；顶部 **扫描全部工作区** 按钮可一次性扫描当前全部工作区。
3. **扫描**：只读检查目标工作区并列出命中目录、目录总数、跳过数及无法读取目录列表（`root.errors`）；命中超过 200 条时默认显示前 200 条，可点击分页按钮继续加载或展开全部。
4. **修复**：先弹出当前工作区独立的确认条，确认后备份 ACL、移除沙箱残留、恢复 Medium 标签并清理根目录一层直属文件 `Low` 标签，随后自动复扫校验。
5. **校验**：重新深度扫描工作区，核对剩余的 `Low` 标签、显式 `S-1-4-*` 与不可读目录数；若存在从外部父目录继承的 `S-1-4-*`，页面会给出只读提示而不阻塞通过。
6. **回滚与删除记录**：成功修复后卡片显示 **可回滚** 徽标，右侧详情区展示记录时间与路径，提供 **回滚到上次状态** 与 **删除记录**（需二次确认）操作；修复或回滚失败时页面会展示具体路径与原因（`changes.failed` / `result.failed`），修复遇到权限不足时同时给出管理员提权提示。

## 命令行使用

脚本 `scripts/DshWorkspaceAcl.ps1` 可脱离 DSH 在 Windows PowerShell 5.1 或 PowerShell 7 中独立执行。

### 参数说明

| 参数 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `-Action` | 字符串 | `scan` | 操作类型：`scan`、`fix`、`verify`、`rollback`、`records`、`delete-record`。 |
| `-Path` | 字符串 | 无 | 单个目标工作区路径；对 `scan`/`fix`/`verify` 会自动启用深扫，对 `rollback`/`delete-record` 定位对应工作区记录。 |
| `-Roots` | 字符串数组 | 无 | 多个工作区路径，支持以 `\|` 拼接传入（例如 `"D:\a\|D:\b"`）。 |
| `-Deep` | 开关 | 否 | 强制深度递归扫描子树；未加 `-Deep` 时若根目录命中也会自动转为深扫。 |
| `-Apply` | 开关 | 否 | 仅对 `-Action fix` 生效；未传入 `-Apply` 时脚本直接报错拒绝执行，不修改任何 ACL（只读预览请使用 `-Action scan`）。 |
| `-Json` | 开关 | 否 | 将结构化 JSON 结果输出到 `stdout`，阶段进度输出到 `stderr`。 |
| `-BackupDir` | 字符串 | 无 | 自定义备份或回滚目录。对 `fix`、`records`、`delete-record` 为基目录（省略时默认使用 `%LOCALAPPDATA%\dsh-lowlabel-fix`）；对 `rollback` 直接指定包含 `manifest.json` 的单条记录目录（可传入 `records -Json` 返回的 `dir`，默认位置可直接用 `-Path`）。 |

未传入 `-Path` 与 `-Roots` 时，仅 `scan`、`fix`、`verify` 会自动枚举默认路径（当前用户的 `Desktop`、`Documents`、`Downloads`、`Pictures` 以及非系统固定盘的前两层目录）；`records`、`rollback`、`delete-record` 不会触发默认盘符枚举。

### 常用命令示例

```powershell
# 只读扫描单个工作区（含子树）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action scan -Path "D:\project" -Deep

# 修复单个工作区（必须传入 -Apply 才会写入）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action fix -Path "D:\project" -Apply

# 复扫校验
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action verify -Path "D:\project"

# 列出已保存的回滚记录（以 JSON 输出列表）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action records -Json

# 按工作区路径回滚上一次修复（以 JSON 输出 restored 与 failed）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action rollback -Path "D:\project" -Json

# 永久删除指定工作区的回滚记录（以 JSON 输出 removed）
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action delete-record -Path "D:\project" -Json
```

## 宿主路由与并发保护

Host 端（`index.js`）在 DSH Web 服务上注册前缀路由 `/api/dsh-file-integrity-check/v2`：

- **平台与请求体校验**：在非 `win32` 平台上直接返回 `400` 快速失败；`POST` 请求体非 JSON 对象时返回 `400`。
- **子进程超时控制**：调用 PowerShell 引擎时启用超时保护，轻量操作（`records`、`delete-record`）超时为 `30` 秒，扫描与写操作（`scan`、`fix`、`verify`、`rollback`）超时为 `300` 秒，超时后返回明确错误而不无限等待。
- **单宿主写互斥锁**：同一 DSH 宿主进程内同时发起 `fix`、`rollback`、`delete-record` 写请求时，后到请求收到 `409` 快速失败，避免并发写入互相覆盖。

## 工作原理

- **完整性标签读取**：通过 `GetNamedSecurityInfoW` 与 `LABEL_SECURITY_INFORMATION` 读取 SACL 中的 `SYSTEM_MANDATORY_LABEL_ACE`（类型 `0x11`），SID 末段子权限为 `0x1000` 表示 Low，`0x2000` 表示 Medium。
- **DACL 筛选与清理**：通过同一 Win32 API 读取 DACL，仅移除**非继承**且 SID 权威值为 4（`S-1-4-*`）的显式 Allow ACE；继承态 `S-1-4-*` 单独计入 `inheritedSid` 仅作展示、不修改也不阻塞校验通过；仅当同一目录已命中 Low 或显式 `S-1-4-*` 时，才移除纯 `FILE_DELETE_CHILD`（`0x40`）的非继承 `Everyone:(DENY)(DC)`。
- **Medium 标签恢复与直属文件处理**：根目录通过 `icacls /setintegritylevel "(OI)(CI)M"` 恢复可继承 Medium 标签，随后检查并清理根目录下一层直属文件的 `Low` 标签（不递归全盘文件），再复扫并逐个修复仍带显式 Low 标签的子目录。
- **双格式备份与单路容错**：修改任一工作区前，引擎尝试以 SDDL 与 `icacls /save`（`.acl`，不加 `/T`，不穿越重解析点）两种格式备份根目录 ACL；只要至少一项备份成功即允许继续修复，两项均失败则停止修改该工作区并记为失败项。回滚记录包含 `manifest.json` 以及 `root.acl`、`root.sddl` 中的一种或两种。
- **遍历跳过规则**：绝不跟随 junction 与 reparse point（计入 `skipped`），长路径自动加 `\\?\` 前缀；默认跳过高频构建或依赖目录（`node_modules`、`.git`、`.svn`、`.hg`、`dist`、`build`、`out`、`.next`、`.nuxt`、`.venv`、`venv`、`env`、`__pycache__`、`.pytest_cache`、`.mypy_cache`、`.ruff_cache`、`.cache`、`.gradle`、`.idea`、`.vs`、`obj`、`bin`、`target`、`coverage`、`$Recycle.Bin`、`System Volume Information`、`AppData`），以及扫描根外部的 `AppData\Local\Temp` 与 `AppData\Local\Packages`。

## 回滚记录

```text
%LOCALAPPDATA%\dsh-lowlabel-fix\rollback\<路径 SHA256 前16位>\
```

- 每个工作区至多保留一条回滚记录，包含 `manifest.json` 以及 `root.acl`、`root.sddl` 中的一种或两种（仅保存 ACL 元数据，不保存文件内容）。
- 仅在修复产生实际修改且复扫校验通过后才发布新记录；替换已有记录时先在暂存目录写完新记录，再通过 `Directory.Move` 移开旧目录、移入新目录；若旧目录文件被占用导致替换失败，会保持原记录与本次临时备份完好并报告失败。
- 无命中的扫描或修复不产生任何备份与回滚记录。
- 回滚时先恢复 DACL（优先 SDDL，缺失时回退 `icacls /restore`），必要时再恢复 Low 标签，仅当该根目录全部必需步骤成功后才计入 `restored`。
- 删除记录会递归清理记录目录及空的 `rollback` / `dsh-lowlabel-fix` 父目录。

## 安全边界

- 只移除非继承的显式 `S-1-4-*` Allow ACE 与同目录伴生的纯 `Everyone:(DENY)(DC)`，不触碰正常用户授权与继承态 ACE。
- 修改前先落盘备份，双备份同时失败时停止写入；不跟随 junction 或 reparse point。
- 无法读取或无权修改的受保护系统目录按失败项逐条报告并跳过，继续处理其余目录；不要求管理员权限，也不尝试绕过 UAC。
- 并发写互斥仅覆盖单一 DSH 宿主进程内请求，不包含跨进程文件锁。

## 环境要求

- Windows 10 或 Windows 11
- DSH 0.2.1 或更高版本（桌面端或 Web 端）
- Windows PowerShell 5.1 或 PowerShell 7（零第三方依赖）

## 目录结构

```text
index.js                      Host 端：HTTP 路由、并发互斥、超时控制与 PowerShell 调用
client.js                     Client 端：侧边栏入口、双主题工作区页面与回滚管理
cordis.patch.yml              DSH bundle 注册补丁
icon.svg                      插件图标（深浅主题可见的蓝色盾牌）
package.json                  包清单与 DSH bundle/client 声明
scripts/DshWorkspaceAcl.ps1   独立的扫描、修复、校验与回滚 PowerShell 引擎
locale/                       中英文界面元数据文案
tests/                        零依赖 Node.js 与 Windows PowerShell 双引擎自动化测试
README.md                     中文说明文档（默认）
README.en.md                  英文说明文档
CHANGELOG.md                  版本变更记录
LICENSE                       MIT 许可证
```

## 开发与测试

- **编码约束**：`scripts/DshWorkspaceAcl.ps1` 与 `tests/DshWorkspaceAcl.Tests.ps1` 必须保存为 **UTF-8 with BOM（`EF BB BF`）+ LF**，以便 Windows PowerShell 5.1 正确解析中文消息；其余 JS、MJS、JSON、YAML、SVG 与 Markdown 文件保持无 BOM UTF-8 + LF。
- **无构建步骤**：仓库零第三方依赖，不需要运行 `npm install` 或构建命令。
- **运行自动化测试**：
  - Node.js 宿主与客户端单元测试（支持任意平台）：
    ```bash
    node --check index.js && node --check client.js && node --test tests/index.test.mjs tests/client.test.mjs
    ```
  - Windows 端到端沙盒测试（在 Windows `%TEMP%` 隔离目录中执行，兼容 PowerShell 5.1 与 PowerShell 7）：
    ```powershell
    powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\DshWorkspaceAcl.Tests.ps1
    ```

## 致谢与许可

本项目基于 [`Dofang-C/dsh-file-integrity-check`](https://github.com/Dofang-C/dsh-file-integrity-check) 演进。

采用 MIT 开源许可，详见 [LICENSE](LICENSE)。
