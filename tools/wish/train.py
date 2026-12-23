"""Trains the network that reads what a player wishes from a weapon, and writes Mastery100/Resources/wish.bin.

    python tools/wish/train.py <data folder>

Every line in sentences/ is "sentence || codes". D damage, R range, A accuracy, M mobility, H handling, S fast in general:
it matters. +s wants a suppressor, -s wants none; x scope, b bipod, m large magazine, l launcher, v visible laser, r any laser,
o optic. With a 0 behind it a bar or a part does not matter, which is the same as not naming it. The files in test/ are never
learnt from: only they say how good it is.

Needs swiftc, numpy, transformers and torch with an NVIDIA graphics card. The first time it fetches XLM-RoBERTa (1.1 GB) and
takes about an hour; as long as the sentences and their codes stay the same (teach.py keeps its part) a quarter of an hour.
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
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import torch
from torch import nn

import augment

HERE = pathlib.Path(__file__).resolve().parent
APP = HERE.parent.parent
OUT = APP / "Mastery100" / "Resources" / "wish.bin"
BARS, PARTS = "DRAMH", "sxbmlvro"
BUCKETS = int(re.search(r"let buckets = ([\d_]+)", (APP / "Mastery100" / "Model" / "WishNet.swift").read_text(encoding="utf-8"))[1])
WIDTH, MEMORY, HINTS, OUTPUTS = 64, 128, 26, 5 + 3 * 8


def lines(file): return [line.rstrip("\n") for line in io.open(file, encoding="utf-8") if "||" in line]


def text(line): return line.split("||")[0].strip()


def bare(sentence):
    """Without capitals and signs, as the network sees it."""
    return " ".join(re.findall(r"\w+", sentence.lower()))


def meaning(line):
    """What is wanted: five bars (0 or 1), eight parts (1 wanted, -1 ruled out), and whether "fast" left open which of the two."""
    wanted, fast = np.zeros(13, int), False
    for code in line.split("||")[1].split():
        if code[0] in "+-": wanted[5 + PARTS.index(code[1])] = 1 if code[0] == "+" else -1
        elif code == "S": wanted[3] = wanted[4] = 1; fast = True
        elif len(code) == 1: wanted[BARS.index(code)] = 1
    return wanted, fast


class Numbers:
    """What the network sees of many sentences: the buckets of all words in one row, where every word and every sentence begins
    in it, and what the word rules say."""
    def __init__(self, parts):
        buckets, words, sentences, hints = (np.concatenate(part) for part in zip(*parts))
        self.buckets, self.hints = buckets, hints
        self.words, self.sentences = (np.concatenate([[0], np.cumsum(count)]) for count in (words, sentences))

    def batch(self, some, dice=None):
        first, last = self.sentences[some], self.sentences[some + 1]
        words = spread(first, last); start, end = self.words[words], self.words[words + 1]
        buckets, starts, hints = self.buckets[spread(start, end)].copy(), np.cumsum(end - start) - (end - start), self.hints[some]
        if dice is not None:
            # While learning, a word now and then goes without its name or some of its letters, so that the rest has to do.
            gone = dice.random(len(buckets)) < 0.1; gone[starts] = dice.random(len(starts)) < 0.3; buckets[gone] = 0
            hints = hints * (dice.random((len(some), 1)) > 0.15)
        return [torch.from_numpy(part).cuda() for part in (buckets, starts, last - first, hints.astype(np.float32))]


def spread(first, last):
    """All places from every first one up to its last one, in one row."""
    count = last - first
    return np.repeat(first - np.cumsum(count) + count, count) + np.arange(count.sum())


class Signals:
    """The app's own code turns words into numbers, so both always agree."""
    def __init__(self, data):
        self.data, self.folder = data, pathlib.Path(tempfile.mkdtemp())
        main = self.folder / "main.swift"
        main.write_text((HERE / "signals.swift").read_text(encoding="utf-8"), encoding="utf-8")
        subprocess.run(["swiftc", "-swift-version", "5", "-O", *map(str, (APP / "Mastery100" / "Model").glob("*.swift")), str(main), "-o", str(self.folder / "signals.exe")], check=True, env=os.environ | {"MIMALLOC_DISABLE_REDIRECT": "1"})

    def __call__(self, texts):
        # Each with its own data in memory, so not one for every core.
        with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) // 2)) as many: return Numbers(list(many.map(self.read, [(i, texts[i:i + 5_000]) for i in range(0, len(texts), 5_000)])))

    def read(self, job):
        path = self.folder / f"{job[0]}.txt"
        io.open(path, "w", encoding="utf-8", newline="\n").writelines(f"{one} ||\n" for one in job[1])
        found = [json.loads(line) for line in subprocess.run([str(self.folder / "signals.exe"), self.data, str(path)], check=True, capture_output=True, text=True, encoding="utf-8").stdout.splitlines()]
        assert len(found) == len(job[1]), "a sentence got lost"
        words = [one["words"][:60] or [[0]] for one in found]
        return np.array([b for one in words for word in one for b in word], np.int64), np.array([len(word) for one in words for word in one]), np.array([len(one) for one in words]), np.array([one["hints"] for one in found], np.float32)


