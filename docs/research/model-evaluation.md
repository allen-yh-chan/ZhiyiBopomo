# 外部模型能改善首選嗎？

**保留會意 TinyLM，先研究如何結合既有分數。** 在 2026-12-13 的離線實驗中，0C 在聊天模式救回 18 句，卻把原本正確的 84 句改錯。直接把首選交給它會多錯 66 句。

以知意 1.2.1（`3e0633b`）在 Apple M1 Pro 重播同一批 337 句，外部模型各自對知意產生的至多八個候選打分，直接取最高分，沒有融合原分數。以下為整句完全正確的筆數。

| 排序方式 | 聊天 | 書面 | 解讀限制 |
| --- | ---: | ---: | --- |
| 知意原首選 | 294 | 285 | 候選清單含正解的分別有 331、330 句 |
| [0C D512](https://huggingface.co/Funmula/0c-sequence-d512/tree/d210680651c7ef7911ccc938a6828678b9568f29) | 228 | 228 | 書面改對 21 句，改錯 78 句 |
| [Zhiyi Feather（另一專案）](https://huggingface.co/zhiyi-ime/zhiyi-zhen-feather-E25M/tree/1af7d6f75e24fbde05e37f1b145715e9c7d86b5e) | 179 | 181 | 283 句的讀音輸入遭截斷 |
| [水杉 4M](https://huggingface.co/msime/pinyin-ime-reranker-4M) | 83 | 87 | 2,605 字中有 507 字不在詞表 |

另一次自寫的 24 句同音詞探索測試中，知意答對 20 句，[Sloth](https://huggingface.co/Luigi/sloth-ime-models/tree/e7d13c9c451dc01ab9546be53c574f4dbe0fdd54) 12M、25M 分別答對 13、12 句。Sloth 採 NumPy 模擬。這些比較受候選來源、模型介面和繁中字表影響，不能據此排名完整輸入法，也不能直接與[固定前文測試](accuracy-benchmarks.md)比較。

0C 用 ONNX Runtime、CPU 四執行緒時，每組候選前處理與推論 p95 約 21 ms，未計入初始化、既有引擎、鍵盤與畫面。採用新模型前，需在不同平台量測端到端延遲、峰值記憶體和安裝大小，並分別確認程式、權重、詞表與資料的授權。

這批 337 句已反覆用於開發。下一輪可固定同一批候選，對照原排序、純外部分數、融合分數，再用未參與調校的來源驗證。先看[候選覆蓋](candidate-ranking.md)，避免把候選缺失算在排序器身上。
