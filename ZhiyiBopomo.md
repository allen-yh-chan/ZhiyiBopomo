# 知意注音 · Zhiyi Bopomo

**知意，懂你想打的字。**

Zhiyi — Understands what you mean.

先試「還有哪些待辦」，再接著打「公司」。如果還沒送出，畫面應改成「還有哪些代辦公司」。如果已經手選或送出文字，系統保留你的選擇。

## 在這台 Mac 試用

**先開啟 `build/知意注音試打.app`。** 這個視窗使用知意注音的按鍵處理與選字核心，不註冊輸入來源。可直接打大千鍵盤，或按「還有哪些待辦」，再打 `ej/␣n␣`（␣ 為空白鍵），觀察最後的「待辦」變成「代辦公司」。按「清空」可重新開始。點例句會清空目前文字，依序送出鍵位給視窗內的引擎。

**從字首選字。** 點「還有哪些待辦」，按兩次 ←，讓游標停在「還有哪些▏待辦」。按空白鍵或 ↓，用數字鍵或滑鼠選「代辦」。選完游標移到「辦」後面。若只想改「第一題」的「題」，把游標移到「第一▏題」。游標在整段末尾時，選字會從最後一字開始。按 Esc 可收起候選，保留原文與游標。

試打視窗使用聊天設定、關閉即時預測。按 Enter 送出後，手選結果可能影響接下來的選字，關閉視窗後文字和選字記憶都會消失。正式輸入法在各個 App 能否讀到前文，仍取決於該 App 提供的文字欄位。

想看不同引擎的選字差異，可另開 `build/選字比較.html` 查閱第一輪快照。[第二輪的待辦／代辦逐句結果](eval/zhiyi-bopomo/tasks-v2.tsv) 另存，兩輪分開計分。

