"""Makes more of a sentence: the way somebody says no to a scope is the way he says no to a bipod, and what is said about
range can be said about damage. Exchanges the parts and bars that are named in a sentence, and their codes with them."""
import random
import re

PARTS = {
    "en": {"s": ["suppressor", "silencer"], "x": ["scope"], "b": ["bipod"], "m": ["big mag", "large magazine", "extended mag"], "l": ["grenade launcher", "launcher"], "r": ["laser"], "o": ["red dot"]},
    "de": {"s": ["schalldämpfer", "schalldaempfer", "schalli"], "x": ["zielfernrohr", "scope"], "b": ["zweibein", "bipod"], "m": ["großes magazin", "grosses magazin"], "l": ["granatwerfer", "werfer"], "r": ["laser"], "o": ["rotpunkt"]},
}
BARS = {
    "en": {"D": ["damage"], "R": ["range"], "A": ["accuracy"], "M": ["mobility", "movement speed"], "H": ["handling", "ads speed"]},
    "de": {"D": ["schaden"], "R": ["reichweite"], "A": ["genauigkeit", "präzision"], "M": ["tempo", "beweglichkeit", "mobilität"], "H": ["handling"]},
}
GERMAN = re.compile(r"[äöüß]|\b(ich|der|die|das|und|nicht|kein\w*|ohne|mit|aber|ist|ein\w*|für|fuer|auf|bitte|will|soll|muss|schaden|reichweite|rueckstoss|waffe|lieber|egal|brauch\w*|mag|hab\w*|noch|schnell\w*|leise|wenn|zu|mir|raus|weg|viel|mehr|weniger)\b", re.I)


def letter(code):
    """The part or bar that a code is about: "+s", "s0", "D", "D0"."""
    return code[1] if code[0] in "+-" else code[0]


def variants(text, codes, count, dice):
    language, made = "de" if GERMAN.search(text) else "en", []
    for table in (PARTS[language], BARS[language]):
        named = {}
        for key, words in table.items():
            for word in sorted(words, key=len, reverse=True):
                places = [(m.start(1), m.end(1)) for m in re.finditer(r"(?<!\w)(" + re.escape(word) + r")(?:e?s|n)?(?!\w)", text, re.I)]
                if places:
                    named[key] = places
                    break
        mine = [key for key in named if any(letter(c) == key for c in codes)]
        others = [key for key in table if not any(letter(c) == key or letter(c) == "S" and key in "MH" for c in codes)]
        for _ in range(count if mine else 0):
            pool = mine + dice.sample(others, min(len(others), len(mine)))
            into = dict(zip(mine, dice.sample(pool, len(mine))))
            if all(a == b for a, b in into.items()): continue
            new = text
            for start, end, key in sorted(((s, e, k) for k in mine for s, e in named[k]), reverse=True):
                if into[key] != key: new = new[:start] + dice.choice(table[into[key]]) + new[end:]
            made.append((new, [c.replace(letter(c), into[letter(c)]) if letter(c) in into else c for c in codes]))
    return made
