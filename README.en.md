# Zhiyi Bopomo
<!-- Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0). -->

**Zhiyi — Understands what you mean.** · [繁體中文](README.md)

Zhiyi is a Traditional Chinese Zhuyin input method for Apple Silicon Macs. It ranks homophones locally as you type and lets you correct a word from its first character.

## Why build Zhiyi when BopoMola already exists?

> 新增一筆**待辦**，**代辦**護照。

The same keystrokes spell both bold words. The first means a to-do item. The second means handling an application for someone else. Once you type 護照 (passport), the second clause needs its own interpretation, even if the first choice was correct.

[BopoMola](https://github.com/Nanako0129/BopoMola/tree/v1.1.0) provides the Rust decoder, dictionary lookup and on-device language model 會意. Zhiyi builds on that foundation to focus on three parts of everyday typing.

- **Revise a composition as the meaning emerges.** Adding 公司 to 還有哪些待辦 can turn the phrase into 還有哪些代辦公司, a question about agencies. Committed text stays intact.
- **Correct from the start of a word.** In the style of Yahoo! KeyKey, place the caret before 待 in 還有哪些▏待辦 to choose a different word.
- **Remember a choice in context.** A confirmed choice can influence future rankings on this Mac while leaving the rest of the sentence open to correction.

Zhiyi is an independently maintained derivative of BopoMola v1.1.0. Each project sets its own direction. The Mac version of Zhiyi will use its own bundle identifier and stay separate from BopoMola’s update channel.

## Development status

This branch preserves the history of BopoMola v1.1.0. The examples above describe Zhiyi's design goals. The implementation, setup instructions and evaluation results are being prepared. Until they land, building this branch produces BopoMola. Please do not install that build as Zhiyi.

## Credits and licensing

Thanks to Nanako0129 and the BopoMola contributors. The code uses [Apache-2.0](LICENSE). Dictionaries, models and third-party components such as Sparkle have [separate licenses and credits](LICENSES/). Zhiyi retains the applicable licenses and is maintained separately from official BopoMola releases.
