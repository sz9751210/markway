#!/usr/bin/env python3
"""Builds the website into build/site: English at the top, Traditional Chinese in zh-TW/.

Texts are written in both languages where they are used, as {{English||中文}}.
"""
import pathlib, re, shutil, struct

root = pathlib.Path(__file__).resolve().parent.parent
site = root / "build/site"
shutil.rmtree(site, ignore_errors=True)
(site / "zh-TW").mkdir(parents=True)

for name in ("style.css", "demo.js"):
    shutil.copy(root / "website" / name, site)
for folder in ("", "zh-TW"):
    (site / "images" / folder).mkdir(parents=True, exist_ok=True)
    for name in ("search", "quick-save", "start-page"):
        for shade in ("", "-dark"):
            shutil.copy(root / "docs/images" / folder / f"{name}{shade}.png", site / "images" / folder)
    shutil.copy(root / "website/images" / folder / "share.png", site / "images" / folder)
shutil.copy(root / "website/images/icon.png", site / "images")

source = (root / "website/index.html").read_text()
for index, folder in enumerate(("", "zh-TW")):
    size = struct.unpack(">II", (site / "images" / folder / "quick-save.png").read_bytes()[16:24])
    page = re.sub(r"\{\{(.*?)\|\|(.*?)\}\}", lambda text: text[index + 1], source)
    page = page.replace("@QW@", str(size[0])).replace("@QH@", str(size[1]))
    assert "{{" not in page and "||" not in page, "A text is missing one of its languages"
    (site / folder / "index.html").write_text(page)
print(site)
