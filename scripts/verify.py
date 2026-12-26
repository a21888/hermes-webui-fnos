#!/usr/bin/env python3
"""Validate an fpk artifact offline without requiring a fnOS installation."""
import hashlib
import json
import sys
import tarfile
import tempfile
from pathlib import Path

fpk = Path(sys.argv[1])
assert fpk.is_file(), fpk
with tarfile.open(fpk, "r:gz") as outer:
    names = set(outer.getnames())
    required = {"app.tgz", "manifest", "cmd/main", "cmd/service-setup", "config/privilege", "ICON.PNG", "ICON_256.PNG"}
    assert required <= names, required - names
    manifest = {}
    for line in outer.extractfile("manifest").read().decode().splitlines():
        key, sep, value = line.partition("=")
        if sep:
            manifest[key.strip()] = value.strip()
    assert manifest["appname"] == "hermes-webui"
    assert manifest["platform"] == "x86"
    assert manifest["desktop_applaunchname"] == "hermes-webui.Application"
    app_bytes = outer.extractfile("app.tgz").read()
    assert hashlib.md5(app_bytes).hexdigest() == manifest["checksum"]
    with tempfile.TemporaryDirectory() as tmp:
        app_file = Path(tmp) / "app.tgz"
        app_file.write_bytes(app_bytes)
        with tarfile.open(app_file, "r:gz") as inner:
            for member in inner:
                assert not Path(member.name).is_absolute()
                assert ".." not in Path(member.name).parts
                assert not (member.issym() and Path(member.linkname).is_absolute())
            inner_names = set(inner.getnames())
            for item in ("ui/config", "ui/images/64.png", "ui/images/256.png", "fnos-start.sh.template", "server.py", "python/bin/python3"):
                assert item in inner_names, item
            ui = json.loads(inner.extractfile("ui/config").read())
            assert "hermes-webui.Application" in ui[".url"]
            forbidden = [m.name for m in inner if m.name.split("/")[-1] in {".env", "config.yaml", "auth.json", "state.db"}]
            assert not forbidden, f"sensitive files bundled: {forbidden}"

print(json.dumps({"status": "ok", "package": fpk.name, "version": manifest["version"], "desktop": True, "checksum": manifest["checksum"]}, ensure_ascii=False))
