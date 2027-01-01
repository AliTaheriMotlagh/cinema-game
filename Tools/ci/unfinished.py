"""Says which tests of a log of Swift Testing have begun and not ended: python3 unfinished.py package.log"""
import re
import sys

LINE = re.compile(r'^\S+\s+Test (?:case passing .*? to )?("(?:[^"\\\\]|\\\\.)*"|\w+\([^)]*\)) (.*)')


def unfinished(lines):
    """The names, in the order in which they began, with how many of their cases are still on their way."""
    begun, cases = {}, {}
    for line in lines:
        found = LINE.match(line)
        if not found:
            continue
        name, rest = found.groups()
        if "Test case" in line.split(name)[0]:
            cases[name] = cases.get(name, 0) + (1 if rest.startswith("started") else -1 if re.search(r"(passed|failed) after", rest) else 0)
        elif rest.startswith("started"):
            begun[name] = True
        elif re.search(r"(passed|failed) after|skipped", rest):
            begun.pop(name, None)
    return [(name, max(0, cases.get(name, 0))) for name in begun]


if __name__ == "__main__":
    with open(sys.argv[1], errors="replace") as log:
        for name, open_cases in unfinished(log):
            print(f"Not ended: {name}" + (f", {open_cases} cases" if open_cases else ""))
