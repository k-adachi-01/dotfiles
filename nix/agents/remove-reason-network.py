"""Remove registrations left behind by reason network setup."""
import json
import os
from pathlib import Path
from tempfile import NamedTemporaryFile

import tomlkit

home = Path.home()
server = "reason-network"


def keep_hook(entry):
    if "hooks" in entry:
        children = entry["hooks"]
        if children:
            entry["hooks"] = [child for child in children if keep_hook(child)]
            return bool(entry["hooks"])
    command = entry.get("command", "")
    return not command.startswith(f"{home}/.reason/bin/{server} hook ")


def migrate(path):
    if not path.is_file() or path.is_symlink():
        return
    original = path.read_text()
    if server not in original:
        return
    if path.suffix == ".toml":
        data = tomlkit.parse(original)
        servers = data.get("mcp_servers", {})
        if server not in servers:
            return
        del servers[server]
        result = tomlkit.dumps(data)
    else:
        data = json.loads(original)
        before = json.dumps(data)
        data.get("mcpServers", {}).pop(server, None)
        if path == home / ".gemini/config/hooks.json":
            data.pop(server, None)
        hooks = data.get("hooks", {})
        for event, entries in list(hooks.items()):
            if isinstance(entries, list) and entries:
                hooks[event] = [item for item in entries if keep_hook(item)]
                if not hooks[event]:
                    del hooks[event]
        if json.dumps(data) == before:
            return
        result = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    with NamedTemporaryFile("w", dir=path.parent, delete=False) as tmp:
        tmp.write(result)
    os.replace(tmp.name, path)


for name in (
    ".codex/config.toml", ".codex/hooks.json",
    ".cursor/mcp.json", ".cursor/hooks.json",
    ".gemini/settings.json", ".gemini/config/mcp_config.json",
    ".gemini/config/hooks.json",
):
    migrate(home / name)

for directory in (".config/opencode/plugins", ".pi/agent/extensions"):
    plugin = home / directory / "reason-network.ts"
    if plugin.is_file() and "written by `reason network setup`" in plugin.read_text().split("\n", 1)[0]:
        plugin.unlink()
