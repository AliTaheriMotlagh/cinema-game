#!/usr/bin/env python3
"""Adds sentences to the Persian dictionary of the game, and checks them first.

    Tools/persian.py words.txt            one sentence a line: English || Persian
    Tools/persian.py words.txt --drop     takes sentences out: one English sentence a line
    Tools/persian.py --missing test.log   lists what a run of the package tests has missed, with the place in the code

A line that begins with ## is a remark. \\n stands for a new line. How the game speaks Persian is in Docs/Handover.md.
"""
import collections
import json
import pathlib
import re
import sys

BOOK = pathlib.Path(__file__).resolve().parent.parent / "Packages/CinemaKit/Sources/Wording/Resources/fa.json"
# Words that stay Latin in Persian, because they stand on the machine like that.
LATIN = {"ISO", "ND", "LUFS", "EI", "dBFS", "DIT", "REC", "STBY", "T", "k", "Photos", "Metal", "W", "A", "S", "D", "Q", "E", "B"}
HALF_SPACE = "\u200c"
BLANK = re.compile(r"\{\d+\}")


def lines(path):
    for number, line in enumerate(open(path, encoding="utf-8"), 1):
        line = line.rstrip("\n")
        if line.strip() and not line.startswith("##"):
            yield number, line


def faults(english, persian):
    """What is wrong with a sentence, in a few words."""
    words = BLANK.sub("", persian)
    if set(BLANK.findall(english)) != set(BLANK.findall(persian)):
        yield "not the same blanks"
    for word in re.findall(r"[A-Za-z]+", words):
        if word not in LATIN:
            yield f"Latin word {word}"
    if re.search(r"[0-9,;?\u064a\u0643]", words):
        yield "a figure, a mark or a letter that is not Persian"
    if "  " in persian or re.search(HALF_SPACE + r"(\s|$|[،.؟!»])", persian):
        yield "a space too many"


def missing(path):
    found = re.search(r"missing → \[(.*?)\]\n", open(path, encoding="utf-8").read(), re.S)
    places = re.findall(r'"((?:[^"\\]|\\.)*)": "((?:[^"\\]|\\.)*)"', found.group(1)) if found else []
    for sentence, place in sorted(places, key=lambda one: one[1]):
        print(place, "|", sentence.replace('\\"', '"'))
    print(len(places), "sentences have no Persian")


def main(arguments):
    if len(arguments) == 2 and arguments[0] == "--missing":
        return missing(arguments[1])
    if not arguments or arguments[0].startswith("-"):
        sys.exit(__doc__)
    book = json.load(open(BOOK, encoding="utf-8"), object_pairs_hook=collections.OrderedDict)
    before, wrong = dict(book), 0
    for number, line in lines(arguments[0]):
        if "--drop" in arguments:
            if book.pop(line.replace("\\n", "\n"), None) is None:
                print(f"{number}: not in the dictionary: {line}")
            continue
        if " || " not in line:
            print(f"{number}: no Persian: {line}")
            wrong += 1
            continue
        english, persian = (part.replace("\\n", "\n") for part in line.split(" || ", 1))
        for fault in faults(english, persian):
            print(f"{number}: {fault}: {persian}")
            wrong += 1
        if book.get(english, persian) != persian:
            print(f"{number}: was: {book[english]}")
        book[english] = persian
    if wrong:
        sys.exit(f"{wrong} faults. Nothing was written.")
    rows = (json.dumps(key, ensure_ascii=False) + ": " + json.dumps(value, ensure_ascii=False) for key, value in book.items())
    BOOK.write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    new, gone = len(book.keys() - before.keys()), len(before.keys() - book.keys())
    changed = sum(before[key] != book[key] for key in book.keys() & before.keys())
    print(f"{new} new, {changed} changed, {gone} taken out, {len(book)} in all")


main(sys.argv[1:])
