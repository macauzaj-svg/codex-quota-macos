# 上传与发布 GitHub

项目已经包含 README、MIT 许可证、第三方许可、问题/PR 模板、贡献与安全说明、版本号和 GitHub Actions。下面的操作由你在自己的 GitHub 账户完成。

## 本次 v1.13.5：更新已有仓库

已经创建过 `codex-quota-macos` 的用户，直接更新原仓库，无需重新创建仓库、初始化 Git 或覆盖旧版本标签。应用显示名称为 Pipit，不要求仓库也更名。

### 网页上传方式（沿用首次上传方式）

1. 解压最新纯源码 `CodexQuota.zip`。
2. 打开自己的现有仓库，选择 **Add file → Upload files**。
3. 在 Finder 打开解压后的 `CodexQuota`，上传内部文件和目录，不要再套一层 `CodexQuota/`。当前源码包共 38 个文件，其中 29 个可见、9 个位于隐藏路径。网页拖拽可能过滤隐藏文件，因此看到 28 个不能视为完整上传。
4. 缺少的隐藏文件必须补齐，推荐用 Git / GitHub Desktop 同步整个源码目录；也可以在网页通过 **Add file → Create new file** 按下表的完整路径逐个创建，复制本地对应文件内容。不要把 `.github` 改成 `github`，也不要只把子文件上传到仓库根目录。
5. 提交说明可填 `Release Pipit v1.13.5`。如果提交到了新分支，先创建并合并 PR，再发布该版本。
6. 在 **Actions → macOS build** 中检查结果。源码上传完成后才会真正运行远程构建。
7. 在 **Releases → Draft a new release** 创建新标签 `v1.13.5`，目标选择包含最新源码的 `main`，标题可填 `Pipit v1.13.5`。复制 `docs/RELEASE_NOTES.md` 内容，添加 `dist/` 中的两个应用 ZIP 和各自 `.sha256`，检查后发布。

本地源码目录还包含生成的 `.app` 和 `dist/`，网页上传不会应用本地 `.gitignore`：请使用纯源码 ZIP 解压后的内容。安装包上传至 Releases，不放进源码仓库。

网页上传不会自动删除远程独有的旧文件。若后续版本删除或改名了源码文件，需同步删除远程旧路径，或改用 Git 同步。本次核对的旧仓库没有需要额外删除的独有文件。

本地已完成 Apple Silicon 运行检查、自测及两个架构的构建/签名/校验；Intel 尚未实机验证，应用未经过 Apple 公证。首次公开下载建议勾选 **This is a pre-release**，收集其他电脑的使用反馈。

### 网页补齐隐藏文件

GitHub 网页的批量拖拽会过滤部分隐藏路径；显示隐藏文件后重拖仍可能只有 28 个。以下 9 个文件可以通过 **Add file → Create new file** 分别创建，文件名一栏直接填完整路径。输入 `/` 时 GitHub 会建立目录；内容复制自本地同路径文件，再提交。

| 完整路径 | 本地内容 |
| --- | --- |
| `.editorconfig` | [打开](../.editorconfig) |
| `.gitattributes` | [打开](../.gitattributes) |
| `.gitignore` | [打开](../.gitignore) |
| `.github/ISSUE_TEMPLATE/bug_report.yml` | [打开](../.github/ISSUE_TEMPLATE/bug_report.yml) |
| `.github/ISSUE_TEMPLATE/config.yml` | [打开](../.github/ISSUE_TEMPLATE/config.yml) |
| `.github/ISSUE_TEMPLATE/feature_request.yml` | [打开](../.github/ISSUE_TEMPLATE/feature_request.yml) |
| `.github/PULL_REQUEST_TEMPLATE.md` | [打开](../.github/PULL_REQUEST_TEMPLATE.md) |
| `.github/dependabot.yml` | [打开](../.github/dependabot.yml) |
| `.github/workflows/build.yml` | [打开](../.github/workflows/build.yml) |

提交可见源码后仍需补齐这些文件；尤其 `.github/workflows/build.yml` 缺失时，不会出现本项目的自动构建流程。网页方式适合少量补传，之后版本建议使用 GitHub Desktop 或 Git，避免隐藏文件与删除路径遗漏。

### 已有本地 Git 克隆的方式

在已经连接原仓库的克隆目录中，先拉取远程更新，再将最新版纯源码按相同路径覆盖；检查并删除已废弃的旧路径，然后提交、推送：

```sh
git pull --ff-only
# 将最新源码内容同步到此克隆目录；保留 .git，不复制 .app、dist/ 或 ZIP。
git status --short
git add -A
git diff --cached --stat
git commit -m "Release Pipit v1.13.5"
git push origin main
git tag v1.13.5
git push origin v1.13.5
```

不要直接在未与原仓库连接的交付目录重跑首次 `git init` 流程，也不要使用强制推送。标签推送后，本项目工作流会创建 Release 草稿；检查后再发布。已存在的版本标签不要覆盖，未来版本使用新版本号。

以下章节保留首次建仓说明，更新现有仓库时可跳过。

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
4. Finder 中按 **Command + Shift + .** 只能显示隐藏文件，不能保证 GitHub 网页接受它们。若拖拽后只有 28 个，须按上面的补齐方式上传 9 个隐藏文件。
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
3. 在仓库 **Releases → Draft a new release** 创建 `v1.13.5` 标签。
4. 复制 `docs/RELEASE_NOTES.md` 的说明，上传应用 ZIP 和对应 `.sha256`，不要上传带本机账户信息的截图。
5. 检查后点击 **Publish release**。应用安装包放 Releases，源码留在仓库。

### 标签触发草稿

如果源码已通过 Git 上传，可以运行：

```sh
git tag v1.13.5
git push origin v1.13.5
```

标签必须等于 `v` 加 `VERSION` 文件内容。**推送标签会启动构建，并自动创建含两个架构附件的 Release 草稿**；检查并验证后再从 Releases 手动发布。

若该标签的 Release 已存在，工作流不会覆盖它，请在 Releases 中检查现有草稿或为新版本创建新标签。

## 后续更新

修改源码与 CHANGELOG，更新 `VERSION` 及 `docs/RELEASE_NOTES.md`，运行构建和自测，然后 commit、push，再推送对应标签。源码包和各架构安装包使用固定输出名称，只保留最新本地构建。

## 官方参考

- [把本地代码上传 GitHub](https://docs.github.com/en/migrations/importing-source-code/using-the-command-line-to-import-source-code/adding-locally-hosted-code-to-github)
- [创建和管理 Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)
