"""Apply the settings supported by the pinned Geyser-Spigot build."""
import sys
from pathlib import Path

sys.path.insert(0, "/opt/smp/python")
import yaml


def configure(server, runtime):
    path = server / "plugins/Geyser-Spigot/config.yml"
    path.parent.mkdir(parents=True, exist_ok=True)
    original = path.read_text() if path.is_file() else ""
    config = yaml.safe_load(original) if original else {"config-version": 12}
    if config.get("config-version") != 12:
        raise ValueError("Execute primeiro a migração do Geyser para o formato 12.")
    config.setdefault("java", {})["auth-type"] = "floodgate"
    bedrock = config.setdefault("bedrock", {})
    bedrock.update(address="0.0.0.0", port=19132, transport="nethernet")
    bedrock["clone-remote-port"] = False
    bedrock["webrtc-port"] = 19132
    token_file = runtime / "nethernet-token"
    if token_file.is_file():
        token = token_file.read_text().strip()
        if token:
            signaling = bedrock.setdefault("signaling", {})
            signaling.update(mode="nxs", **{"stun-discovery": False, "advertise-addresses": []})
            signaling.setdefault("nxs", {}).update(endpoint="https://nethernet.playit.gg", token=token)
            config.setdefault("advanced", {}).setdefault("bedrock", {})["webrtc-proxy-protocol-relays"] = []
    contents = yaml.safe_dump(config, allow_unicode=True, sort_keys=False)
    if contents != original:
        temp = path.with_suffix(".tmp")
        temp.write_text(contents)
        temp.chmod(0o600)
        temp.replace(path)


if __name__ == "__main__":
    try:
        configure(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, ValueError, AttributeError, TypeError, yaml.YAMLError):
        sys.exit("Geyser: falha ao configurar. Confira permissões e formato do config.yml no Crafty.")
