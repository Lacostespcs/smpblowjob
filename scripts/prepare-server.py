"""Prepare a repeatable Crafty import from the published server and plugin artifacts."""
import hashlib
import json
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

scripts = Path(__file__).resolve().parent
root = Path(sys.argv[1])
server = root / "SMP"
build = root / "build"
server.mkdir()
build.mkdir()
versions = json.loads((scripts / "versions.json").read_text())


def download(target, url, algorithm, expected):
    subprocess.run(
        ["curl", "-fsSL", "--retry", "3", "--max-time", "180", url, "-o", target],
        check=True,
    )
    with target.open("rb") as stream:
        actual = hashlib.file_digest(stream, algorithm).hexdigest()
    if actual != expected:
        sys.exit(f"Checksum inválido: {target.name}")


for relative, (version, url, algorithm, expected) in versions.items():
    print(f"{relative}: {version}", flush=True)
    target = server / relative
    target.parent.mkdir(exist_ok=True)
    download(target, url, algorithm, expected)

maven = "https://repo.maven.apache.org/maven2"
# Dependências de compilação referenciadas pelo Paper API e ausentes do bundle.
download(build / "annotations.jar",
         f"{maven}/org/jetbrains/annotations/26.0.2/annotations-26.0.2.jar",
         "sha256", "2037be378980d3ba9333e97955f3b2cde392aa124d04ca73ce2eee6657199297")
download(build / "guava.jar",
         f"{maven}/com/google/guava/guava/33.5.0-jre/guava-33.5.0-jre.jar",
         "sha256", "1e301f0c52ac248b0b14fdc3d12283c77252d4d6f48521d572e7d8c4c2cc4ac7")

with zipfile.ZipFile(server / "paper.jar") as paper:
    for item in paper.namelist():
        if item.startswith("META-INF/libraries/") and item.endswith(".jar"):
            (build / Path(item).name).write_bytes(paper.read(item))


def configure_resource(jar, resource, destination, settings):
    with zipfile.ZipFile(server / "plugins" / jar) as plugin:
        text = plugin.read(resource).decode()
    for key, value in settings.items():
        text, replacements = re.subn(rf"^{re.escape(key)}:.*$", lambda _: f"{key}: {value}", text, flags=re.M)
        if replacements != 1:
            sys.exit(f"{key} não encontrado em {jar}/{resource}")
    target = server / "plugins" / destination
    target.parent.mkdir(exist_ok=True)
    target.write_text(text)


configure_resource("EssentialsX.jar", "config.yml", "Essentials/config.yml", {
    "currency-symbol": "'Ficha '",
    "starting-balance": "0",
})
configure_resource("EconomyShopGUI.jar", "config.yml", "EconomyShopGUI/config.yml", {
    "language-file": "lang-pt.yml",
    "locale": "pt-BR",
    "economy-provider": "VAULT",
})
configure_resource("EconomyShopGUI.jar", "LanguageFiles/lang-pt.yml", "EconomyShopGUI/LanguageFiles/lang-pt.yml", {
    "inventory-main-shop-title": "'&2&lFeira da Vila'",
    "shop-prefix": "'&2&lFeira da Vila &8>> '",
})
(server / "server.properties").write_text(
    "online-mode=true\nenforce-secure-profile=false\nserver-port=25565\n"
    "server-ip=\nwhite-list=false\nenable-rcon=false\nspawn-protection=0\nmotd=Minecraft SMP\n"
)
(server / "eula.txt").write_text("eula=false\n")
(server / "smp-versions.txt").write_text(
    "Crafty 4.11.1\nJava Temurin 25\nPlayit 2.1.0\n"
    + "".join(f"{k}: {v[0]}\n" for k, v in versions.items())
    + "SmpPvp 1.0.0\n"
)
shutil.copytree(scripts / "pvp", build / "source")
