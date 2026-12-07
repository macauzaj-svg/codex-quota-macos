# Pipit for macOS

[English](README.en.md) · [使用说明](docs/USAGE.md) · [上传 GitHub](docs/UPLOAD_GITHUB.md) · [贡献指南](CONTRIBUTING.md)

![Platform: macOS 13+](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift](https://img.shields.io/badge/language-Swift-orange)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

非官方的 Codex 用量小工具。在桌面小窗和菜单栏查看当前账户的剩余额度、恢复倒计时及官方重置机会。

![界面示意，全部为演示数据](docs/preview.svg)

Pipit（鹨）是一款安静陪伴在菜单栏的小工具，当前专注 Codex 账户额度。

## 功能

- 支持简体中文 / English / 跟随系统，即时切换并保存选择。
- A1 Pearl 珍珠白底、深蓝终端与双周期弧线图标，适配 Finder、通知与窗口标识。
- 可选低额度通知：短窗口与每周额度剩余 ≤20%、≤10% 时分级提醒，按账户及额度周期去重，重启后不重复轰炸。
- 显示 Codex 短窗口、每周剩余额度及恢复倒计时。
- 后台同步保持按钮和已核对数据显示稳定；手动刷新和重置时才显示操作进度。
- 额度与重置次数每 30 秒同步；每约 5 秒用新会话核对账户，本地登录文件变化每秒检测。
- 切换账户后撤下旧数据并重新读取，显示脱敏账户标识和当前套餐。
- 支持顶部、左侧、右侧停靠，悬停展开、移出收起。
- 拖到桌面内部后成为独立小窗，展示条消失；再次拖回边缘恢复停靠。
- 拖动、停靠方向、桌面位置、置顶状态会保存。
- 悬停预览不抢焦点；主动点击、拖动和操作按钮可正常聚焦。
- 有官方重置券时可确认重置；确认绑定当前用户与工作区，切号后旧确认失效。
- 支持系统深浅色与“减少动态效果”。

## 安装

当前范围为 **Codex + macOS 13 或以上**。

1. 在本机安装并登录 Codex CLI，或安装包含该 CLI 的 Codex / ChatGPT 桌面应用。
2. 在本仓库 **Releases** 下载匹配芯片的应用包：
   - Apple Silicon：`Pipit-macOS-arm64.zip`
   - Intel：`Pipit-macOS-x86_64.zip`
3. 解压并运行 `Pipit.app`，也可以将其拖入“应用程序”。

应用采用 ad-hoc 签名，未经过 Apple 公证。若系统阻止打开，请在核实来源后按 macOS 提示处理，或使用以下源码构建方式。仓库尚未发布 Release 时，也请从源码构建。

## 从源码构建

需要 Xcode Command Line Tools，首次安装可运行：

```sh
xcode-select --install
```

在项目目录执行：

```sh
zsh build.command
"Pipit.app/Contents/MacOS/CodexQuota" --self-test
python3 scripts/test_connection.py
open "Pipit.app"
```

默认使用仓库内的主题快照，不需要 Astryx、Node.js 或 npm。构建输出如下：

- 项目根目录：本机架构的 `Pipit.app`。
- `dist/`：应用安装 ZIP 与 SHA-256 校验文件。
- 项目上一级目录：可上传 GitHub 的纯源码 `CodexQuota.zip`。

交叉构建 Intel 包：

```sh
CODEX_QUOTA_ARCH=x86_64 zsh build.command
```

交叉构建只生成对应架构的安装包，不覆盖根目录的本机应用。请在对应架构机器上测试；本项目当前的本机验证环境为 Apple Silicon。

## 日常使用

手动刷新位于上方同步时间旁的圆形箭头；悬停可查看自动同步说明。底部以重置区域结束。

| 操作 | 行为 |
| --- | --- |
| 悬停边缘展示条 | 展开额度面板，移出后收起 |
| 拖动标题栏或展示条 | 跟随鼠标移动，松手后判断停靠 |
| 将窗口放到桌面内部 | 保持显示，隐藏展示条并暂停自动收起 |
| 点击图钉 | 固定展开并置顶；取消后恢复原有自动隐藏设置 |
| 右键展示条 | 选择顶部、左侧或右侧停靠 |
| 关闭小窗 | 仍在菜单栏运行，可从“显示额度小窗”重新打开 |

`TEAM` 等标签是接口返回的套餐类型，不是团队共享余额标识。百分比是官方窗口额度的剩余比例，不是精确 token 数，也不是 API 账户的现金余额。

## 语言切换

菜单栏 **PP → 语言** 或点击或右键小窗左上角图标 → **语言**，选择 **跟随系统 / 简体中文 / English**。切换即时生效并在重启后保留；首次默认跟随系统，未支持的系统语言回退为英语。

窗口、菜单、确认框、倒计时及后续通知均使用所选语言。Codex 返回的账户、工作区和接口原始错误保留原文。切换语言不会消耗重置券、清空提醒去重状态或改变窗口位置。

## 低额度提醒

也可以点击或右键小窗左上角的应用图标，直接开启/关闭提醒、发送测试或打开通知设置。

点击菜单栏 **PP → 低额度提醒 → 开启提醒（20% / 10%）**，首次开启时允许 macOS 通知。默认关闭，后台启动不会主动弹授权框。可以发送测试提醒，也可以在同一菜单关闭。

- 只根据本次成功核对的当前账户额度提醒，不使用过期或身份待确认的数据。
- 两个额度窗口分别在 ≤20% 和 ≤10% 提醒；首次查询已低于 10% 时只发一次更紧急的提醒。一次同步的多个提醒合并为一条通知。
- 本地保存去重状态，切号不会沿用其他账户的状态。官方恢复周期变化或余量回升到 25% 以上后重新布防。
- 点击通知打开额度小窗。提醒不自动重置额度，不消费重置机会。
- 通知不包含邮箱或工作区名称；通知去重记录仅包含账户/工作区哈希、窗口周期及已提醒阈值。
- 通知是否显示横幅、声音受 macOS 通知设置和专注模式控制。检测频率仍为 30 秒，应用退出或 Mac 休眠时不检查额度。

## 账户与重置

程序通过本机 Codex 的 JSONL app-server 协议读取 `account/read`、`account/rateLimits/read`；账户元数据缺失时，通过只读 `accountSession/list` 的当前活动会话与额度工作区交叉核对身份。重置使用 `account/rateLimitResetCredit/consume`。

实际读取的是同一 `CODEX_HOME` 下的 Codex 登录。切号时清空旧账户展示，并丢弃旧版本响应。额度耗尽不代表退出登录：身份与工作区已核对、有可用重置机会时，0% 额度仍可重置。临时额度读取失败时，若当前身份和登录来源均未改变，会保留已核对数据并提示同步异常；超过有效时间或身份无法核对时禁用重置。完成查询的时间取决于 Codex 与网络响应。

重置次数以官方响应为准，不假定每月固定赠送次数。有可用机会、数据已同步且用户和工作区可验证时，重置按钮才启用。**点击确认可能消耗一次真实重置机会。**

当前协议在 `codex-cli 0.169.0-alpha.11.1` 上完成过只读验证。接口仍可能随 Codex 版本变化；缺少必要的身份字段时，重置会禁用。

## 隐私

- 应用不自行读取、复制或保存登录 token，由 Codex CLI 处理认证。
- 仅检查登录文件的元数据以发现变化；账户信息保留在内存中，界面默认脱敏。
- 本地保存窗口偏好，以及按用户和工作区哈希隔离的待确认重置编号。
- 仓库、CI 和安装包不包含用户登录凭据或真实账户快照。
- 应用没有独立的遥测上传；Codex CLI 的联网和遥测行为由其自身配置控制。

## 自定义与排查

```sh
# 指定 CLI 或自定义 Codex 登录目录
CODEX_WIDGET_CLI=/absolute/path/to/codex CODEX_HOME=/absolute/path/to/codex-home \
  "Pipit.app/Contents/MacOS/CodexQuota"

# 只读检查当前账户及额度，输出不包含邮箱或账户 ID
"Pipit.app/Contents/MacOS/CodexQuota" --check
```

维护者需要更新 Astryx 主题变量时，显式执行：

```sh
ASTRYX_REFERENCE=/absolute/path/to/astryx CODEX_QUOTA_SYNC_THEME=1 zsh build.command
```

## 项目结构

```text
Source/                 SwiftUI、账户校验、窗口与停靠逻辑
Source/sync_theme.py     可选 Astryx 主题变量提取
Resources/              应用图标 PNG 与 ICNS
scripts/                原创图标生成与源码打包工具
docs/                   使用、上传与发布说明
.github/                问题模板、PR 模板和构建工作流
build.command           构建、签名与打包
VERSION                 应用版本号
```

## 自动检查与发布

GitHub Actions 在 macOS 上构建两种架构，并在与运行器匹配的架构执行离线自测；CI 不登录真实账户，也不消费重置券。

推送与 `VERSION` 一致的 `v` 标签，例如 `v1.13.5`，会构建两个安装包并创建 **Release 草稿**。维护者检查后再手动发布。工作流上传到 GitHub 后才会实际运行。

详细步骤见 [上传与发布指南](docs/UPLOAD_GITHUB.md)。功能变更见 [CHANGELOG](CHANGELOG.md)。

## 贡献与许可

欢迎通过 Issues 反馈或提交 PR。请按 [贡献指南](CONTRIBUTING.md) 运行检查；涉及隐私问题请参考 [SECURITY.md](SECURITY.md)。

项目自有代码使用 [MIT License](LICENSE)。Astryx 派生主题变量保留 Meta 的版权与许可，见 [NOTICE.md](NOTICE.md) 和 [Astryx-LICENSE.txt](Astryx-LICENSE.txt)。