適用於 Apple Silicon，macOS 26 以上。這是基於 [BopoMola v1.1.0](https://github.com/Nanako0129/BopoMola/tree/v1.1.0) 的本機分支。

1. 開啟專案下的 `build` 資料夾。雙擊 `安裝知意注音.command`，把同目錄的 `知意注音.app` 安裝到目前帳號的「資源庫 → Input Methods」。安裝程式會保留原有輸入方式，不會切換正在使用的鍵盤。
2. 在「系統設定 → 鍵盤 → 文字輸入 → 編輯」按「＋」，選「繁體中文 → 知意注音」。英文介面顯示 **Chinese, Traditional → Zhiyi Bopomo**。若清單中沒看到，請在方便時儲存工作，登出再登入後重試。安裝指令回傳 3 表示系統尚未啟用，無須重新安裝。
3. 從選單列的輸入法選單選擇知意，或在試打視窗按「切換系統輸入法至知意」。只有已啟用時才會出現按鈕，打開試打視窗本身不會切換。另開「文字編輯」空白文件，用標準大千鍵盤試打下表。第一聲用空白鍵結束音節。送出前想改字，把游標放在要改的字詞前面，按空白鍵或 ↓ 選字。按 Enter 送出。
4. 移除時先換回另一個輸入法，從「輸入方式」移除知意注音，登出後將自己帳號 `~/Library/Input Methods/知意注音.app` 移到垃圾桶。要清除學習記憶可以先用選單中的「清除選字記憶…」。不必刪除其他輸入法。

### 中英切換與圖示

只啟用知意和 ABC 時，按 **Control＋空白鍵** 在兩者之間切換。知意的選單列圖示為「知」，英文 ABC 用 macOS 內建的「A」圖示。若看不到，請到「系統設定 → 鍵盤 → 文字輸入 → 編輯 → 所有輸入方式」開啟「在選單列顯示輸入法選單」。

同頁開啟「使用中／英鍵切換至 ABC」後，可短按中／英鍵（部分鍵盤標為 Caps Lock），長按則鎖定大寫。[Apple 的輸入方式說明](https://support.apple.com/zh-tw/guide/mac-help/mchl84525d76/mac)列有各種鍵盤的差異。若希望系統圖示一直對應目前語言，請保持知意的「單按 Shift 切換中英」關閉。Shift 只切換知意內部的輸入狀態，無法更換系統輸入來源。

### 只有部分 App 能打注音

**先分辨是整台 Mac 還是單一 App。** 在「文字編輯」開空白文件，點進文件讓它成為前景，關閉大寫鎖定，從選單列選知意。用實體鍵盤按上排的 `2` 應看到組字中的「ㄉ」，繼續按 `u4u4wu6` 應出現「第一題」。若連這一步都失敗，先核對[輸入方式與中英切換](#中英切換與圖示)。免安裝試打、選單顯示知意或模擬按鍵都無法單獨驗證系統組字。

**若只有部分 App 跳回 ABC，先比對它們實際載入的鍵盤清單。** 讓受影響的 App 保持執行，點過可輸入文字的欄位。在專案根目錄用目前登入的帳號執行下列唯讀檢查。參數是「活動監視器」裡的程序名稱，可只給一個。

```sh
python3 -B tools/zhiyi_input_check.py LINE Telegram "Microsoft Outlook"
```

[檢查工具](tools/zhiyi_input_check.py)用 `lsof` 核對程序開啟的檔案、裝置編號與 inode，再比對 macOS 共用清單與各 App 的 `com.apple.IntlDataCache.le.kbdx`。它不會關閉 App、讀取輸入內容或更改設定。快取格式可能隨 macOS 版本改變，檢查結果只作為排查線索。

| 檢查結果 | 下一步 |
|---|---|
| 共用與 App 都是 `CURRENT` | 清單含知意模式。用 Control＋空白鍵來回切換並實際試打。若失敗，確認焦點、大寫鎖定、是否為密碼欄位及該 App 的輸入偏好。 |
| 共用為 `CURRENT`，App 為 `LEGACY_ONLY` | 該 App 的清單有小麥或舊版知意，缺少現行知意。先儲存工作，用 ⌘Q 完全結束該 App，重開後重跑檢查。 |
| 共用為 `MIXED` | 清單同時含新舊識別碼，依[新舊識別碼混用](#新舊識別碼混用)核對輸入模式實際所屬的程式。 |
| `UNKNOWN`、單一 App `MIXED` 或共用清單缺少知意 | 先確認輸入來源、程序名稱及前景焦點。程序未開、檔案已替換或格式未知都可能造成判斷不明，勿據此清除快取。 |

若重開後仍是「共用 `CURRENT`、單一 App `LEGACY_ONLY`」，先取得使用者同意，讓使用者存好草稿。正常結束該 App 後，只備份、移開該 App 的舊鍵盤檔。以 LINE 為例，先用 `getconf DARWIN_USER_CACHE_DIR` 取得快取根目錄，再比對工具列出的 `jp.naver.line.mac/com.apple.IntlDataCache.le.kbdx`。遇到 `shared`、不明路徑或符號連結就停止。保留可還原的原檔，切勿清空整個目錄、覆寫共用清單、刪除偏好或選字記憶。

重開 App 讓 macOS 自行重建，再跑檢查並在搜尋欄按 `2` 確認有「ㄉ」。切去其他 App 再切回來重試。按 Esc 取消組字，勿在聊天室或郵件送出測試文字。若重建失敗，保留備份和檢查結果，僅在該 App 結束且原位置空著時還原原檔。

**2026-12-12 實機紀錄（macOS 27.2.1）**　更換安裝識別碼後，「文字編輯」能打出「第一題」，Herdr 完全重開後恢復。LINE、Telegram、Outlook 即使重開仍使用 11 月 12 日的舊清單。逐一備份並移開舊檔後，確認三者載入新清單，實體按鍵皆能組出「ㄉ」。另外 63 份同樣過期的清單已備份移開，未逐一驗證組字。

回查 66 份修復前的備份，工具均判為 `LEGACY_ONLY`。修復後 Herdr、LINE、Telegram 和 Outlook 均為 `CURRENT`。輸入法服務的 `NO Endpoint` 警告與單次輸出數字 `2` 都不足以確定原因。下次先比對清單，避免一開始就重裝或重啟系統服務。

### 新舊識別碼混用

2026-12-12 再次發生無法切換時，知意仍在執行、大寫鎖定已關閉，系統和 Herdr 共用的鍵盤清單都變成 `MIXED`。macOS 將現行輸入模式 `org.zhiyibopomo.inputmethod.zhiyi.zhuyin` 登記在舊的 `org.contextzhuyin.inputmethod.zhiyi` 名下。當時從安裝包執行 `install` 回報已啟用，從外部程序查詢才看到錯配。造成系統重建這份清單的觸發條件尚未確認。

1. 在專案根目錄執行 `swift scripts/zhiyi-registration.swift`。這項唯讀檢查從輸入法以外的程序比對 macOS Text Input Sources 的 Bundle ID 和 Input Mode ID。系統自動組成的 Input Source ID 可能含重複字段，不能直接當成模式 ID。
2. 僅在顯示 `LEGACY_BUNDLE` 時，離開密碼欄，以目前登入的帳號執行 `swift scripts/zhiyi-registration.swift --repair`。它核對安裝路徑、識別碼、模式和簽章，再用 `TISRegisterInputSource` 註冊現有 App。它不會重裝、移除其他輸入法或清除快取。若顯示 `UNKNOWN`，先到系統設定確認知意是否已加入。
3. 另開程序重跑第一步，確認 `CURRENT`，再用 Control＋空白鍵從 ABC 切回知意，按 `2` 確認「ㄉ」。當次實測無須重啟 Herdr，重新註冊後，系統與 Herdr 均為 `CURRENT`，實體按鍵也恢復正常。

### 更新與輸入來源

一般更新沿用安裝位置、輸入法識別碼 `org.zhiyibopomo.inputmethod.zhiyi` 和模式 `org.zhiyibopomo.inputmethod.zhiyi.zhuyin`。當 macOS 已列出並啟用本體和模式，且沒有需遷移的舊模式時，[註冊流程](macos/Sources/ShanjieInstall/Registration.swift)會跳過輸入來源的重新註冊與啟用。更新詞庫、模型或程式時應保留這些識別碼。安裝指令不會清除其他 App 的快取。

變更安裝識別碼或位置後，請同時用新啟動和原本已開啟的 App 試打。若兩者結果不同，依[部分 App 失效的排查步驟](#只有部分-app-能打注音)檢查。

### 實機試打

| 大千實體按鍵（`␣` 表示空白） | 預期結果 |
| --- | --- |
| `c96u.3s83vu,␣294104` | 還有哪些待辦 |
| 接續上一行，不按 Enter，繼續 `ej/␣n␣` | 還有哪些代辦公司 |
| `2u4u␣wu6`、`2u4u6wu6`、`2u4u4wu6` | 第一題 |
| `294104cj45l4` | 代辦護照 |
| `vup␣y/␣u41u3294104`，按 Shift + 逗號和 Enter，再打 `294104cj45l4`，按 Enter | 新增一筆待辦，代辦護照 |
| `562k6u4wu6` | 值得一提 |
| 同欄位已有「PR #57」，接著輸入 `294104` | 待辦（需應用程式提供游標前文） |

## 如何判斷

善解的 Rust 引擎先用詞庫、詞頻和讀音產生候選，再由本機字元語言模型「會意」重排最多八個候選。選字學習另外記錄手選並送出的偏好，不會重新訓練模型。

在「新增一筆待辦，」之後再打「ㄉㄞˋ ㄅㄢˋ」，起初仍可顯示「待辦」。繼續輸入「護照」時，[分句判斷](core/src/context.rs)會查詞庫。如果新分句已有至少三個音節，其中一對相鄰讀音有多個詞庫寫法，且上一分句出現過其中一種，引擎會暫停該段的前文重複加分，讓「會意」依新分句選字。這同樣適用於「現場反應，反映意見」。前後句確實需要沿用同一個詞時，也可能因此少了有用線索。

仍有人工評分規則，例如量詞、工作情境與完成動詞對「待辦」的偏好，以及「第一題」的讀音容錯。手選鎖定與已送出的文字保留。中文與英文混打、個人記憶和安全輸入限制沿用上游。

啟用「資訊與 AI 詞」時，引擎會參考 [VS Code 繁中介面用詞的統計](eval/zhiyi-bopomo/README.md#資訊詞的來源)。例如「程式」和「城市」有相同讀音，判斷時會一起考慮相鄰的詞。「上線」與「上限」在資料中都有根據，就由原本的模型評分。這份資料隨程式提供，輸入時不會連線。

使用字首選字時，若本次輸入的「反應」只改第二字為「映」，兩個詞都在詞庫、已允許學習並按 Enter 送出，引擎可以記住「反映」和後續讀音的關係。它不會把宿主文件中已送出的「反」和這次的「映」合成一筆新紀錄。之後重排時會保留學過並獲加分的詞，句子其他地方仍可重新選字。

同一欄位只有在宿主應用程式提供前文，且允許讀取時才會生效。新功能從既有的至多 64 個 Unicode 字元視窗計算話題類別，沒有新增文字紀錄或伺服器呼叫。密碼欄、安全輸入或無法取得上下文時，不能依賴前文。程式識別碼 `org.zhiyibopomo.inputmethod.zhiyi`，設定、學習資料和前一版備份與善解分開。這個本機版本不啟動善解自動更新。

### 選字記憶與版本復原

知意把選字記憶存放在自己沙盒內的 `Library/Application Support/ZhiyiBopomo/learning.tsv`。試打視窗使用另一個識別碼 `org.zhiyibopomo.trial`，不會寫入這份記憶。請勿把個人選字檔放進專案或附在問題回報中。

同一識別碼的版本可直接更新。若從使用不同識別碼的早期測試版升級，請先切至 ABC，保留舊版容器，確認新版能讀取偏好設定與選字記憶後再移除舊的輸入來源。安裝程式會把上次安裝的程式保留在 `~/Library/Input Methods/.zhiyibopomo-previous`，再次更新時會替換這份備份。

## 建置與檢查

需要 Xcode、Rust stable、Python 3、GitHub CLI 和目前專案鎖定的相依套件。第一次在乾淨的工作目錄下載模型，腳本會檢查 SHA-256。既有模型可直接跑第二步。

```sh
bash scripts/fetch-models.sh
make zhiyi-bopomo-check
cargo build --locked --release -p cli --bins
python3 tools/zhiyi_bopomo_bench.py
python3 tools/zhiyi_bopomo_bench.py --audit
python3 tools/zhiyi_bopomo_report.py
```

`make zhiyi-bopomo-check` 建置試打視窗、輸入法與安裝指令，驗證權限、簽章、內建自測、暫存安裝、Rust 回放和 macOS 模擬用戶端。它不會把 app 加入輸入方式。之後可雙擊安裝指令，或執行 `make zhiyi-bopomo-install`。本機簽章僅供開發測試，不適合直接散布。

完整數據、已知失敗案例與重現方式見[評測說明](eval/zhiyi-bopomo/README.md)。回報誤選時，請提供去識別化的「前文｜預期｜注音｜實際」，並註明已送出的位置、應用程式、是否手選過。避免提供帳密或客戶文字。

## Windows 與後續發布

[Windows TSF](windows/tip) 和 [host](windows/host) 沿用上游架構，兩平台共用 Rust 核心。這次已交叉建置 x64 和 ARM64 核心，尚未在 Windows 註冊或發行獨立輸入法。現有 Windows 安裝器仍用上游身分，請勿當成知意安裝包。下一步在 Windows 原生環境驗證 TSF 組字、選字、送出和安全輸入，分配獨立的產品、註冊與儲存識別碼，再測試安裝和移除。

在已備妥 MSVC 工具鏈和模型的 Windows 主機，可執行以下指令。比對兩端相同 profile 和模式下的逐列結果，時間值因機器而異。Windows 回放工具要求輸出至新檔，支援記憶體內學習，拒絕讀取 Unix 私人學習檔。

```powershell
cargo build --locked --release -p cli --bins
cargo test --locked --release -p cli --test zhiyi_bopomo
python tools/zhiyi_bopomo_bench.py
```

若要對外販售，先確認產品名稱、銷售與更新方式、簽章及公證，另逐項核對 [程式授權](LICENSE)、[套件、資料與模型的授權](LICENSES/data.md)、[VS Code 繁中介面語料授權](LICENSES/vscode-loc-MIT.txt)及[修改說明](ZHIYI-BOPOMO-NOTICE.txt)。上游程式為 Apache-2.0，多個模型另列 CC BY-SA 4.0，內含的 Sparkle 另列 MIT。比較用的其他輸入法程式與模型沒有打包進這個 app。此版本未完成商用授權審核。
