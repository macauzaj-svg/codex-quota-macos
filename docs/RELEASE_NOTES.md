# Pipit for macOS 1.13.5

- 修复 Codex 连接关闭后写入请求可能导致整个小工具退出的问题；断线后按现有轮询逻辑重试。
- 更新为 A1 Pearl 图标：珍珠白底、深蓝终端与双周期弧线，浅蓝内圈增强辨识度。
- 图标以原生几何重绘，透明边缘干净，并针对 16/32 像素尺寸调整线宽。
- 保留现有界面配色、窗口布局、语言切换、低额度提醒及账户功能。

Pipit now uses the selected A1 Pearl icon, with a cool pearl-white tile, midnight-blue terminal and two quota-cycle arcs. Native geometry keeps alpha edges clean and improves small-size rendering. Existing layout, accent colors, settings and account behavior remain unchanged.

## 本次封板包含

- 当前 Codex 账户的短窗口/每周余量、恢复倒计时及官方重置机会。
- 账户切换隔离、额度耗尽与退出登录分开处理、重置确认绑定用户和工作区。
- 顶部及左右停靠、桌面独立小窗、悬停展开、位置保存与正常焦点。
- 简体中文 / English / 跟随系统，20% / 10% 低额度提醒。
- 静默后台同步、上方刷新图标、可点击设置图标及 A1 Pearl 定稿图标。

验证范围：Apple Silicon 本机运行、自测及两个架构构建/签名/校验通过；Intel 未实机验证，GitHub Actions 须在上传后检查。建议首次公开下载标记为 Pre-release。未执行真实额度重置消费测试。

## Downloads

- Apple Silicon: `Pipit-macOS-arm64.zip`
- Intel: `Pipit-macOS-x86_64.zip`
- Each ZIP has a separate `.sha256` checksum file.

Requires macOS 13+ and a signed-in, compatible Codex CLI. Ad-hoc signed, not Apple-notarized. Confirming a quota reset may consume a real reset credit.
