"""Check local inline Markdown links in the README and documentation."""

import re
from pathlib import Path
from urllib.parse import unquote, urlsplit


def anchors(path):
    text = path.read_text()
    names = set(re.findall(r'<a (?:id|name)="([^"]+)"', text))
    for heading in re.findall(r"^#+ (.+)$", text, re.MULTILINE):
        names.add(re.sub(r"[^\w -]", "", heading.lower()).replace(" ", "-"))
    return names


errors = []
for page in [Path("README.md"), *Path("docs").rglob("*.md")]:
    for match in re.finditer(r"\]\(([^)\s]+)\)", page.read_text()):
        link = urlsplit(match[1])
        if link.scheme or link.netloc:
            continue
        target = page.parent / unquote(link.path) if link.path else page
        if not target.exists() or (
            link.fragment and target.suffix == ".md" and unquote(link.fragment) not in anchors(target)
        ):
            errors.append(f"{page} links to missing destination {match[1]}")

if errors:
    raise SystemExit("\n".join(errors))
