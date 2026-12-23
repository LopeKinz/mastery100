"""Writes prepared profiles for the preview run: python3 states.py <data folder> <output folder>"""
import datetime
import json
import pathlib
import sys
import uuid
import zoneinfo

data, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
load = lambda name: json.loads((data / name).read_text(encoding="utf-8"))
weapons = [w for c in load("classes.json")["classes"] for w in load(f"weapons/{c['id']}.json")["weapons"]]
by_id = {w["id"]: w for w in weapons}
# The app keeps the dailies until midnight in Los Angeles.
today = datetime.datetime.now(zoneinfo.ZoneInfo("America/Los_Angeles")).date().isoformat()


def weapon(level, done=(), build=None, prestige=0, **counts):
    state = {"level": level, "best": level, "counts": counts, "done": list(done), "prestige": prestige}
    return state | ({"build": build} if build else {})


def state(name, level=55, prestige=0, weapons=None, counts=None, done=(), goal="closest", dailies=()):
    profile = {"id": str(uuid.uuid4()).upper(), "name": "Player 1", "created": "2026-12-01T20:00:00Z", "level": level, "prestige": prestige, "classic": False, "weapons": weapons or {}, "counts": counts or {}, "done": list(done),
               "goal": {goal: {}}, "dailies": list(dailies), "dailiesDay": today}
    if level is None: del profile["level"]
    (out / f"{name}.json").write_text(json.dumps({"version": 1, "activeID": profile["id"], "profiles": [profile]}))


out.mkdir(parents=True, exist_ok=True)
middle = {
    "han-86": weapon(58, ["smoke"], ["fss-is300", "sa-h86-465mm", "fss-fireline-grip", "schlager-visiv-5"], stormwave=31),
    "m4": weapon(30, myriad=6), "jak-12": weapon(12), "vel-46": weapon(60, ["gold"]), "mosin-nagant": weapon(48), "krait-p68": weapon(38, ["gold", "platinum"]),
}
state("middle", 55, 2, middle, {"cards-objective": 3, "operator-jae": 20, "reticles-normal": 40}, dailies=[{"kind": {"_0": "suppressed"}}, {"wins": {}}])
# Everything entered is locked or needs levels: no countable task is open.
state("early", 9, 0, {"han-86": weapon(7), "axion": weapon(1)})
state("no-level", None, 0, {"han-86": weapon(58)})
# One tap is missing for Gold.
state("gold", 55, 0, {"han-86": weapon(72, [s["id"] for s in by_id["han-86"]["special"]])})
# A gold weapon and nothing else: the next one has to be entered.
state("one-gold", 55, 2, {"han-86": weapon(72, ["gold"])})
# 33 weapons up to Harmonic Break: only the mastery camos are left.
state("mastery", 55, 10, {w["id"]: weapon(w["maxLevel"], ["harmonic-break"]) for w in weapons[:33]}, {"mercurial-drift": 41}, goal="mastery")
print("states:", *sorted(p.name for p in out.glob("*.json")))
