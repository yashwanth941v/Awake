"""Render the unsigned Sparkle feed from the matching GitHub release."""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from xml.etree import ElementTree
from xml.sax.saxutils import escape

REPO = "yashwanth941v/awake"


def release_notes(tag, notes_file):
    if notes_file:
        body = notes_file.read_text(encoding="utf-8")
    else:
        raw = subprocess.check_output([
            "gh", "release", "view", tag, "--repo", REPO, "--json", "tagName,body"
        ], timeout=30)
        release = json.loads(raw)
        if release["tagName"] != tag:
            raise ValueError(f"Expected GitHub release {tag}")
        body = release["body"]
    if not isinstance(body, str) or not body.strip():
        raise ValueError(f"Add release notes to the GitHub draft for {tag} before signing")
    return body.replace("\r\n", "\n").replace("\r", "\n").strip()


def render(version, build, signature, length, notes):
    name = f"Awake-{version}-arm64.pkg"
    return f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Awake</title>
    <sparkle:bundleIdentifier>com.yashwanth.awake</sparkle:bundleIdentifier>
    <item>
      <title>Awake {version}</title>
      <description sparkle:format="markdown">{escape(notes)}</description>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/{REPO}/releases/download/v{version}/{name}"
        sparkle:installationType="package" sparkle:edSignature="{signature}"
        length="{length}" type="application/octet-stream" />
    </item>
  </channel>
</rss>'''


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version")
    parser.add_argument("build", type=int)
    parser.add_argument("signature")
    parser.add_argument("length", type=int)
    parser.add_argument("--notes-file", type=Path)
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9]+[.][0-9]+[.][0-9]+", args.version):
        parser.error("Invalid Awake version")
    if not re.fullmatch(r"[a-zA-Z0-9+/]+=*", args.signature):
        parser.error("Invalid package signature")
    try:
        notes = release_notes("v" + args.version, args.notes_file)
        feed = render(args.version, args.build, args.signature, args.length, notes)
        # Reject characters that XML cannot represent before signing.
        ElementTree.fromstring(feed)
        sys.stdout.buffer.write((feed + "\n").encode("utf-8"))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, ElementTree.ParseError) as error:
        sys.exit(f"Cannot prepare release notes for v{args.version}: {error}")
