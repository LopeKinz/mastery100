<div align="center">

<picture><img src="docs/icon.png" width="96" alt="App icon: a level meter made of lamps"></picture>

# Mastery 100%

**What do I play in the next match?**

A free, unofficial iPhone app for the multiplayer of *Call of Duty: Modern Warfare 4* (2026).

[Download for iPhone](https://github.com/LopeKinz/mastery100/releases/download/latest/Mastery100.ipa)

Not in the App Store: [how to install it](#install).<br>iOS 17 or later, in English. No ads, no account, no tracking.

[What it does](#what-it-does) &emsp; [Is it safe?](#is-it-safe) &emsp; [Report a mistake](#found-a-mistake)

</div>

<p align="center">
  <img src="docs/now.webp" width="32%" alt="What do I play next? One weapon, one task, how much is left, and why">
  <img src="docs/match.webp" width="32%" alt="After the match: tap the new total, and the seven new kills light up green">
  <img src="docs/weapon.webp" width="32%" alt="How far is this weapon? Its level as a fader, with every camo where it opens">
  <img src="docs/build.webp" width="32%" alt="Which attachments? Say it in your own words and get a build from what you have unlocked">
  <img src="docs/attachments.webp" width="32%" alt="What does an attachment change? Five level meters, green for what it adds">
  <img src="docs/progress.webp" width="32%" alt="How far am I? Every weapon is a column of lamps, one for each camo">
</p>

<p align="center"><sub>Tap a picture to enlarge it. Pictures of weapons and camos: Activision.</sub></p>

## What it does

Other apps let you tick off camos. This one tells you what to play next, and why.

- **Your next match.** One weapon, one task, how much is left, what you need on the weapon, where it goes well and what else counts in the same match. Nothing locked is ever suggested, and if something is missing for an honest answer, the app asks.
- **After the match.** At most three rows of numbers, one tap each. Close the app, play for hours: it opens where you left it, and one tap takes a whole match back.
- **Every weapon.** All 37 with the ladder from Military 1 to Harmonic Break and what each tuning since the release has changed, 27 of them also with their damage by distance as Infinity Ward prints it.
- **Every attachment.** All 717 with the weapons they fit on, the level that opens them and, for all but a few dozen, what they do to the five bars. Most of these numbers are calculated, and the app says so: all 129 example builds that were published for twelve weapons come out exactly.
- **Put a weapon together, five ways.** Say it in your own words, in English or German, choose what matters, let it serve a camo task, improve the build you have, or compare three. A small network inside the app reads your sentence, offline and on every iPhone; with Apple Intelligence and iOS 26 or later, Apple's model on the device may suggest more, which counts once you tap it, or at once if the app itself has understood nothing. You see what was understood and cross out what you meant differently. Neither of them ever makes up a part or a number.
- **What ends soon.** A countdown only appears if day and time are official or were read in the game.
- **What counts.** Thirty kinds of tasks, from longshots to kills while hanging on a ledge: what counts, what does not, where it is easy, and what nobody has confirmed yet.
- **Maps in words.** Order of the hills, bomb sites, flags and things to use, as far as they are confirmed.
- **Your 100 percent.** The game shows no such number, so the app has its own and explains how it is counted. A new season never lowers it.
- **Safe and offline.** Undo, several profiles, automatic backups, export and import. Without a connection only pictures you have not seen yet are missing.

Every number says where it comes from and how sure it is, at the end of its page.

## Install

The download is an unsigned IPA, the file format of iPhone apps. A sideloading tool signs it with your own Apple Account and installs it. You need a Windows PC or a Mac for that, or a sideloading app you already use.

1. **Download** [Mastery100.ipa](https://github.com/LopeKinz/mastery100/releases/download/latest/Mastery100.ipa) on the device you install from: the computer for Sideloadly, the iPhone for LiveContainer or FlekDeck. Safari on the iPhone saves it to **Downloads** in the Files app.
2. **Install** it with a tool that signs IPA files, for example:
   - **From a Windows PC or Mac:** get [Sideloadly](https://sideloadly.io). On Windows it also needs iTunes and iCloud from Apple's website, not from the Microsoft Store. Connect the iPhone by cable, drop the file into Sideloadly and sign in with your Apple Account.<br>Then, on the iPhone, trust the account in Settings > General > VPN & Device Management and turn on Developer Mode in Settings > Privacy & Security. The iPhone may restart after each of the two.
   - **On the iPhone, if you already use one of these:** in [LiveContainer](https://livecontainer.github.io/docs/installation) tap **+**, then **Install IPA File**. In [FlekDeck](https://github.com/flekstore/FlekDeck) open **Installer**, then **Import IPA**.
3. **Update** by installing the new IPA over the old one, with the same tool and the same Apple Account.

> [!IMPORTANT]
> Deleting the app deletes your progress. With a free Apple Account it stops opening after 7 days, which is [Apple's limit](https://developer.apple.com/help/account/basics/about-your-developer-account). Do not delete it then: repeat step 2 and it opens again, with your progress.
>
> Before you switch tools, use **Export a backup** in the app's settings while the app still opens, then **Import a backup** in the new copy.

## Is it safe?

- **You can check it.** The source code is public, and GitHub Actions builds every download from it. The [release notes](https://github.com/LopeKinz/mastery100/releases/tag/latest) name the commit.
- **It collects nothing.** No account, no analytics, no third-party code. Your progress stays on your iPhone. The app only loads game data and Activision's own pictures, from [two servers](PRIVACY.md#what-the-app-downloads).
- **It leaves your game alone.** There is no link to your console, your PC or your Activision account. You enter your progress yourself.
- **It never sees your Apple password.** You enter that in the tool that installs the app. If you do not want to give it your main account, use a second, free Apple Account.

## Found a mistake?

In the app, open the **…** menu of a weapon, an attachment, a map or an event and tap **Report a mistake**. The form opens with the name filled in; you need a free GitHub account. Or go there directly:

- [Missing or wrong game data](https://github.com/LopeKinz/mastery100-data/issues/new/choose)
- [Bugs and ideas for the app](https://github.com/LopeKinz/mastery100/issues/new/choose)

## Game data updates

The app looks for newer game data when you open it, so new events, tunings and corrections arrive without a new install, and your progress stays. All texts, lists and numbers are public in [mastery100-data](https://github.com/LopeKinz/mastery100-data), which also explains how the values of the attachments are worked out.

## Build it yourself

You do not need a Mac: GitHub Actions builds the app, also in your own fork. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to build, check and preview it.

## Credits

- Facts come from Activision's own posts and patch notes and from sites by players, among them [COD Central](https://codcentral.net), [ggranked](https://ggranked.com), [GamesAtlas](https://www.gamesatlas.com) and the [community workbook by Axolwaffles](https://docs.google.com/spreadsheets/d/1bTeaSbvtP4tEiKPoqLKznznqnu3AzlhVouOJh1gM53w/edit). Every page in the app names its sources.
- The values of the Han 86 were read in the game by [toryuengine](https://github.com/toryuengine/mw4-data-analysis).
- Pictures belong to Activision. The app loads them from Activision's posts on Steam; this repository only shows them in the screenshots above.

## Disclaimer

This is an unofficial fan project. It is not affiliated with, endorsed by or sponsored by Activision or Infinity Ward. Call of Duty and Modern Warfare are trademarks of Activision Publishing, Inc. All related names and images belong to their owners.
