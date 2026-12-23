"""Trains the network that reads what a player wishes from a weapon, and writes Mastery100/Resources/wish.bin.

    python tools/wish/train.py <data folder>          needs torch, numpy and swiftc; about ten minutes on an ordinary computer
    python tools/wish/train.py <data folder> --test   only measures what is there

Every line in sentences/ is "sentence || codes". D damage, R range, A accuracy, M mobility, H handling, S fast in general:
it matters. +s wants a suppressor, -s wants none; x scope, b bipod, m large magazine, l launcher, v visible laser, r any laser,
o optic. With a 0 behind it a bar or a part does not matter, which is the same as not naming it. The files in test/ are never
learnt from: only they say how good it is.
"""
import io
import json
import os
import pathlib
import random
import re
import struct
import subprocess
import sys
import tempfile

import numpy as np
import torch
from torch import nn

import augment

HERE = pathlib.Path(__file__).resolve().parent
APP = HERE.parent.parent
OUT = APP / "Mastery100" / "Resources" / "wish.bin"
BARS, PARTS = "DRAMH", "sxbmlvro"
BUCKETS, WIDTH, MEMORY, HINTS, OUTPUTS = 8192, 48, 72, 26, 5 + 3 * 8


def lines(folder): return [l.rstrip("\n") for f in sorted((HERE / "sentences" / folder).glob("*.txt")) for l in io.open(f, encoding="utf-8") if "||" in l]


def meaning(line):
    """What is wanted: five bars (0 or 1), eight parts (1 wanted, -1 ruled out), and whether "fast" left open which of the two."""
    wanted, fast = np.zeros(13, int), False
    for code in line.split("||")[1].split():
        if code[0] in "wg^" or code.startswith("+^"): continue
        if code[0] in "+-": wanted[5 + PARTS.index(code[1])] = 1 if code[0] == "+" else -1
        elif code == "S": wanted[3] = wanted[4] = 1; fast = True
        elif len(code) == 1: wanted[BARS.index(code)] = 1
    return wanted, fast


class Signals:
    """The app's own code turns words into numbers, so both always agree."""
    def __init__(self, data):
        self.data, self.folder = data, tempfile.mkdtemp()
        self.tool = os.path.join(self.folder, "signals.exe")
        main = os.path.join(self.folder, "main.swift")
        pathlib.Path(main).write_text((HERE / "signals.swift").read_text(encoding="utf-8"), encoding="utf-8")
        subprocess.run(["swiftc", "-swift-version", "5", "-O", *map(str, (APP / "Mastery100" / "Model").glob("*.swift")), main, "-o", self.tool], check=True, env=os.environ | {"MIMALLOC_DISABLE_REDIRECT": "1"})

    def __call__(self, rows):
        path = os.path.join(self.folder, "rows.txt")
        io.open(path, "w", encoding="utf-8", newline="\n").write("\n".join(rows) + "\n")
        out = subprocess.run([self.tool, self.data, path], check=True, capture_output=True, text=True, encoding="utf-8").stdout.splitlines()
        assert len(out) == len(rows), "a sentence got lost"
        return [(s["words"][:60] or [[0]], np.array(s["hints"], np.float32), *meaning(row), row) for s, row in zip(map(json.loads, out), rows)]


class Net(nn.Module):
    def __init__(self):
        super().__init__()
        self.vectors = nn.EmbeddingBag(BUCKETS, WIDTH, mode="sum", padding_idx=0)
        self.memory = nn.GRU(WIDTH, MEMORY, bidirectional=True, batch_first=True)
        self.out, self.drop = nn.Linear(4 * MEMORY + HINTS, OUTPUTS), nn.Dropout(0.35)
        nn.init.normal_(self.vectors.weight, 0, 0.1)

    def forward(self, buckets, starts, lengths, hints):
        words, longest, i = self.vectors(buckets, starts), max(lengths), 0
        rows = words.new_zeros(len(lengths), longest, WIDTH)
        for n, length in enumerate(lengths): rows[n, :length] = words[i:i + length]; i += length
        packed = nn.utils.rnn.pack_padded_sequence(self.drop(rows), torch.tensor(lengths), batch_first=True, enforce_sorted=False)
        states, _ = nn.utils.rnn.pad_packed_sequence(self.memory(packed)[0], batch_first=True, total_length=longest)
        there = (torch.arange(longest)[None] < torch.tensor(lengths)[:, None])[..., None]
        whole = torch.cat([states.masked_fill(~there, -1e4).max(1)[0], (states * there).sum(1) / there.sum(1)], 1)
        return self.out(torch.cat([self.drop(whole), hints], 1))


def batch(rows, dice=None):
    buckets, starts, lengths = [], [], []
    for words, *_ in rows:
        for ids in words:
            starts.append(len(buckets))
            # While learning, a word now and then goes without its name or some of its letters, so that the rest has to do.
            if dice: ids = [i for n, i in enumerate(ids) if dice.random() > (0.3 if n == 0 else 0.1)]
            buckets += ids or [0]
        lengths.append(len(words))
    hints = torch.tensor(np.stack([r[1] for r in rows]))
    if dice: hints = hints * (torch.rand(len(rows), 1) > 0.15)
    return torch.tensor(buckets), torch.tensor(starts), lengths, hints


