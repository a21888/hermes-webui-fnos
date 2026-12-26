#!/usr/bin/env bash
# Create a sanitized GitHub repository and push this clean source tree.
# Requires: gh CLI authenticated (gh auth login), git.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v gh >/dev/null 2>&1 || { echo "未安装 gh。安装说明见 README-上传GitHub.md" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "请先运行: gh auth login" >&2; exit 1; }

REPO_NAME="${1:-hermes-webui-fnos}"
VISIBILITY="${2:-public}"

python3 scripts/secret-scan.py
git init -b main 2>/dev/null || true
git add .gitignore .github README.md README-上传GitHub.md docs LICENSE packaging scripts UPSTREAM-LICENSE
if ! git diff --cached --quiet; then
    git -c user.name="${GIT_AUTHOR_NAME:-hermes-webui-fnos-builder}" \
        -c user.email="${GIT_AUTHOR_EMAIL:-builder@localhost}" \
        commit -m "feat: Hermes WebUI fnOS native packager with GitHub Actions"
fi

OWNER=$(gh api user --jq .login)
gh repo create "$OWNER/$REPO_NAME" --"$VISIBILITY" \
    --description "Hermes WebUI native fnOS .fpk builder (GitHub Actions auto-release)" \
    --source . --remote origin --push

echo "已推送：https://github.com/$OWNER/$REPO_NAME"
echo "触发首次构建："
echo "  gh workflow run build-fpk.yml --repo $OWNER/$REPO_NAME"
