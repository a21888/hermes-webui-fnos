# 上传 GitHub 与启用自动编译

不需要配置 MCP。只需 GitHub CLI（`gh`）登录一次即可。

## 1. 在本机安装并登录 gh

飞牛 Debian 环境如没有 `gh`，可任选一种：

### 方式 A：直接下载官方静态二进制（推荐，不依赖 apt 源）

```bash
ARCH=$(dpkg --print-architecture)
case "$ARCH" in
  amd64) GH_ARCH=amd64 ;;
  arm64) GH_ARCH=arm64 ;;
esac
VER=$(curl -fsSL https://github.com/cli/cli/releases/latest | sed -n 's|.*/tag/v\([^"]*\)".*|\1|p' | head -1)
curl -fL "https://github.com/cli/cli/releases/download/v${VER}/gh_${VER}_linux_${GH_ARCH}.tar.gz" -o /tmp/gh.tgz
tar -xzf /tmp/gh.tgz -C /tmp
sudo install -m 0755 "/tmp/gh_${VER}_linux_${GH_ARCH}/bin/gh" /usr/local/bin/gh
gh --version
```

### 方式 B：如果你已在本机其他位置安装 gh

确认 `gh --version` 能输出即可。

## 2. 登录 GitHub（浏览器或 Token 二选一）

```bash
gh auth login
```

交互选择：
- `GitHub.com`
- `HTTPS`
- `Login with a web browser`（按提示在浏览器输入一次性代码；不要在聊天里发送密码或 Token）

登录后验证：

```bash
gh auth status
```

## 3. 一键脱敏检查、提交并创建仓库

```bash
cd /root/workspace/hermes-webui-fnos
bash scripts/publish-github.sh hermes-webui-fnos public
```

第二个参数可改为 `private` 建私有仓库。公开仓库不包含你的任何凭据；脚本会自动：
1. 运行 `scripts/secret-scan.py`，有疑似密码、Token、私钥或超过 10MB 的文件就中止。
2. 只暂存白名单目录（`packaging`、`scripts`、`tools`、`.github`、`docs`、图标和说明）。
3. 创建 GitHub 仓库并推送 `main`。

## 4. 触发首次自动构建

```bash
gh workflow run build-fpk.yml --repo "$(gh api user --jq .login)/hermes-webui-fnos"
gh run list --workflow=build-fpk.yml --repo "$(gh api user --jq .login)/hermes-webui-fnos"
```

首次运行会发布一个 Release，后续 GitHub Actions 每 6 小时自动检查上游正式稳定版。

> 提示：本机默认网关存在 fake-IP / 外网代理链路，Actions 在 GitHub 官方云端运行不受本机网关影响。
