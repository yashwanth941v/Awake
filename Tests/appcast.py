"""Exercise the publisher's real feed generator without GitHub or signing keys."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
from xml.etree import ElementTree as ET

root = Path(__file__).resolve().parents[1]
sparkle = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
cmd = ["/usr/bin/python3", str(root / "Tools/appcast.py"), "1.2.3", "58", "abc+/==", "456"]
notes = "## What’s new 🚀\n\n- **Sleep** & <power> ]]>\n- [Read more](https://example.org/?a=1&b=2)"


def generate(tag="v1.2.3", body=notes, fail=False, extra=()):
    env = dict(os.environ, PATH=str(work), RESPONSE=json.dumps({"body": body, "tagName": tag}))
    result = subprocess.run(cmd + list(extra), capture_output=True, env=env)
    if fail:
        assert result.returncode and not result.stdout, result
        return
    assert result.returncode == 0, result.stderr
    channel = ET.fromstring(result.stdout).find("channel")
    assert channel.findtext(sparkle + "bundleIdentifier") == "com.yashwanth.awake"
    item, = channel.findall("item")
    description, = item.findall("description")
    assert description.attrib == {sparkle + "format": "markdown"}
    assert description.text == notes and not list(description)
    assert item.findtext(sparkle + "version") == "58"
    assert item.findtext(sparkle + "shortVersionString") == "1.2.3"
    assert item.findtext(sparkle + "minimumSystemVersion") == "14.0"
    enclosure, = item.findall("enclosure")
    assert enclosure.attrib == {
        "url": "https://github.com/yashwanth941v/awake/releases/download/v1.2.3/Awake-1.2.3-arm64.pkg",
        sparkle + "installationType": "package", sparkle + "edSignature": "abc+/==",
        "length": "456", "type": "application/octet-stream"
    }


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    gh = work / "gh"
    gh.write_text("""#!/bin/sh
[ "$*" = "release view v1.2.3 --repo yashwanth941v/awake --json tagName,body" ] || exit 1
printf '%s' "$RESPONSE"
""")
    gh.chmod(0o700)
    generate(body=notes.replace("\n", "\r\n"))
    generate(tag="v1.2.4", fail=True)
    for bad in ("  \n", None, "invalid\x00xml"):
        generate(body=bad, fail=True)
    gh.unlink()
    generate(fail=True)
    local = work / "local notes.md"
    local.write_text(notes, encoding="utf-8")
    generate(extra=("--notes-file", local))

print("Sparkle release notes and package metadata checks passed.")
