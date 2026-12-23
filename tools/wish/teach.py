"""The teachers of the small network: three large language models (XLM-RoBERTa, MIT licence) that have learnt from sentences/train.
They know thousands of words that are in none of these sentences, so they read new ones better than the small network could learn
to by itself. A fourth one, as it comes, makes many variations of the sentences by filling in other words, and the three say
what they think of them. The result is kept in cache/, because it only changes when the sentences or their codes do."""
import hashlib
import os
import random
import re

os.environ["USE_HUB_KERNELS"] = "NO"  # optional parts that transformers would look for on the internet every time

import numpy as np
import torch
from torch import nn
from transformers import AutoModel, AutoModelForMaskedLM, AutoTokenizer

NAME, LONGEST = "xlm-roberta-base", 64
JOINTS = [", ", ". ", " and ", ", and ", " but ", ", but ", " also ", " und ", ", und ", " aber ", ", aber ", " auch "]
tokenizer = AutoTokenizer.from_pretrained(NAME)


class Teacher(nn.Module):
    """Reads the sentence and sees what the word rules of the app say about it (`hints`)."""
    def __init__(self, hints, outputs):
        super().__init__()
        self.body = AutoModel.from_pretrained(NAME)
        self.drop, self.out = nn.Dropout(0.1), nn.Linear(2 * self.body.config.hidden_size + hints, outputs)

    def forward(self, texts, hints):
        tokens = tokenizer(texts, truncation=True, max_length=LONGEST, padding=True, return_tensors="pt").to("cuda")
        with torch.autocast("cuda", dtype=torch.bfloat16): states = self.body(**tokens).last_hidden_state.float()
        there = tokens["attention_mask"][..., None]
        whole = torch.cat([(states * there).sum(1) / there.sum(1), states.masked_fill(there == 0, -1e4).max(1)[0]], 1)
        return self.out(torch.cat([self.drop(whole), hints], 1))


def learn(texts, hints, wanted, loss, outputs, seed, epochs=5, size=32):
    torch.manual_seed(seed)
    dice, net, order = random.Random(seed), Teacher(hints.shape[1], outputs).cuda(), list(range(len(texts)))
    best = torch.optim.AdamW([{"params": net.body.parameters()}, {"params": net.out.parameters()}], weight_decay=0.01)
    pace = torch.optim.lr_scheduler.OneCycleLR(best, [2.5e-5, 1e-3], total_steps=epochs * (len(texts) // size + 1), pct_start=0.1, anneal_strategy="linear")
    net.train()
    for _ in range(epochs):
        dice.shuffle(order)
        for i in range(0, len(order), size):
            some = order[i:i + size]
            # Now and then without the word rules, so that it does not rely on them.
            seen = hints[some] * (torch.rand(len(some), 1) > 0.15)
            best.zero_grad(); loss(net([texts[n] for n in some], seen.cuda()), wanted[some].cuda()).mean().backward()
            nn.utils.clip_grad_norm_(net.parameters(), 1.0); best.step(); pace.step()
    return net.eval()


def think(net, texts, hints, outputs):
    order, result = sorted(range(len(texts)), key=lambda n: len(texts[n])), torch.zeros(len(texts), outputs)
    with torch.no_grad():
        for i in range(0, len(order), 512): some = order[i:i + 512]; result[some] = net([texts[n] for n in some], hints[some].cuda()).cpu()
    return result


def variations(sentences, each):
    """Some words are covered up and others filled in that fit the rest. And two short sentences in one breath, as people dictate them."""
    torch.manual_seed(1)
    dice, net, cover = random.Random(1), AutoModelForMaskedLM.from_pretrained(NAME).cuda().eval(), tokenizer.mask_token
    words = tokenizer.convert_ids_to_tokens(list(range(len(tokenizer))))
    useless = torch.tensor([not re.fullmatch(r"▁?[a-zA-ZäöüÄÖÜß']+|[,.?!]|▁-", word or "") for word in words]).cuda()

    def covered(sentence):
        result, share = [], dice.choice([0.12, 0.2, 0.3, 0.45])
        for word in sentence.split():
            chance = dice.random() / share
            if chance < 0.75: result.append(cover * (2 if dice.random() < 0.15 else 1))
            elif chance > 0.85: result += [word, cover] if chance < 1 else [word]  # in between it is left out
        return " ".join(result)

    lines, made = sorted((line for one in sentences for line in (covered(one) for _ in range(each)) if cover in line), key=len), set()
    with torch.no_grad(), torch.autocast("cuda", dtype=torch.bfloat16):
        for i in range(0, len(lines), 256):
            tokens = tokenizer(lines[i:i + 256], truncation=True, max_length=LONGEST, padding=True, return_tensors="pt").to("cuda"); ids = tokens["input_ids"]
            # One gap after the other, so that every new word fits the ones before it.
            while (gaps := ids == tokenizer.mask_token_id).any():
                rows = gaps.any(1).nonzero()[:, 0]; first = gaps.float().argmax(1)[rows]
                chances = net.lm_head(net.roberta(**tokens).last_hidden_state[rows, first]).float().masked_fill(useless, -1e4).topk(40, 1)
                ids[rows, first] = chances.indices.gather(1, torch.multinomial(torch.softmax(chances.values / 1.1, 1), 1))[:, 0]
            made.update(" ".join(line.split()) for line in tokenizer.batch_decode(ids, skip_special_tokens=True))
    short = sorted(line for line in made if len(line.split()) < 12)
    made |= {dice.choice(short) + dice.choice(JOINTS) + dice.choice(short) for _ in range(len(made) // 6)}
    return sorted(line for line in made if line and "||" not in line)


def lesson(texts, wanted, loss, outputs, signals, folder):
    """Variations of the sentences, and what the teachers together think of the sentences and of the variations."""
    name = hashlib.sha1("\n".join(texts + [__doc__]).encode() + wanted.numpy().tobytes()).hexdigest()[:12]
    words, thoughts = folder / f"{name}.txt", folder / f"{name}.npy"
    if not thoughts.exists():
        folder.mkdir(exist_ok=True)
        if not words.exists():
            more = variations(sorted(set(texts)), 20)
            words.write_text("\n".join(more), encoding="utf-8", newline="\n")
        more = words.read_text(encoding="utf-8").split("\n")
        print(f"{len(more)} variations", flush=True)
        hints, every, result = torch.from_numpy(signals(texts + more).hints), texts + more, 0
        for seed in range(3):
            net = learn(texts, hints[:len(texts)], wanted, loss, outputs, seed)
            result = result + think(net, every, hints, outputs) / 3
            print(f"teacher {seed + 1} of 3 is done", flush=True)
            del net; torch.cuda.empty_cache()
        np.save(thoughts, result.numpy().astype(np.float16))
    return words.read_text(encoding="utf-8").split("\n"), torch.from_numpy(np.load(thoughts)).float()
