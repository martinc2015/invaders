"""Stamp the standalone HTML in a clean Pages artifact, without editing main."""

import argparse
import hashlib
import json
import os
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ".github/workflows/version-deploy.yml"
MARKER = "<!-- INVADERS_BUILD_METADATA -->"
EDITOR_START = "<!-- INVADERS_EDITOR_CONTROLS_START -->"
EDITOR_END = "<!-- INVADERS_EDITOR_CONTROLS_END -->"
CORDOBA = ZoneInfo("America/Argentina/Cordoba")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def version_for(count):
    if count < 0:
        raise ValueError("Version history cannot have a negative length")
    return f"{1 + count // 1000}.{count % 1000:03d}"


def count_releases():
    anchors = git("log", "--first-parent", "--diff-filter=A", "--format=%H", "--", WORKFLOW)
    if not anchors:
        raise ValueError("Missing version workflow in git history")
    anchor = anchors.splitlines()[-1]
    return int(git("rev-list", "--first-parent", "--count", f"{anchor}..HEAD"))


def stamp(html, version, now, author="", pack="", loader="", *, author_page=False):
    if html.count(MARKER) != 1:
        raise ValueError("Expected one build metadata marker in index.html")
    if EDITOR_START in html or EDITOR_END in html:
        if html.count(EDITOR_START) != 1 or html.count(EDITOR_END) != 1:
            raise ValueError("Expected one pair of editor control markers")
        before, rest = html.split(EDITOR_START, 1)
        if EDITOR_END not in rest:
            raise ValueError("Editor control markers are in the wrong order")
        controls, after = rest.split(EDITOR_END, 1)
        html = before + (controls if author_page else "") + after
    author = author.strip()
    local = now.astimezone(CORDOBA)
    values = {
        "invadersBuildVersion": version,
        "invadersAuthorPage": author_page,
        "invadersPublishedText": local.strftime("%d/%m/%Y - %H:%M hs") + " (Córdoba AR)",
        "invadersCommitLogin": author if re.fullmatch(r"[A-Za-z0-9-]{1,39}", author) else "",
        "invadersMainPack": pack if re.fullmatch(r"index-[a-f0-9]{16}\.pck", pack) else "",
        "invadersLoader": loader if re.fullmatch(r"index-loader-[a-f0-9]{16}\.js", loader) else "",
    }
    metadata = "".join(f"window.{key} = {json.dumps(value)};" for key, value in values.items())
    return html.replace(MARKER, f"<script>{metadata}</script>")

def fingerprint_pack(input_dir, output_dir):
    pack = (input_dir / "index.pck").read_bytes()
    name = "index-" + hashlib.sha256(pack).hexdigest()[:16] + ".pck"
    (output_dir / name).write_bytes(pack)
    return name


def fingerprint_loader(input_dir, output_dir):
    loader = (input_dir / "index.js").read_bytes()
    name = "index-loader-" + hashlib.sha256(loader).hexdigest()[:16] + ".js"
    (output_dir / name).write_bytes(loader)
    return name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.resolve() == ROOT:
        raise ValueError("Use a separate output directory")
    args.output.mkdir(parents=True, exist_ok=True)
    source = args.input.read_text(encoding="utf-8")
    version = version_for(count_releases())
    now = datetime.now(CORDOBA)
    pack = fingerprint_pack(args.input.parent, args.output)
    loader = fingerprint_loader(args.input.parent, args.output)
    publisher = os.environ.get("INVADERS_COMMIT_LOGIN", "")
    for filename, author_page in (("index.html", False), ("editor.html", True)):
        out = stamp(source, version, now, publisher, pack, loader, author_page=author_page)
        (args.output / filename).write_text(out, encoding="utf-8")
    print(f"Órbita Cero {version}, {now.isoformat(timespec='seconds')}")


if __name__ == "__main__":
    main()
