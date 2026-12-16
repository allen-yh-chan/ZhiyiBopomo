# Zhiyi Bopomo
<!-- Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0). -->

**Zhiyi — Understands what you mean.** · [繁體中文](README.md)

Zhiyi is a Traditional Chinese Zhuyin input method for Apple Silicon Macs. It ranks homophones locally as you type and lets you correct a word from its first character.

## Why we built Zhiyi

Zhiyi builds on [BopoMola v1.1.0](https://github.com/Nanako0129/BopoMola/tree/v1.1.0). We thank Nanako0129 and everyone who contributed to BopoMola for sharing their Zhuyin decoder, dictionaries and on-device language model, 會意. Their work lets us focus on small frustrations we encounter in everyday typing.

> 新增一筆**待辦**，**代辦**護照。

The same keystrokes spell both bold words. The first means a to-do item. The second means handling an application for someone else. When you type 護照 (passport), we want Zhiyi to use that clue to pick 代辦 while keeping 待辦 in the first clause.

We want to make three things easier.

- **Revise a composition as the meaning emerges.** Adding 公司 to 還有哪些待辦 can turn the phrase into 還有哪些代辦公司, a question about agencies. Committed text stays intact.
- **Correct from the start of a word.** In the style of Yahoo! KeyKey, place the caret before 待 in 還有哪些▏待辦 to choose a different word.
- **Remember a choice in context.** A confirmed choice can influence future rankings on this Mac while leaving the rest of the sentence open to correction.

Zhiyi is an independently maintained derivative. Zhiyi uses its own macOS bundle identifier. This build does not use BopoMola’s automatic updater.

This is a local test build. Build it from source to try it on your Mac.

## Try a sentence

Type the Zhuyin for 還有哪些待辦. Before pressing Enter, add 公司. The new context should change 待辦 (to-do items) to 代辦 (handling something for someone), giving 還有哪些代辦公司.

| Standard Taiwanese keyboard input | Expected composition |
| --- | --- |
| `294104cj45l4` | 代辦護照 |
| `2u4u4wu6` | 第一題 |
| `vu. 2l4` (press Space after the period), hold Shift for `pass`, release it, then type `jo653` | 修到PASS為止 |

To change a word, put the caret **before its first character**, as in 還有哪些▏待辦. Press Space or ↓ and pick a candidate with a number key or the mouse. Esc closes the list. Enter commits the composition. Zhiyi respects manual choices and leaves committed text unchanged.

## Start on macOS

Use an Apple Silicon Mac running macOS 26 or later. If you already have the built apps, skip to the trial. To build from source, install Xcode, Rust, Python 3 and GitHub CLI, then sign in to GitHub CLI. See the [build requirements](CONTRIBUTING.md#建置與測試).

```sh
# Skip this download if all verified model files are already present.
bash scripts/fetch-models.sh
make zhiyi-bopomo-check
```

1. **Try it first.** Open `build/知意注音試打.app` and click a sample or start typing. The trial leaves your system input sources unchanged.
2. **Install.** Double-click `build/安裝知意注音.command`. A fresh install uses `知意注音.app`. Updates keep the installed name, including `Zhiyi Bopomo.app`. If Zhiyi is missing from the enabled sources, go to System Settings → Keyboard → Text Input → Edit, click **+**, then choose **Chinese, Traditional → Zhiyi Bopomo**.
3. **Verify real input.** In a blank TextEdit document, turn off uppercase lock and press Control–Space to switch to Zhiyi. Press the physical number-row key `2` to see ㄉ, then type `u4u4wu6` to get 第一題.

See [switching input sources](ZhiyiBopomo.md#中英切換與圖示), [typing examples](ZhiyiBopomo.md#實機試打), [updating](ZhiyiBopomo.md#更新與輸入來源) and [learning data and recovery](ZhiyiBopomo.md#選字記憶與版本復原) in the Traditional Chinese guide.

## If an app switches back to ABC

If switching fails everywhere, turn off Caps Lock and leave any password field. If you see 知 but still get digits, [check the input mode and Secure Event Input](ZhiyiBopomo.md#選單是知但仍輸出數字) before attempting any repair. If you previously used an older Zhiyi build, run `swift scripts/zhiyi-registration.swift`. Only if it reports `LEGACY_BUNDLE`, run `swift scripts/zhiyi-registration.swift --repair`. Select Zhiyi and press the number-row `2` to check for ㄉ. See the [registration notes](ZhiyiBopomo.md#新舊識別碼混用).

If switching away and back restores typing, check the [focus diagnostics](ZhiyiBopomo.md#切回輸入框就恢復) before restarting. Zhiyi ignores stale activation results so a previous field cannot restore its English mode after focus changes during the app lookup.

If TextEdit works, focus a text field in each affected app and leave it running. From the project root, run this read-only check with the names of the processes you want to inspect.

```sh
python3 -B tools/zhiyi_input_check.py LINE Telegram "Microsoft Outlook"
```

If the **shared** catalog shows `STALE_PATH`, check [the installed location](ZhiyiBopomo.md#更新與輸入來源) and your enabled input sources. Save your work, sign out and back in, then run the check again. Leave both the shared catalog and the per-app files in place.

If the shared catalog shows `CURRENT` but an app shows `LEGACY_ONLY` or `STALE_PATH` (the old app location), save your work, quit that app with ⌘Q and reopen it. `UNKNOWN` means the tool could not verify the loaded catalog. Try typing in the app’s search field. Leave its caches intact.

If A or 知 is missing from the menu bar, open System Settings → Keyboard and run `python3 -B tools/zhiyi_input_check.py KeyboardSettings TextInputMenuAgent`. Check [the input menu troubleshooting steps](ZhiyiBopomo.md#選單列沒有-a-或知) before changing any files.

If the issue persists, follow the [keyboard catalog troubleshooting guide](ZhiyiBopomo.md#只有部分-app-能打注音). Routine updates retain the same identifier and should not require clearing caches.

## Predictions, privacy and platform support

- **Word choice.** Zhiyi uses a local lexicon, language models and learned preferences. Context availability depends on the host app and its text field. See the [evaluation and known errors](eval/zhiyi-bopomo/README.md). [Research notes and reproducible tests (Chinese)](docs/research/README.md).
- **Privacy.** Zhiyi processes your typing locally. Use anonymized examples when reporting issues and keep your learning file private.
- **Windows.** The Rust core is shared. A standalone Zhiyi input method for Windows has not been released. See the [Windows verification plan](ZhiyiBopomo.md#windows-與後續發布).

## Credits and licensing

Thanks to Nanako0129 and the contributors to [BopoMola v1.1.0](https://github.com/Nanako0129/BopoMola/tree/v1.1.0). Upstream installers are for BopoMola. To try Zhiyi, follow the build steps above.

The code uses Apache-2.0. The data files have separate licenses. Several models, including 會意, use [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). When redistributing, retain the applicable licenses, credits and modification notices, and share adapted data under the applicable terms. The build script downloads model weights from upstream releases.

[Changes and attribution](ZHIYI-BOPOMO-NOTICE.txt) · [Apache-2.0](LICENSE) · [Lexicons and models](LICENSES/data.md) · [VS Code localization](LICENSES/vscode-loc-MIT.txt) · [Sparkle](LICENSES/Sparkle-MIT.txt)
