#!/usr/bin/env python3
"""Uploads AoEFarm.zip to the addon's CurseForge project.

    CF_API_KEY=<token> python3 .github/curseforge/upload.py AoEFarm.zip [changelog.md]

The project is the one named in the toc (## X-Curse-Project-ID), the game version the one of
the toc's ## Interface (16001 -> 1.60.1), looked up in CurseForge's own list. Without a token
or a project ID nothing is uploaded and the script ends quietly, so the release workflow works
before the CurseForge project exists.

CF_GAME_VERSION=<name> names the game version instead of the toc (for the day CurseForge
lists it under another name); --dry-run stops before the upload and prints what would be sent.
"""
import json
import os
import re
import subprocess
import sys
import tempfile

HOST = "https://wow.curseforge.com"
TOC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "AoEFarm.toc")


def toc_field(text, name):
    m = re.search(r"^## *%s: *(.+?)\s*$" % re.escape(name), text, re.M)
    return m.group(1) if m else None


def version_name(interface):
    """16001 -> "1.60.1", 120107 -> "12.1.7" """
    n = int(interface)
    return "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)


def as_numbers(name):
    parts = name.split(".")
    return tuple(int(p) for p in parts) if all(p.isdigit() for p in parts) else None


def pick_version(versions, wanted):
    """The entry of CurseForge's list for the wanted game version: that very one, else the
    newest of the same major.minor that is not newer than it (a patch CurseForge has not
    listed yet). None if there is none."""
    exact = [v for v in versions if v.get("name") == wanted]
    if exact:
        return max(exact, key=lambda v: v["id"])
    want = as_numbers(wanted)
    if not want or len(want) < 2:
        return None
    near = []
    for v in versions:
        have = as_numbers(str(v.get("name", "")))
        if have and len(have) == len(want) and have[:2] == want[:2] and have <= want:
            near.append((have, v["id"], v))
    return max(near)[2] if near else None


def curl(*args):
    out = subprocess.run(["curl", "-sS", "--fail-with-body", "-H", "X-Api-Token: " + os.environ["CF_API_KEY"], *args],
                         capture_output=True, text=True)
    if out.returncode != 0:
        sys.exit("CurseForge said no: %s %s" % (out.stdout.strip()[:500], out.stderr.strip()[:500]))
    return out.stdout


def main(argv):
    dry = "--dry-run" in argv
    args = [a for a in argv if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    zip_path = args[0]
    changelog = open(args[1], encoding="utf-8").read().strip() if len(args) > 1 else ""

    toc = open(TOC, encoding="utf-8").read()
    project = toc_field(toc, "X-Curse-Project-ID")
    version = toc_field(toc, "Version")
    interface = (toc_field(toc, "Interface") or "").split(",")[0].strip()
    if not project:
        print("no ## X-Curse-Project-ID in the toc: nothing uploaded to CurseForge")
        return
    if not os.environ.get("CF_API_KEY"):
        print("no CF_API_KEY: nothing uploaded to CurseForge")
        return

    wanted = os.environ.get("CF_GAME_VERSION") or version_name(interface)
    versions = json.loads(curl(HOST + "/api/game/versions"))
    found = pick_version(versions, wanted)
    if not found:
        major = wanted.split(".")[0] + "."
        known = sorted({str(v.get("name")) for v in versions if str(v.get("name", "")).startswith(major)})
        sys.exit("CurseForge lists no game version %s. It has: %s. Set CF_GAME_VERSION to one of them."
                 % (wanted, ", ".join(known) or "none that begin with " + major))

    metadata = {
        "displayName": "AoE Farm " + version,
        "changelog": changelog or "AoE Farm " + version,
        "changelogType": "markdown",
        "gameVersions": [found["id"]],
        "releaseType": "release",
    }
    print("project %s, game version %s (id %s), file %s" % (project, found["name"], found["id"], zip_path))
    if dry:
        print(json.dumps(metadata, indent=2))
        return
    with tempfile.NamedTemporaryFile("w", suffix=".json", encoding="utf-8") as f:
        json.dump(metadata, f)
        f.flush()
        # "<file" sends the file's content as the value of the field, whatever is in it
        answer = curl("-F", "metadata=<" + f.name, "-F", "file=@" + zip_path,
                      HOST + "/api/projects/%s/upload-file" % project)
    print("uploaded: " + answer.strip())


if __name__ == "__main__":
    main(sys.argv[1:])
