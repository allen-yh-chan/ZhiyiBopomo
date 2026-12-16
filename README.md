# 知意注音 · Zhiyi Bopomo
<!-- Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0). -->

**知意，懂你想打的字。** · [English](README.en.md)

知意是為 Apple Silicon Mac 開發的繁體中文注音輸入法。它在本機依上下文重排同音詞，讓你先把一句話打完，需要改字時，從字首選。

## 為什麼做知意注音？

知意從[善解輸入法 BopoMola v1.1.0](https://github.com/Nanako0129/BopoMola/tree/v1.1.0) 延伸而來。感謝 Nanako0129 和善解的每一位貢獻者。多虧他們開放了注音解碼、詞庫和本機語言模型「會意」，我們才能從日常打字遇到的小困擾出發，繼續改善選字體驗。

> 新增一筆**待辦**，**代辦**護照。

同一句裡，兩次「ㄉㄞˋ ㄅㄢˋ」的意思不同。前面是清單上的「待辦」，後面是請人「代辦」護照。我們希望打到「護照」時，輸入法能看懂後半句，也保留前面選對的字。

知意想讓三件事更順手。

- **打到後面，前面還能改。** 「還有哪些待辦」接著打「公司」，整句就有機會變成「還有哪些代辦公司」。已經送出的文字保持原樣。
- **選字從字首開始。** 沿用熟悉的 Yahoo! 奇摩注音操作習慣，把游標放在「還有哪些▏待辦」的「待」前面就能選，不用先把游標往右移。
- **記住我選的詞。** 手選後送出的用詞可以在本機學習。下次遇到相近的讀音和語境，用這筆偏好幫忙排序，句子裡其他字仍能調整。

知意是獨立維護的衍生專案。知意的 Mac 版使用自己的安裝識別碼，這份建置未啟用善解的自動更新。

目前提供本機測試版，需從原始碼建置。

## 試試「待辦」和「代辦」

| 動作 | 預期組字 |
| --- | --- |
| 輸入「還有哪些待辦」的注音 | 還有哪些待辦 |
| 先不按 Enter，接著輸入「公司」 | 還有哪些代辦公司 |
| 在空白欄位打 `294104cj45l4` | 代辦護照 |
| 在空白欄位打 `2u4u4wu6` | 第一題 |
| 打 `vu. 2l4`（句點後按空白鍵），按住 Shift 打 `pass`，放開後打 `jo653` | 修到PASS為止 |

想指定用詞，把游標移到「還有哪些▏待辦」的「待」前面，按空白鍵或 ↓，再用數字鍵或滑鼠選「代辦」。按 Esc 收起候選，按 Enter 送出。知意會保留手選結果，已送出的文字也不會被改寫。

## 在 Mac 上開始使用

需要 Apple Silicon、macOS 26 以上。已有 `build` 目錄和安裝包時，直接從下一段試打。從原始碼建置需要 Xcode、Rust、Python 3 和已登入的 GitHub CLI。詳見[建置環境](CONTRIBUTING.md#建置與測試)。

```sh
# 首次建置時下載並驗證模型。已有完整模型可略過這行。
bash scripts/fetch-models.sh
make zhiyi-bopomo-check
```

1. **免安裝試打**　開啟 `build/知意注音試打.app`，點選例句或直接打字。試打視窗不會更改系統輸入來源。
2. **安裝**　雙擊 `build/安裝知意注音.command`。首次安裝使用 `知意注音.app`，更新沿用現有檔名，包含 `Zhiyi Bopomo.app`。若尚未啟用，到「系統設定 → 鍵盤 → 文字輸入 → 編輯」按「＋」，選「繁體中文 → 知意注音」。英文介面顯示 **Zhiyi Bopomo**。
3. **確認能組字**　開啟「文字編輯」空白文件，關閉大寫鎖定，按 Control＋空白鍵切到知意。用實體鍵盤按上排的 `2`，確認出現「ㄉ」，再按 `u4u4wu6`，確認出現「第一題」。
4. **確認能選字**　先別按 Enter。按 ↓，確認看得到「題」「提」等候選字。按 Esc 收起候選窗，再按空白鍵，確認能重新開啟並選字。若只能組字，請看[能組字但看不到候選窗](ZhiyiBopomo.md#能組字但看不到候選窗)。

[自訂語境語料](ZhiyiBopomo.md#自訂語境語料) · [中英切換與圖示](ZhiyiBopomo.md#中英切換與圖示) · [更多試打例句](ZhiyiBopomo.md#實機試打) · [更新與輸入來源](ZhiyiBopomo.md#更新與輸入來源) · [選字記憶與版本復原](ZhiyiBopomo.md#選字記憶與版本復原)

## 切到知意又跳回 ABC

若選單列沒有 A 或知，先看[鍵盤設定與安裝路徑排查](ZhiyiBopomo.md#選單列沒有-a-或知)。

若每個 App 都切不過去，先關閉大寫鎖定並離開密碼欄。選單是「知」卻輸出數字時，請先[檢查安全輸入及組字狀態](ZhiyiBopomo.md#選單是知但仍輸出數字)。曾安裝舊版知意的 Mac，可執行 `swift scripts/zhiyi-registration.swift` 檢查系統登錄。只有顯示 `LEGACY_BUNDLE` 時才執行 `swift scripts/zhiyi-registration.swift --repair`，再切回知意，按數字列的 `2` 確認出現「ㄉ」。詳見[新舊識別碼混用](ZhiyiBopomo.md#新舊識別碼混用)。

若切到另一個 App 再回來就恢復，請在重啟前查看[焦點切換診斷](ZhiyiBopomo.md#切回輸入框就恢復)。知意會忽略已被新焦點取代的啟用結果，避免把上一個欄位的英數狀態套回來。

若「文字編輯」能打中文，但其他 App 不行，先點進受影響 App 的文字欄位，讓它保持執行。從專案根目錄執行唯讀檢查，可將參數換成其他程序名稱。

```sh
python3 -B tools/zhiyi_input_check.py LINE Telegram "Microsoft Outlook"
```

若系統共用清單是 `STALE_PATH`，先核對[知意安裝位置](ZhiyiBopomo.md#更新與輸入來源)和輸入方式。儲存工作、登出再登入後重查。勿移動共用清單，也先保留各 App 的鍵盤檔。

若共用清單是 `CURRENT`，個別 App 是 `LEGACY_ONLY` 或 `STALE_PATH`（仍指向舊位置），先儲存工作，按 ⌘Q 完全結束該 App 再重開。若看到 `UNKNOWN`，工具無法確認當下載入的清單。請先回到該 App 的搜尋欄實際試打，勿據此清除快取。

若仍未恢復，依[鍵盤清單檢查與實機修復紀錄](ZhiyiBopomo.md#只有部分-app-能打注音)處理。一般更新沿用知意的識別碼，無須例行清除快取。

## 選字、隱私與平台

- **選字**　使用本機詞庫、語言模型與選字記憶。供應前文的欄位可協助判斷語境，密碼欄位或限制讀取的 App 無法提供相同效果。詳見[選字評測與誤選案例](eval/zhiyi-bopomo/README.md)與[知意選字研究與重現步驟](docs/research/README.md)。
- **隱私**　輸入內容不會送到遠端模型。回報問題時請使用去識別化的例句，不要附上個人學習檔。
- **[Zhiyi Core](core/README.md)**　可單獨建置的 Rust 選字引擎，含最小範例與跨平台驗證步驟。iOS 和 Android 仍待鍵盤介面整合。
- **Windows**　共用 Rust 核心，知意的 Windows 輸入法尚未發行。詳見[Windows 驗證與發布前準備](ZhiyiBopomo.md#windows-與後續發布)。

## 來源與授權

感謝 Nanako0129 與 [BopoMola v1.1.0](https://github.com/Nanako0129/BopoMola/tree/v1.1.0) 的貢獻者。原專案提供的安裝包適用於善解，試用知意請依照上方步驟建置。

程式採 Apache-2.0。詞庫和模型各有授權，包括「會意」在內的多個模型採 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.zh-hant)。重新散布時請保留適用的授權、署名與修改說明，並依各項資料的條款分享改作。模型權重由建置腳本從善解的發行頁下載。

[修改與來源聲明](ZHIYI-BOPOMO-NOTICE.txt) · [程式授權 Apache-2.0](LICENSE) · [詞庫與模型授權](LICENSES/data.md) · [VS Code 繁中語料](LICENSES/vscode-loc-MIT.txt) · [Sparkle](LICENSES/Sparkle-MIT.txt)
