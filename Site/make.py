#!/usr/bin/env python3
"""Makes the download page from words.py, tested.json and the builds that passed.

    python3 Site/make.py OWNER/REPO OUT_FOLDER BUILDS_FOLDER

BUILDS_FOLDER holds one build.json for each release, newest first by number, as release.py wrote them.
"""
import html
import json
import pathlib
import shutil
import string
import sys
from datetime import datetime, timedelta, timezone

import words

HERE = pathlib.Path(__file__).resolve().parent
NEWS = json.loads((HERE / "news.json").read_text())
MONTHS_FA = "فروردین اردیبهشت خرداد تیر مرداد شهریور مهر آبان آذر دی بهمن اسفند".split()


def persian(text):
    return str(text).translate(str.maketrans("0123456789", "۰۱۲۳۴۵۶۷۸۹"))


def solar(day):
    """A Gregorian date in the calendar of Iran. Counts from 1 Farvardin 1403; the 33-year cycle holds for our lifetime."""
    year, passed = 1403, (day - datetime(2024, 3, 20)).days
    while passed >= (length := 366 if year % 33 in (1, 5, 9, 13, 17, 22, 26, 30) else 365):
        year, passed = year + 1, passed - length
    month = passed // 31 if passed < 186 else 6 + (passed - 186) // 30
    return year, month + 1, passed - (month * 31 if month < 6 else 186 + (month - 6) * 30) + 1


def date(text, lang):
    moment = datetime.fromisoformat(text.replace("Z", "+00:00"))
    if lang == "en":
        return f"{moment:%B} {moment.day}, {moment.year}"
    local = (moment.astimezone(timezone(timedelta(hours=3, minutes=30)))).replace(tzinfo=None)
    year, month, day = solar(local.replace(hour=0, minute=0, second=0, microsecond=0))
    return persian(f"{day} {MONTHS_FA[month - 1]} {year}")


def news(build, before, lang):
    """What a player will notice in a build that was not in the one before it. news.json tells it, newest first."""
    # The first release came before the news did.
    last, known = build.get("news", 1), before.get("news", 1) if before else 0
    return [line for entry in NEWS if known < entry["id"] <= last for line in entry[lang]]


def page(text, repo, site, builds, tested):
    lang = text["lang"]
    number = persian if lang == "fa" else str
    fill = {"repo": repo, "clone": html.escape(words.CLONE.format(repo=repo))}
    newest = builds[0] if builds else None
    values = {k: v for k, v in text.items() if isinstance(v, str)}
    values["footer"] = text["footer"].format(**fill)
    values["root"] = "." if lang == "fa" else ".."
    values["other_href"] = "en/" if lang == "fa" else "../"
    values["site"] = site

    more = f'<a href="#phone">{text["other_devices"]}</a>'
    if newest:
        address = f'https://github.com/{repo}/releases/download/{newest["tag"]}/{newest["file"]}'
        values["download"] = f'<a class="button" href="{address}">{text["download_button"]}</a>{more}'
        values["build_line"] = text["build_line"].format(version=newest["version"], date=date(newest["date"], lang), size=number(newest["megabytes"]))
    else:
        values["download"], values["build_line"] = more, text["no_build"]

    values["pictures"] = "\n".join(
        f'<figure><img src="{values["root"]}/pictures/{name}.jpg" alt="" loading="lazy"><figcaption>{caption}</figcaption></figure>' for name, caption in text["pictures"])

    sheets = []
    for paper, title, need, steps, note in text["sheets"]:
        points = "".join(f"<li>{s.replace('{clone}', fill['clone'])}</li>" for s in steps)
        name = ' id="phone"' if paper == "pink" else ""
        sheets.append(f'<article class="sheet {paper}"{name}><h3>{title}</h3><p class="need">{need}</p><ol>{points}</ol>{f"<p class=need>{note}</p>" if note else ""}</article>')
    values["sheets"] = "\n".join(sheets)

    rows = []
    for build, before in zip(builds[:6], [*builds[1:], None]):
        changes = "".join(f"<li>{html.escape(line)}</li>" for line in news(build, before, lang)) or f'<li>{text["small_things"]}</li>'
        rows.append(f'<div class="when"><bdi>{html.escape(build["version"])}</bdi><br>{date(build["date"], lang)}</div><ul>{changes}</ul>')
    values["history"] = "\n".join(rows) or f'<div class="when"></div><p dir="auto">{text["nothing_new"]}</p>'

    lines = []
    if newest:
        for row in tested["every_build"]:
            ran = newest["tests"].get(row["phase"])
            if ran:
                where = f' <span class="small"><bdi>{html.escape(ran["where"])}</bdi></span>' if ran.get("where") else ""
                lines.append((row["device"][lang] + where, row["what"][lang].format(count=number(ran.get("count", ""))), text["this_build"]))
    lines += [(row["device"][lang] + f' <span class="small"><bdi>{html.escape(row["where"])}</bdi></span>', row["what"][lang], date(row["date"], lang)) for row in tested["by_hand"]]
    values["tests"] = "\n".join("<tr>" + "".join(f"<td>{cell}</td>" for cell in line) + "</tr>" for line in lines)
    return string.Template((HERE / "page.html").read_text()).substitute(values)


def main():
    repo, out, folder = sys.argv[1], pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
    owner, name = repo.split("/")
    site = f"https://{owner.lower()}.github.io/{name}"
    builds = sorted((json.loads(p.read_text()) for p in folder.rglob("build.json")), key=lambda b: -b["number"])
    tested = json.loads((HERE / "tested.json").read_text())
    shutil.rmtree(out, ignore_errors=True)
    (out / "en").mkdir(parents=True)
    shutil.copytree(HERE / "pictures", out / "pictures")
    shutil.copy(HERE / "style.css", out)
    (out / "index.html").write_text(page(words.FA, repo, site, builds, tested))
    (out / "en" / "index.html").write_text(page(words.EN, repo, site, builds, tested))
    print(f"{len(builds)} builds, newest {builds[0]['version'] if builds else 'none'}")


if __name__ == "__main__":
    main()
