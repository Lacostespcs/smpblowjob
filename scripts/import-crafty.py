"""Import the SMP through the Crafty 4.11.1 API used by its own wizard."""
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

PANEL = "https://127.0.0.1:8443/api/v2"
NAME = "Minecraft SMP (Codespaces)"
COMMAND = "/opt/smp/start-paper.sh -Xms1G -Xmx2G"
ARCHIVE = "smp-codespaces.zip"


class ApiError(Exception):
    pass


class Crafty:
    def __init__(self, token):
        self.token = token
        # Crafty creates a self-signed certificate. All calls stay on loopback.
        self.connection = urllib.request.build_opener(
            urllib.request.ProxyHandler({}),
            urllib.request.HTTPSHandler(context=ssl._create_unverified_context()),
        )

    def request(self, method, path, body=None):
        headers = {"Content-Type": "application/json"}
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        payload = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(PANEL + path, data=payload, method=method, headers=headers)
        with self.connection.open(request, timeout=15) as response:
            result = json.load(response)
        if result.get("status") != "ok":
            raise ApiError(path)
        return result.get("data")


def import_server(data):
    api = Crafty(os.getenv("CRAFTY_API_TOKEN"))
    if not api.token:
        credentials = json.loads((data / "crafty/config/default-creds.txt").read_text())
        login = {key: credentials[key] for key in ("username", "password")}
        api.token = api.request("POST", "/auth/login", login)["token"]
    existing = [server for server in api.request("GET", "/servers") if server.get("server_name") == NAME]
    if len(existing) > 1:
        raise ApiError("mais de um SMP cadastrado")
    if existing:
        server_id = existing[0]["server_id"]
    else:
        result = api.request("POST", "/servers", {
            "name": NAME,
            "monitoring_type": "minecraft_java",
            "minecraft_java_monitoring_data": {"host": "127.0.0.1", "port": 25565},
            "create_type": "minecraft_java",
            "minecraft_java_create_data": {
                "create_type": "import_server",
                "import_server_create_data": {
                    "archive_name": ARCHIVE,
                    "archive_internal_path": "SMP/",
                    "jarfile": "paper.jar",
                    "mem_min": 1,
                    "mem_max": 2,
                    "server_properties_port": 25565,
                },
            },
        })
        server_id = result["new_server_id"]

    if not re.fullmatch(r"[a-f0-9-]{36}", server_id):
        raise ApiError("ID inesperado na API")
    server = data / "crafty/servers" / server_id
    for _ in range(45):
        if (server / "smp-versions.txt").is_file() and (server / "plugins/SmpPvp.jar").is_file():
            break
        time.sleep(1)
    else:
        raise ApiError("importação ainda não concluída")

    details = api.request("GET", f"/servers/{server_id}")
    if details["executable"] != "paper.jar":
        raise ApiError("executável inesperado")
    if details["execution_command"] != COMMAND or not details["auto_start"]:
        api.request("PATCH", f"/servers/{server_id}", {
            "execution_command": COMMAND,
            "stop_command": "stop",
            "auto_start": True,
        })
    return server_id


if __name__ == "__main__":
    try:
        print(import_server(Path(sys.argv[1])))
    except urllib.error.HTTPError as error:
        sys.exit(f"Crafty: API retornou HTTP {error.code}. Veja o painel.")
    except (ApiError, KeyError, OSError, TypeError, ValueError):
        sys.exit("Crafty: não foi possível concluir a importação pela API. Veja o painel.")
