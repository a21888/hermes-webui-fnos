#!/usr/bin/env python3
"""Fail closed if private/local files or obvious credentials enter the git tree."""
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BLOCKED_NAMES = {
    ".env", "auth.json", "state.db", "settings.json", "passwords.txt",
    "webui-password.env", "installer-variables", "credentials", "id_rsa",
}
BLOCKED_PARTS = {".git", ".cache", "dist", "__pycache__", ".venv", "node_modules"}
ALLOWED_SUFFIXES = {".sh", ".py", ".json", ".md", ".yml", ".yaml", ".txt", ".template", ".fpk", ".sha256"}
TEXT_PATTERNS = [
    re.compile(r"gh[pousr]_[A-Za-z0-9_]{20,}"),
    re.compile(r"github_pat_[A-Za-z0-9_]{20,}"),
    re.compile(r"sk-[A-Za-z0-9]{20,}"),
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"),
    # Private credentials are forbidden; only the placeholder literal in
    # build.sh's own template is allowed (it never contains a real value).
    re.compile(r"(?i)(password|token|secret|api[_-]?key)\s*=\s*['\"](?!placeholder)[^'\"]{10,}['\"]"),
]

problems = []
for path in ROOT.rglob("*"):
    if not path.is_file():
        continue
    rel = path.relative_to(ROOT)
    if any(part in BLOCKED_PARTS for part in rel.parts):
        continue
    if path.name in BLOCKED_NAMES or path.suffix in {".pem", ".key", ".db", ".sqlite"}:
        problems.append(f"禁止提交敏感文件名: {rel}")
        continue
    if path.stat().st_size > 10 * 1024 * 1024:
        problems.append(f"文件超过 10 MiB，疑似二进制构建产物: {rel} ({path.stat().st_size} bytes)")
        continue
    if path.suffix.lower() in {".png"} or path.name.startswith("LICENSE") or path.name.startswith("UPSTREAM-LICENSE"):
        continue
    try:
        text = path.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        problems.append(f"无法解码的非预期文件: {rel}")
        continue
    for pattern in TEXT_PATTERNS:
        for match in pattern.finditer(text):
            problems.append(f"疑似凭据 ({pattern.pattern[:30]}): {rel}")
            break

if problems:
    print("\n".join(problems), file=sys.stderr)
    sys.exit(1)
print("脱敏扫描通过：无凭据文件、无二进制构建产物、无明显密钥字面量。")
