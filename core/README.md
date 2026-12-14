# Zhiyi Core

知意的 Rust 選字引擎。應用程式送入按鍵，引擎回傳組字、候選、游標和待送出的文字。鍵盤配置介面、焦點、候選窗、系統註冊及沙盒路徑由各平台處理。核心可以單獨建置，保留既有 Cargo 套件名 `core`、靜態庫名稱與 `shanjie_*` C 介面。

## 最小整合

將整個 `core/` 放在工作區外。單獨建置時 Cargo 會建立自己的 Cargo.lock。若要沿用專案鎖定的相依版本，先把原專案根目錄的 Cargo.lock 複製到這份核心目錄。進入該目錄後執行下列指令，第二行的參數請換成執行時詞庫的絕對路徑（原專案中的 `data/lexicon`）。

```sh
cargo build --release --lib
cargo run --release --example compose -- /path/to/data/lexicon
```

[最小 Rust 範例](examples/compose.rs)使用大千鍵位完成組字、開候選、選取與送出。其他 Rust 專案可以在自己的 Cargo.toml 對本機套件取別名，以下假設複製的目錄與應用程式並列。

```toml
[dependencies]
zhiyi_core = { package = "core", path = "../core" }
```

從 `zhiyi_core::engine` 匯入 `Engine`、`Key`、`KeyKind` 和 `Layout`。非 Rust 呼叫端連結 `target/release/libcore.a`（MSVC 為 `core.lib`），使用同一提交的 [C 標頭](include/shanjie.h)。跨目標建置時產物在 `target/<target>/release/`。保留 Cargo 的 unwind 設定。Apple 端需連結 Accelerate，iOS 部署目標至少 18.0。Windows MSVC 若要沿用專案的靜態 CRT，另帶入原專案的 `.cargo/config.toml` 設定。

## 資料邊界

- **編譯時**　核心自己的 `data/` 只包含兩份英文大小寫表與一份資訊詞統計。三份表都隨原始碼移動。
- **執行時**　宿主提供詞庫目錄。首次組字可只用詞庫。要重現正式版排序，還要載入相同語言模型、配套檔、詞庫包、語境語料與設定。使用語境計分前先呼叫 `shanjie_engine_load_context_corpus`，檢查回傳碼，再呼叫 `shanjie_engine_set_context_model`。不要原地覆寫使用中的記憶體映射檔。
- **使用者資料**　由宿主提供私有可寫目錄，與隨附資源分開。不要在套件或測試中帶入個人選字記憶。安全輸入欄位的辨識與停用學習由宿主負責。
- **發行**　單獨建置不等於可直接散布。另保留原專案的 LICENSE、ZHIYI-BOPOMO-NOTICE.txt、LICENSES/data.md 及相關授權文件，包含 VS Code 繁中介面語料的 MIT 聲明。

## 跨平台驗證

在完整專案根目錄的 Mac 上，先備妥 Rust、Xcode 命令列工具、Python 3、Cargo 依賴快取及模型。首次可用 `cargo fetch --locked` 和 `bash scripts/fetch-models.sh` 準備。只驗本機時直接執行 `make zhiyi-core-check`。加入已安裝的 Rust 目標可驗證跨平台建置。

```sh
python3 scripts/check-zhiyi-core.py \
  aarch64-apple-ios aarch64-apple-ios-sim \
  aarch64-linux-android x86_64-linux-android \
  aarch64-pc-windows-msvc x86_64-pc-windows-msvc
```

檢查會將核心原始碼與建置所需檔案複製到暫存目錄，沿用專案鎖定的相依版本，離線建置並執行本機 Rust 範例與 C 介面測試。C 測試分別使用記憶體及暫存學習目錄。其他目標只編譯函式庫。完整回歸測試仍須在原專案執行，會用到共用的詞庫、模型與評測資料。

| 平台 | 後續整合與驗收 |
| --- | --- |
| macOS | 用既有 InputMethodKit 介面驗證實體鍵盤、候選窗與送出。 |
| iOS | 在鍵盤擴充中連結核心，驗證組字、候選列、切換鍵盤和記憶體峰值。 |
| Android | 以 NDK 與 JNI 接入 InputMethodService，確認組字、送出、程序重建與學習檔保護。 |
| Windows | 在原生 Windows 驗證 TSF 的焦點切換、選字、送出與個人資料隔離。 |

手機先以相同鍵位、模型、設定和空白學習狀態比對首選及改選結果。分別量測冷啟動至能接受首鍵、按鍵至組字更新、重排至候選更新的耗時，記錄裝置、系統、樣本數、P95 和記憶體峰值。交叉編譯通過不能代表實機延遲與記憶體已達標。