class Net(nn.Module):
    def __init__(self):
        super().__init__()
        self.vectors = nn.EmbeddingBag(BUCKETS, WIDTH, mode="sum", padding_idx=0)
        self.memory = nn.GRU(WIDTH, MEMORY, bidirectional=True, batch_first=True)
        self.out, self.drop = nn.Linear(4 * MEMORY + HINTS, OUTPUTS), nn.Dropout(0.25)
        nn.init.normal_(self.vectors.weight, 0, 0.1)

    def forward(self, buckets, starts, lengths, hints):
        there = torch.arange(int(lengths.max()), device=buckets.device)[None] < lengths[:, None]
        rows = torch.zeros(*there.shape, WIDTH, device=buckets.device); rows[there] = self.vectors(buckets, starts)
        packed = nn.utils.rnn.pack_padded_sequence(self.drop(rows), lengths.cpu(), batch_first=True, enforce_sorted=False)
        states, _ = nn.utils.rnn.pad_packed_sequence(self.memory(packed)[0], batch_first=True, total_length=there.shape[1])
        there = there[..., None]
        whole = torch.cat([states.masked_fill(~there, -1e4).max(1)[0], (states * there).sum(1) / there.sum(1)], 1)
        return self.out(torch.cat([self.drop(whole), hints], 1))


def by_codes(result, wanted):
    """How far off the codes, for every sentence."""
    bars = nn.functional.binary_cross_entropy_with_logits(result[:, :5], wanted[:, :5].float(), reduction="none").sum(1)
    return bars + nn.functional.cross_entropy(result[:, 5:].reshape(-1, 3), (wanted[:, 5:] % 3).reshape(-1), reduction="none").view(-1, 8).sum(1)


def by_teachers(result, thoughts):
    """How far off what the teachers think, which also says how sure they are."""
    bars = nn.functional.binary_cross_entropy_with_logits(result[:, :5], torch.sigmoid(thoughts[:, :5]), reduction="none").sum(1)
    return bars - (torch.softmax(thoughts[:, 5:].view(-1, 8, 3), 2) * torch.log_softmax(result[:, 5:].view(-1, 8, 3), 2)).sum((1, 2))


