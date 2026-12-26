#!/usr/bin/env python3
"""Makes the English word list of the game: how 125 000 words are said, and the small tables of English rhythm.

    words.py FOLDER_WITH_DIZIONE FOLDER_WITH_ITS_DATA OUT.words

It asks dizione (Apache-2.0, https://github.com/n4ze3m/dizione) for every word that needs a rule, so the game only has to
look things up. Words of a film set stand in film.txt next to this script. The file: "RCWORDS1", the length of the tables,
the length of the list, and both packed with deflate. In the list one letter stands for one sound, and ~ or } in front of
it marks the strongest or the second strongest of a word.
"""
import json
import struct
import sys
import zlib
from pathlib import Path


def main():
    source, data, out = sys.argv[1:]
    sys.path.insert(0, source)
    from dizione import engine, homographs, morphology, tables
    from dizione.symbols import PHONES

    here = Path(__file__).parent
    reader = engine.Phonemizer(data)
    letter = {phone: chr(33 + i) for i, phone in enumerate(PHONES)}

    def short(phones):
        return "".join(("~" if stress == 1 else "}" if stress == 2 else "") + letter[phone] for phone, stress in phones)

    film = {}
    for line in (here / "film.txt").read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            word, said = line.split(None, 1)
            film[word] = reader._entry(word, tables._pronunciation(said.strip()))

    words = {word: engine.from_text(said) for word, said in reader.lexicon.items()}
    words |= {word: reader._entry(word, entry) for word, entry in reader.exceptions.items()}
    words |= film
    lines = [word + "\t" + short(phones) for word, phones in words.items() if word.isascii() and "\t" not in word]
    listing = "\n".join(sorted(lines, key=lambda line: line.split("\t")[0].encode())) + "\n"

    meanings = json.loads((Path(data) / "homographs.json").read_text(encoding="utf-8"))
    for word in meanings["words"].values():
        for sense in word["senses"]:
            sense["phones"] = short(engine.from_text(sense["phones"]))
    rules = [{"word": word, "sense": sense, "when": [{"what": name, "words": sorted(some)} for name, some in conditions]}
             for word, all_rules in homographs.read_rules().items() for sense, conditions in all_rules]
    listed = {
        "functions": {word: [kind, short(form)] + ([short(final)] if final else []) for word, (kind, form, final) in reader.functions.items()},
        "phrases": {" ".join(key): [kind, " ".join(short(form) for form in forms)] + ([short(final)] if final else []) for key, (kind, forms, final) in reader.phrases.items()},
        "letters": {key: short(engine.from_text(value)) for key, value in tables.mapping("letters.txt").items()},
        "endings": [[ending, short(phones)] for ending, phones in morphology._ENDINGS],
        "beginnings": [[beginning, short(plain), short(stressed)] for beginning, (plain, stressed) in morphology._PREFIXES],
        "british": [list(pair) for pair in morphology._BRITISH],
        "classes": {name: some.split() for name, some in homographs._CLASSES},
        "homographs": {word: {"senses": entry["senses"], "model": entry["model"]} for word, entry in meanings["words"].items()},
        "shared": meanings["pooled"], "plurals": meanings.get("plural_bases", []), "rules": rules,
        # Written by hand, so nobody has to ask what is meant.
        "sure": sorted(word for word in {**reader.exceptions, **film} if reader.homographs.covers(word)),
    }

    def pack(text):
        squeeze = zlib.compressobj(9, zlib.DEFLATED, -15)
        return squeeze.compress(text.encode()) + squeeze.flush()

    first, second = pack(json.dumps(listed, ensure_ascii=False, separators=(",", ":"))), pack(listing)
    with open(out, "wb") as f:
        f.write(b"RCWORDS1" + struct.pack("<II", len(first), len(second)) + first + second)
    print(out, len(lines), "words,", round((16 + len(first) + len(second)) / 1e6, 2), "MB, unpacked", round(len(listing) / 1e6, 2), "MB")


main()
