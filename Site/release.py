#!/usr/bin/env python3
"""Releases a Mac build that passed every test, and writes down what is in it.

    python3 Site/release.py OWNER/REPO COMMIT RUN_NUMBER RESULTS_FOLDER

RESULTS_FOLDER is what Tools/ci/round.sh left behind: the zipped game, its facts, and the summary of the tests.
"""
import hashlib
import json
import pathlib
import re
import subprocess
import sys
from datetime import datetime, timezone

KEEP = 6  # as many as the page shows


def gh(*arguments):
    return subprocess.run(["gh", *arguments], check=True, capture_output=True, text=True).stdout


def changes(repo, before, commit):
    """The first line of every commit since the last release, without the notes to the machines."""
    if before:
        found = json.loads(gh("api", f"repos/{repo}/compare/{before}...{commit}"))["commits"]
    else:
        found = json.loads(gh("api", f"repos/{repo}/commits?sha={commit}&per_page=12"))[::-1]
    titles = [re.sub(r"\s*\[[^\]]*\]", "", c["commit"]["message"].splitlines()[0]).strip() for c in found]
    return list(dict.fromkeys(t for t in reversed(titles) if t and not t.startswith("Merge ")))[:12]


def tests(summary, facts):
    """Which phases passed, how many tests that was, and on what."""
    engine = re.search(r"Test run with (\d+) tests? .*passed", summary)
    found, count, where = {}, 0, ""
    for line in summary.splitlines():
        if match := re.match(r"play-\S+ on (.+)", line):
            count, where = 0, match[1]
        elif re.search(r"Test Case .* passed", line):
            count += 1
        elif match := re.match(r"(?:PASS|FAIL) (\S+)", line):
            if line.startswith("PASS"):
                place = facts["system"] if where in ("", "mac") else re.sub(r", (iOS|tvOS|xrOS)-(\d+)-(\d+)$", r", \1 \2.\3", where)
                found[match[1]] = {"count": int(engine[1]) if match[1] == "package" and engine else count, "where": place}
            count, where = 0, ""
    return found


def main():
    repo, commit, number, folder = sys.argv[1], sys.argv[2], int(sys.argv[3]), pathlib.Path(sys.argv[4])
    archive = next(folder.rglob("RollCredits-mac.zip"))
    facts = json.loads(next(folder.rglob("facts.json")).read_text())
    summary = "\n".join(p.read_text() for p in sorted(folder.rglob("summary.txt")))
    releases = json.loads(gh("api", f"repos/{repo}/releases?per_page=50"))
    ours = sorted((r for r in releases if r["tag_name"].startswith("build-") and not r["draft"]), key=lambda r: -int(r["tag_name"][6:]))

    build = {
        "number": number, "version": f'{facts["version"]} ({number})', "tag": f"build-{number}", "commit": commit,
        "date": datetime.now(timezone.utc).isoformat(timespec="seconds"), "file": archive.name,
        "megabytes": round(archive.stat().st_size / 1e6), "sha256": hashlib.sha256(archive.read_bytes()).hexdigest(),
        # The newest entry of news.json that is in this build. The page tells players about it in their own words.
        "news": max(entry["id"] for entry in json.loads((pathlib.Path(__file__).parent / "news.json").read_text())),
        "changes": changes(repo, ours[0]["target_commitish"] if ours else None, commit), "tests": tests(summary, facts),
    }
    record = folder / "build.json"
    record.write_text(json.dumps(build, ensure_ascii=False, indent=1))
    notes = "\n".join(["For a Mac with Apple silicon and macOS 14 or later.", "", "## What changed", *(f"- {c}" for c in build["changes"]),
                       "", "## Tested", *(f'- {name}: {t["count"] or "passed"} on {t["where"]}' for name, t in build["tests"].items()),
                       "", f'SHA-256: `{build["sha256"]}`'])
    # A release shows up only once everything is in it.
    gh("release", "create", build["tag"], str(archive), str(record), "--repo", repo, "--target", commit, "--title", f'Roll Credits {build["version"]}', "--notes", notes, "--draft")
    gh("release", "edit", build["tag"], "--repo", repo, "--draft=false", "--latest")
    for old in ours[KEEP - 1:]:
        gh("release", "delete", old["tag_name"], "--repo", repo, "--cleanup-tag", "--yes")
    print(json.dumps(build, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