def learn(numbers, wanted, thoughts, trust, weight, epochs=24, size=768):
    """`trust`: how much the teachers count next to the codes. `weight`: how much the sentence counts next to the others."""
    torch.manual_seed(1)
    dice, net, count = np.random.default_rng(1), Net().cuda(), len(thoughts)
    wanted, thoughts, trust, weight = (part.cuda() for part in (wanted, thoughts, trust, weight))
    best = torch.optim.AdamW(net.parameters(), lr=8e-3, weight_decay=0.02)
    pace = torch.optim.lr_scheduler.OneCycleLR(best, 8e-3, total_steps=epochs * (count // size + 1), pct_start=0.1)
    net.train()
    for epoch in range(epochs):
        order = dice.permutation(count)
        for i in range(0, count, size):
            some = order[i:i + size]; result = net(*numbers.batch(some, dice)); some = torch.from_numpy(some).cuda()
            loss = trust[some] * by_teachers(result, thoughts[some]) + (1 - trust[some]) * by_codes(result, wanted[some])
            best.zero_grad(); (weight[some] * loss).mean().backward(); nn.utils.clip_grad_norm_(net.parameters(), 1.0); best.step(); pace.step()
        print(f"round {epoch + 1} of {epochs}", flush=True)
    return net.eval()


def think(net, numbers, count):
    with torch.no_grad(): return torch.cat([net(*numbers.batch(np.arange(i, min(i + 1_024, count)))).cpu() for i in range(0, count, 1_024)])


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


def report(title, found, tests):
    """`found` for the sentences of all test files, one after the other."""
    shares, all, turned = [], 0, 0
    for name, rows in tests.items():
        mine = list(zip(found, map(meaning, rows))); found = found[len(rows):]
        right = sum(is_right(f, *m) for f, m in mine); all += right; turned += sum(any(w and f == -w for f, w in zip(f[5:], m[0][5:])) for f, m in mine)
        shares.append(f"{name} {100 * right / len(rows):.0f}")
    print(f"{title}: {100 * all / sum(map(len, tests.values())):.1f} percent right ({', '.join(shares)}), {turned} turned around", flush=True)


def write(net, path):
    """The vectors as bytes with a scale each, everything else as it is."""
    state = {name: part.cpu().numpy() for name, part in net.state_dict().items()}
    vectors = state["vectors.weight"]; scales = np.abs(vectors).max(1) / 127; scales[scales == 0] = 1
    with open(path, "wb") as file:
        file.write(struct.pack("<5f", BUCKETS, WIDTH, MEMORY, HINTS, OUTPUTS)); file.write(scales.astype("<f4").tobytes())
        file.write(np.round(vectors / scales[:, None]).clip(-127, 127).astype(np.int8).tobytes())
        for end in ("", "_reverse"):
            for name in ("weight_ih", "weight_hh", "bias_ih", "bias_hh"): file.write(state[f"memory.{name}_l0{end}"].astype("<f4").tobytes())
        file.write(state["out.weight"].astype("<f4").tobytes()); file.write(state["out.bias"].astype("<f4").tobytes())


if __name__ == "__main__":
    import teach
    signals = Signals(sys.argv[1])
    tests = {file.stem: lines(file) for file in sorted((HERE / "sentences" / "test").glob("*.txt"))}
    unknown = [text(line) for rows in tests.values() for line in rows]; seen, never = signals(unknown), set(map(bare, unknown))
    report("single words", np.concatenate([seen.hints[:, :5], seen.hints[:, 10:18] - seen.hints[:, 18:26]], 1).astype(int), tests)

    known = [line for file in sorted((HERE / "sentences" / "train").glob("*.txt")) for line in lines(file)]
    # The plain ways to say it. They must never go wrong, so here only the codes count, and more than the rest.
    plain, dice = set(lines(HERE / "sentences" / "train" / "known.txt")), random.Random(5)
    known += [f"{new} || {' '.join(codes)}" for line in known for new, codes in augment.variants(text(line), line.split("||")[1].split(), 3, dice)]
    # What is in a test, or was made up like it by chance, is not learnt from.
    known = [line for line in known if bare(text(line)) not in never]
    texts, wanted = [text(line) for line in known], torch.tensor(np.stack([meaning(line)[0] for line in known]))
    more, thoughts = teach.lesson(texts, wanted, by_codes, OUTPUTS, signals, HERE / "cache")
    kept = [n for n, one in enumerate(more) if bare(one) not in never]
    more, thoughts = [more[n] for n in kept], torch.cat([thoughts[:len(texts)], thoughts[len(texts):][kept]])
    agreed = [is_right(found, *meaning(line)) for found, line in zip(decide(thoughts), known)]
    trust = torch.tensor([0 if line in plain else 0.7 if ok else 0.4 for line, ok in zip(known, agreed)] + [1.0] * len(more))
    weight = torch.tensor([18.0 if line in plain else 1.0 for line in known] + [1.0] * len(more))
    print(f"{len(texts)} sentences and {len(more)} variations to learn from", flush=True)
    net = learn(signals(texts + more), torch.cat([wanted, wanted.new_zeros(len(more), 13)]), thoughts, trust, weight)
    report("the network", decide(think(net, seen, len(unknown))), tests)
    write(net, OUT)
    print(OUT.relative_to(APP), OUT.stat().st_size, "bytes")
