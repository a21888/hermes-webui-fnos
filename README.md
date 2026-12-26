# Hermes WebUI for fnOS

把 [nesquena/hermes-webui](https://github.com/nesquena/hermes-webui) 的正式稳定版本打包为飞牛 fnOS x86_64 原生 `.fpk`，共享本机已安装的 Hermes Agent。

本仓库**只包含打包脚本、生命周期模板、桌面入口配置和 GitHub Actions**，不包含上游源码副本、密码、API Key、模型配置、会话数据或构建好的大体积二进制。

## 自动构建

- 每 6 小时检查上游正式稳定标签 `vX.Y.Z`（忽略 `exp-*` 实验标签）。
- 也可在 GitHub 的 **Actions → 构建 Hermes WebUI fnOS 安装包 → Run workflow** 手动指定版本。
- 同一上游版本首次打包生成 `0.52.797.1`，需要重打包同一上游版本时自动递增为 `.2`、`.3`。
  - 不使用 `0.52.797-1` 连字符后缀：实测 fnOS 可能把后缀包误判为非升级而只提示“已安装”。
- 每次发布前运行：
  1. 仓库脱敏扫描（`scripts/secret-scan.py`）。
  2. 固定 SHA256 的 Python 3.12.11 运行时下载与校验。
  3. 上游标签提交记录（`UPSTREAM_VERSION` 写入 `app.tgz`）。
  4. 离线包结构、`app.tgz` MD5、`app/ui/config` 桌面入口与敏感文件检查（`scripts/verify.py`）。
  5. 隔离目录与测试端口 `18787` 的生命周期测试（`scripts/test-lifecycle.sh`），测试后自动清理。
- 产物发布到本仓库 **Releases**，同时保留 14 天 Actions Artifact。

## 在飞牛上安装或更新

下载 Release 中的 `hermes-webui_<版本>_x86.fpk`，在飞牛应用中心手动安装，或 SSH 执行：

```bash
# 保留现有密码文件进行覆盖安装；若 fnOS 提示已安装，请先在应用中心手动升级。
appcenter-cli install-fpk hermes-webui_0.52.797.1_x86.fpk
appcenter-cli start hermes-webui
appcenter-cli status hermes-webui
curl http://127.0.0.1:8787/health
```

桌面会出现 **Hermes WebUI**（仅管理员可见），地址为 `http://<NAS地址>:8787`。

## 本地构建

依赖：`git`、`curl`、`python3`、`tar`、`md5sum`、`sha256sum`（不需要安装 `fnpack`）。

```bash
# 自动选择最新正式稳定版
bash scripts/build.sh

# 或指定稳定版与包修订号
PACKAGE_REVISION=1 bash scripts/build.sh v0.52.797
python3 scripts/verify.py dist/hermes-webui_0.52.797.1_x86.fpk
bash scripts/test-lifecycle.sh dist/hermes-webui_0.52.797.1_x86.fpk
```

## 对接本机 Hermes 的原理

- 生命周期以 root 运行（`config/privilege` 中 `run-as=root`），但安装位置是普通应用目录（`install_type` 留空）。
- 安装时自动查找 `/root/.hermes/tools/*/bin/python3`（兼容官方托管 Python 目录名中的版本与特殊字符），使用 Hermes 自带环境运行 `server.py`，因此模型密钥、插件、技能、记忆和会话与 CLI 完全一致。
- 网页配置与登录密码存于 `/var/apps/hermes-webui/etc/webui-password.env`（0600），卸载不会删除 `/root/.hermes`。
- 若升级 Hermes 后托管 Python 路径变化，重新运行安装或重装本包即可重新生成 `fnos-start.sh`。
