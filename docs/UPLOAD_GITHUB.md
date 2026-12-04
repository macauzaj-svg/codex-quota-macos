# 上传与发布 GitHub

项目已经包含 README、MIT 许可证、第三方许可、问题/PR 模板、贡献与安全说明、版本号和 GitHub Actions。下面的操作由你在自己的 GitHub 账户完成。

## 1 创建空仓库

登录 GitHub，点击右上角 **+ → New repository**。

- 建议名称：`codex-quota-macos`
- Description：`Native macOS widget for Codex quota, reset countdowns and account switching.`
- 希望别人直接使用和贡献时选择 Public；暂未准备公开时选择 Private。
- 不勾选生成 README、.gitignore 或 License，因为本地已经准备好。

创建后复制仓库 HTTPS 地址。

## 2 使用终端上传

打开终端，进入解压后的 `CodexQuota` 目录。可以输入 `cd ` 后，把文件夹拖入终端再按回车。

```sh
git init -b main
git add .
git commit -m "Initial public source release"
git remote add origin https://github.com/YOUR_USERNAME/codex-quota-macos.git
git push -u origin main
```

将 `YOUR_USERNAME` 替换为你的 GitHub 用户名；若改了仓库名称，也同步替换。

若 Git 要求姓名和邮箱，请先在本项目设置，再重新执行 commit：

```sh
git config user.name "你的 GitHub 昵称"
git config user.email "你的已验证邮箱或 GitHub noreply 邮箱"
```

提交邮箱会写入提交记录，可使用 GitHub Settings → Emails 中提供的 noreply 地址。

HTTPS push 需要已配置的 GitHub 身份验证，不能使用普通账户密码代替凭据。若没有配置命令行认证，可以使用下方的浏览器方式，或 GitHub 官方推荐的凭据管理器 / GitHub CLI。

## 3 不使用终端的替代方式

1. 解压纯源码 `CodexQuota.zip`，不要把 ZIP 本身当源码直接上传。
2. 在空仓库页面选择 **uploading an existing file**；已有仓库可使用 **Add file → Upload files**。
3. 上传 `CodexQuota` 内部的文件和目录，而不是把整个项目再套一层目录。
4. Finder 中按 **Command + Shift + .** 显示隐藏文件，一并上传 `.github`、`.gitignore`、`.gitattributes` 和 `.editorconfig`。
5. 检查文件列表，确认根目录能看到 `README.md` 和 `Source/`，然后点击 **Commit changes**。

浏览器上传可能不保留执行权限，所以本项目的构建步骤统一使用 `zsh build.command`。

## 4 检查首次构建

进入仓库的 **Actions**，查看 **macOS build**。

它会构建 arm64 和 x86_64 应用包，并在匹配的运行器架构上执行离线自测。完成后可在该运行的 Artifacts 下载安装 ZIP 和校验文件。

工作流此时才会在 GitHub 上真正运行；本地通过不等于远程运行已经完成。

## 5 发布可下载的应用

### 手动发布

1. 本机执行 `zsh build.command`，在 `dist/` 取得本机架构安装包与 `.sha256`。
2. 如需 Intel 包，执行 `CODEX_QUOTA_ARCH=x86_64 zsh build.command`，或使用 Actions 的对应架构产物。
3. 在仓库 **Releases → Draft a new release** 创建 `v1.11.1` 标签。
4. 复制 `docs/RELEASE_NOTES.md` 的说明，上传应用 ZIP 和对应 `.sha256`，不要上传带本机账户信息的截图。
5. 检查后点击 **Publish release**。应用安装包放 Releases，源码留在仓库。

### 标签触发草稿

如果源码已通过 Git 上传，可以运行：

```sh
git tag v1.11.1
git push origin v1.11.1
```

标签必须等于 `v` 加 `VERSION` 文件内容。**推送标签会启动构建，并自动创建含两个架构附件的 Release 草稿**；检查并验证后再从 Releases 手动发布。

若该标签的 Release 已存在，工作流不会覆盖它，请在 Releases 中检查现有草稿或为新版本创建新标签。

## 后续更新

修改源码与 CHANGELOG，更新 `VERSION` 及 `docs/RELEASE_NOTES.md`，运行构建和自测，然后 commit、push，再推送对应标签。源码包和各架构安装包使用固定输出名称，只保留最新本地构建。

## 官方参考

- [把本地代码上传 GitHub](https://docs.github.com/en/migrations/importing-source-code/using-the-command-line-to-import-source-code/adding-locally-hosted-code-to-github)
- [创建和管理 Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)