def learn(rows, seed, epochs, teacher=None):
    torch.manual_seed(seed)
    dice, net = random.Random(seed), Net()
    steps = epochs * (len(rows) // 96 + 1)
    best = torch.optim.AdamW(net.parameters(), lr=3e-3, weight_decay=0.03)
    pace = torch.optim.lr_scheduler.OneCycleLR(best, 4e-3, total_steps=steps, pct_start=0.15)
    order = list(range(len(rows)))
    for _ in range(epochs):
        net.train(); dice.shuffle(order)
        for i in range(0, len(order), 96):
            some = order[i:i + 96]; mine = [rows[n] for n in some]
            result, wanted = net(*batch(mine, dice)), torch.tensor(np.stack([r[2] for r in mine]))
            loss = nn.functional.binary_cross_entropy_with_logits(result[:, :5], wanted[:, :5].float(), reduction="none").sum(1).mean() + nn.functional.cross_entropy(result[:, 5:].reshape(-1, 3), (wanted[:, 5:] % 3).reshape(-1), reduction="none").view(-1, 8).sum(1).mean()
            if teacher is not None:
                # What several networks think together is a better teacher than the bare codes.
                wise = teacher[some]
                soft = nn.functional.binary_cross_entropy_with_logits(result[:, :5], torch.sigmoid(wise[:, :5]), reduction="none").sum(1).mean() - (torch.softmax(wise[:, 5:].view(-1, 8, 3), 2) * torch.log_softmax(result[:, 5:].view(-1, 8, 3), 2)).sum((1, 2)).mean()
                loss = 0.4 * loss + 0.6 * soft
            best.zero_grad(); loss.backward(); nn.utils.clip_grad_norm_(net.parameters(), 1.0); best.step(); pace.step()
    return net.eval()


def think(net, rows):
    with torch.no_grad(): return torch.cat([net(*batch(rows[i:i + 256])) for i in range(0, len(rows), 256)])


def decide(result):
    parts = result[:, 5:].view(-1, 8, 3).argmax(2); parts[parts == 2] = -1
    return torch.cat([(result[:, :5] > 0).int(), parts], 1).numpy()


def is_right(found, wanted, fast):
    for b in range(5):
        if wanted[b] and not found[b] and not (fast and b > 2 and (found[3] or found[4])) or found[b] and not wanted[b]: return False
    x, v, r, o = (5 + PARTS.index(p) for p in "xvro")
    for p in range(5, 13):
        if found[p] == wanted[p]: continue
        # A scope is an optic, and without any laser there is no visible one.
        if p == o and (wanted[p] == 0 and found[p] == 1 and wanted[x] == 1 or wanted[p] == -1 and found[x] == -1) or p == x and wanted[p] == -1 and found[o] == -1 or p == v and wanted[p] == -1 and found[r] == -1: continue
        return False
    return True


def is_turned(found, wanted): return any(wanted[p] and found[p] == -wanted[p] for p in range(5, 13))


def report(title, found, rows):
    right, turned = sum(is_right(f, r[2], r[3]) for f, r in zip(found, rows)), sum(is_turned(f, r[2]) for f, r in zip(found, rows))
    print(f"{title}: {right} of {len(rows)} right ({100 * right / len(rows):.0f}%), {turned} turned around", flush=True)


def by_words(rows): return [np.concatenate([r[1][:5], r[1][10:18] - r[1][18:26]]).astype(int) for r in rows]


def write(net, path):
    """The vectors as bytes with a scale each, everything else as it is."""
    vectors = net.vectors.weight.detach().numpy(); scales = np.abs(vectors).max(1) / 127; scales[scales == 0] = 1
    state = net.memory.state_dict()
    with open(path, "wb") as file:
        file.write(struct.pack("<5f", BUCKETS, WIDTH, MEMORY, HINTS, OUTPUTS)); file.write(scales.astype("<f4").tobytes())
        file.write(np.round(vectors / scales[:, None]).clip(-127, 127).astype(np.int8).tobytes())
        for end in ("", "_reverse"):
            for name in ("weight_ih", "weight_hh", "bias_ih", "bias_hh"): file.write(state[f"{name}_l0{end}"].numpy().astype("<f4").tobytes())
        file.write(net.out.weight.detach().numpy().astype("<f4").tobytes()); file.write(net.out.bias.detach().numpy().astype("<f4").tobytes())


if __name__ == "__main__":
    torch.set_num_threads(max(1, (os.cpu_count() or 2) // 2))
    signals = Signals(sys.argv[1])
    tests = {f.stem: signals([l.rstrip("\n") for l in io.open(f, encoding="utf-8") if "||" in l]) for f in sorted((HERE / "sentences" / "test").glob("*.txt"))}
    everything = sum(tests.values(), [])
    for name, rows in tests.items(): report(f"{name:9} single words", by_words(rows), rows)
    report("all       single words", by_words(everything), everything)
    if "--test" in sys.argv: sys.exit()
    # The plain ways to say it, which must never go wrong, count three times.
    plain = [l.rstrip("\n") for l in io.open(HERE / "sentences" / "train" / "known.txt", encoding="utf-8") if "||" in l]
    known, dice = lines("train") + 2 * plain, random.Random(5)
    more = [f"{t} || {' '.join(c)}" for l in known for t, c in augment.variants(l.split("||")[0].strip(), [c for c in l.split("||")[1].split() if c[0] not in "wg^" and not c.startswith("+^")], 3, dice)]
    print(f"{len(known)} sentences to learn from, {len(more)} more with other parts and bars", flush=True)
    rows = signals(known + more)
    teachers = [learn(rows, seed, 24) for seed in range(4)]
    report("one of the teachers", decide(think(teachers[0], everything)), everything)
    report("all teachers together", decide(sum(think(t, everything) for t in teachers)), everything)
    net = learn(rows, 11, 40, teacher=sum(think(t, rows) for t in teachers) / len(teachers))
    for name, test in tests.items(): report(f"{name:9} network", decide(think(net, test)), test)
    report("all       network", decide(think(net, everything)), everything)
    write(net, OUT)
    print(OUT.relative_to(APP), OUT.stat().st_size, "bytes")
