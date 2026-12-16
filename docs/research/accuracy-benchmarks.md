# 固定前文與整句輸入要分開測

## 重跑同音詞對照

從 repo 根目錄執行。需有 Python 3、Rust 與隨附模型。已有通過校驗的模型時可跳過下載。

```sh
bash scripts/fetch-models.sh
cargo build --release --locked -p cli --bin shanjie-replay
python3 -B -m unittest discover -s tools -p test_zhiyi_pairs.py
python3 -B -m tools.zhiyi_pairs
```

[24 題自寫測例](../../eval/zhiyi-bopomo/homophones.txt)每行為「已存在的前文 | 目標詞 | 目標詞注音」。每兩行使用相同注音、不同前文與答案。[計分工具](../../tools/zhiyi_pairs.py)以聊天模式逐鍵重排，啟用隨附語境模型，關閉個人學習，嚴格比對改選前的文字。

在 `40c7ef8` 的引擎上得到 `first=19/24 both=7/12`。前者計算答對幾題，後者只計兩個前文都答對的組。固定選同一個詞最多能答對每組一題。「待辦／代辦」兩題都對，以下五題仍錯。

| 前文 | 預期 | 實際首選 |
| --- | --- | --- |
| 停課範圍擴及 | 全縣 | 權限 |
| 公園裡的涼亭共有 | 十座 | 實作 |
| 防止官員濫用 | 權力 | 權利 |
| 公務員應該保持 | 廉潔 | 連結 |
| 考生不得提前離開 | 試場 | 市場 |

以相同參數拿掉 `--context-model`，本次 24 題首選逐筆相同。這些題目能發現同音詞偏向，無法單憑這次結果認定語境層有增益。可用下列命令核對回放摘要的 `top1_sha256`，再加回 `--context-model` 比較。

```sh
target/release/shanjie-replay --rows eval/zhiyi-bopomo/homophones.txt \
  --strict --learn off --profile chat --rerank each --from-start
```

## 什麼時候要改跑整句？

前文也在組字中時，切詞和前文選錯都會影響結果。遇到「整句打完才錯」，請以相同讀音回放整句，保留聲調與標點，再按[候選診斷](candidate-ranking.md)分類。既有[整句評測](../../eval/zhiyi-bopomo/README.md)涵蓋整句首選、逐字錯誤與改選次數。該報告的最後一鍵重排與本頁逐鍵重排設定不同，請勿合併計分。
