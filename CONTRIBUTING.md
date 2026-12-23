# Contributing

**Corrections to the game data help most,** and they need no Swift. All content is plain JSON in [mastery100-data](https://github.com/LopeKinz/mastery100-data). [Open an issue there](https://github.com/LopeKinz/mastery100-data/issues/new/choose) or change the file yourself: a check runs on every pull request, on your first one once it is approved. A screenshot of the game settles most questions.

For the app, please [open an issue](https://github.com/LopeKinz/mastery100/issues/new/choose) before you start on something bigger.

## Build without a Mac

A push to `main` runs [`build-ipa.yml`](.github/workflows/build-ipa.yml). It fetches and checks the data, generates the Xcode project from [`project.yml`](project.yml) with XcodeGen, builds on three runners, each with its newest Xcode, and publishes the first IPA that is ready as the `latest` release. Changes to the text files here or to `docs` build nothing.

In a fork, switch on GitHub Actions first. The build then ends up in the releases of your fork.

## Build on a Mac

You need Xcode 26 or later and [Homebrew](https://brew.sh).

```
git clone https://github.com/LopeKinz/mastery100 && cd mastery100
git clone https://github.com/LopeKinz/mastery100-data data-repo && mv data-repo/data data && rm -rf data-repo
brew install xcodegen && xcodegen generate
open Mastery100.xcodeproj
```

Code signing is off. For a real iPhone, delete the three lines that start with `CODE_SIGN` in [`project.yml`](project.yml), run `xcodegen generate` again and choose your team in Xcode under Signing & Capabilities.

## Checks that need no release

- `bash tools/logic/run.sh data` compiles the app's rules (ladders, what to play next, building a weapon, reading a wish, saving) and runs them against the data you cloned into `data`, on any computer with Swift.
- `python tools/wish/train.py data` trains the small network that reads a wish in the player's own words (needs an NVIDIA graphics card). It learns from the sentences in `tools/wish/sentences/train` and is measured with those in `test`, which it never sees. If the app misread yours, add it to `train` and open a pull request; you do not have to train it yourself.
- [`preview.yml`](.github/workflows/preview.yml) walks through the app in the simulator on two iPhone sizes. It keeps pictures of the main screens and an accessibility report, and publishes nothing. Start it by hand or push to the branch `preview`.
