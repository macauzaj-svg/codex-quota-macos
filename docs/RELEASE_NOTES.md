# Codex Quota for macOS 1.11.1

查看当前 Codex 账户的额度与官方重置机会，支持菜单栏、顶部及左右停靠、桌面独立小窗和账户切换检测。

修复额度耗尽误报退出登录的问题；当前用户与工作区核对通过且仍有重置机会时，0% 额度仍可打开重置确认。

## 下载

- Apple Silicon：`CodexQuota-macOS-arm64.zip`
- Intel：`CodexQuota-macOS-x86_64.zip`
- 每个 ZIP 均有对应的 `.sha256` 校验文件。

需要 macOS 13 或以上及已登录、支持相关接口的 Codex CLI。应用为 ad-hoc 签名，未经过 Apple 公证。

重置次数取自官方账户响应，确认后可能消费一次真实重置机会。源码与详细说明见仓库 README。

维护者发布前请检查：版本一致、匹配架构实机启动、账户/窗口显示、签名状态和全部下载附件。
