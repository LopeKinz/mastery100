# Reading a wish

In the build maker a player says in his own words what a weapon should be good at: "quiet m4 for small maps", "my shots go everywhere", "zielfernrohr weg, großes magazin dran". The app reads that in two steps, both on the iPhone and without a connection:

1. [`WishReader`](../../Mastery100/Model/WishReader.swift) goes by the words it knows ([`WishWords`](../../Mastery100/Model/WishWords.swift)): fast, recoil, suppressor, and a "no" before, behind or between them.
2. [`WishNet`](../../Mastery100/Model/WishNet.swift), a small network, reads the sentence as a whole and corrects the first step. It is 0.7 MB large and takes about two milliseconds.

What comes out are goals for the build maker, never an attachment or a number. The screen shows every single thing that was understood, and a tap crosses out what was meant differently.

## How good it is

Measured with 2,098 sentences in English and German that neither step had ever seen. Right means that everything in the sentence was understood and nothing was made up.

| Sentences | Single words | With the network |
|---|---|---|
| Short, as typed on a phone | 83% | 92% |
| A mix of everything | 65% | 86% |
| Chat, English and German | 48% | 74% |
| Parts wanted and ruled out in every way | 47% | 71% |
| Dictated, long | 48% | 69% |
| Weighing things up | 45% | 61% |
| Complaints that name no wish | 15% | 51% |
| **All** | **57%** | **77%** |

Fewer than four in a hundred are turned around: a part is put on that was not wanted, or the other way round.

## Apple's model

On iPhones with Apple Intelligence and iOS 26 or later, Apple's on-device model reads the sentence as well ([`WishModel`](../../Mastery100/Features/Builder/WishModel.swift)). How good it is at that has not been measured: the simulator on GitHub's Macs claims to have the model, but its files are missing and every request fails. Therefore it overrules nothing. It only offers what the app has not read, and that counts once the player taps it. Where the app has understood nothing at all, its reading counts at once.

You can measure it on a Mac with Apple Intelligence: run `xcodegen generate --spec project-preview.yml` and the tests of the scheme `Model` in the simulator of an iPhone 17 Pro, and open an issue with `/tmp/preview/apple-model.txt`. It contains the test sentences and what the model made of them.

## Making it better

The sentences are in [`sentences/train`](sentences/train) and [`sentences/test`](sentences/test). Most were written for this by a language model, some by hand. Each line is `sentence || codes`; [`train.py`](train.py) explains the codes. If the app misread yours, add it to a file in `train` and run

```
python tools/wish/train.py data
```

It needs torch, numpy and swiftc and takes about a quarter of an hour. The words are turned into numbers by the app's own code, so whoever changes `WishWords` has to train as well. `tools/logic/run.sh` then checks the result with the same code as on the iPhone. Never move sentences from `test` to `train`: they are the only honest measure.
