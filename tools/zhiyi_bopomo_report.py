"""Render the recorded synthetic cases as one searchable, offline HTML file."""
import csv
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "eval/zhiyi-bopomo"
NAMES = {
    "ZhiyiBopomo": "知意注音", "ChiaKey": "千秋", "BopoMola": "善解",
    "ZhuyinType": "ZhuyinType", "0c": "0C", "McBopomofo": "小麥",
}


def render_rows():
    source = {}
    for split, title in (("dev", "開發"), ("holdout", "保留")):
        for i, line in enumerate((DATA / f"{split}.txt").read_text(encoding="utf-8").splitlines(), 1):
            source[split, str(i)] = (title, *line.split("|"))
    with (DATA / "comparison.tsv").open(encoding="utf-8", newline="") as file:
        for row in csv.DictReader(file, delimiter="\t"):
            title, left, gold, reading = source.pop((row["set"], row["row"]))
            if gold != row["expected"]:
                raise ValueError("Comparison and fixture disagree")
            cue = f'<small>前文　{escape(left)}</small>' if left else ""
            cells = []
            for name in NAMES:
                result = row[name]
                state = 'class="hit"' if result == gold else 'class="miss"'
                cells.append(f'<td {state}>{escape(result)}</td>')
            yield (f'<tr data-set="{row["set"]}"><th scope="row"><small>{title} {int(row["row"]):03d}</small>'
                   f'{escape(gold)}{cue}<small>{escape(reading)}</small></th>{"".join(cells)}</tr>')
    if source:
        raise ValueError("Missing comparisons")


PAGE = """<!doctype html><html lang="zh-Hant"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>知意注音 · 逐句比較</title>
<style>
:root{color-scheme:light;--ink:#152e36;--soft:#4d686a;--rule:#d8e2df}
*{box-sizing:border-box}body{margin:0;background:#f4f7f5;color:var(--ink);font:16px/1.5 system-ui,"PingFang TC",sans-serif}
main{max-width:1600px;margin:auto;padding:3vw}header{display:flex;align-items:baseline;gap:1em;flex-wrap:wrap}
h1{font-size:clamp(24px,3vw,36px);margin:0}p{margin:.6em 0 1em;color:var(--soft)}
nav{display:flex;gap:.5em;align-items:center;flex-wrap:wrap;margin-bottom:1em}
button,input,select{background:white;color:inherit;border:1px solid #b6cdca;padding:.55em .8em;font:inherit;border-radius:8px}
button{cursor:pointer}button:hover{background:#daeee9}output{margin-left:auto;font-variant-numeric:tabular-nums}
section{max-height:66vh;border:1px solid var(--rule);overflow:auto;border-radius:12px}
table{width:100%;min-width:1050px;table-layout:fixed;border-spacing:0;background:white}
td,th{padding:14px;border-bottom:1px solid var(--rule);text-align:left;vertical-align:top;overflow-wrap:anywhere}
tr>*:first-child{width:23%;position:sticky;left:0;background:#f9fbfa}
thead th,thead tr>*:first-child{position:sticky;top:0;z-index:1;background:#163943;color:white}
thead tr>*:first-child{z-index:2}thead span{display:block;font:500 14px/1.7 system-ui;color:#96e4d2}
small{display:block;color:var(--soft);font-size:13px;font-weight:400;margin:.18em 0}
.miss{background:#fff1e7;color:#89380d;text-decoration:underline dotted;text-underline-offset:5px}
.hit{color:#24665d}tr:hover td{box-shadow:inset 0 0 0 1px #94c1b8}tr[hidden]{display:none}
</style><main>
<header><h1>知意注音 · 逐句比較</h1><b>2026.12.12　第一輪評測快照</b></header>
<p>每欄列出引擎首次選出的整句。橘底加虛線表示與目標不同。欄首為目前篩選範圍內的完全相符句數。</p>
<nav><input type="search" id="q" aria-label="搜尋" placeholder="搜尋字詞、前文或注音">
<select id="set" aria-label="資料集"><option value="">全部資料</option><option value="dev">開發集</option><option value="holdout">保留集</option></select>
<select id="filter" aria-label="差異"><option value="">全部結果</option><option value="mine">知意仍選錯</option><option value="chia">千秋與知意不同</option><option value="base">善解與知意不同</option></select>
<button>待辦</button><button>第一題</button><button>重設</button><output aria-live="polite"></output></nav>
<section><table><thead><tr><th scope="col">目標與輸入</th>@HEAD@</tr></thead><tbody>@ROWS@</tbody></table></section>
<p>這 200 句特別針對同音字與聲調問題設計。千秋、小麥、0C 的測試入口未帶入外部前文。未使用個人學習記憶。這份報告呈現測試快照，搜尋只在此頁執行。</p>
</main><script>
const $ = s => document.querySelector(s);
const q = $('#q'), set = $('#set'), filter = $('#filter'), rows = [...document.querySelectorAll('tbody tr')];
const heads = [...document.querySelectorAll('thead span')];
function show(){
  let n = 0, hits = heads.map(()=>0);
  for(const row of rows){
    const cells = row.cells, mine = cells[1].textContent;
    row.hidden = (set.value && row.dataset.set !== set.value) || !row.textContent.toLowerCase().includes(q.value.trim().toLowerCase())
      || (filter.value === 'mine' && cells[1].classList.contains('hit'))
      || (filter.value === 'chia' && mine === cells[2].textContent)
      || (filter.value === 'base' && mine === cells[3].textContent);
    if(!row.hidden){ n++; heads.forEach((_,i)=>hits[i]+=Number(cells[i+1].classList.contains('hit'))); }
  }
  heads.forEach((h,i)=>h.textContent = n ? hits[i]+' / '+n : '—');
  $('output').textContent = n+' 句';
  $('section').scrollTop = 0;
}
document.querySelectorAll('button').forEach(b=>b.onclick=()=>{
  filter.value=set.value=''; q.value=b.textContent==='重設'?'':b.textContent; show();
});
q.oninput=set.onchange=filter.onchange=show;show();
</script></html>"""


if __name__ == "__main__":
    dest = ROOT / "build/選字比較.html"
    dest.parent.mkdir(exist_ok=True)
    header = "".join(f'<th scope="col">{name}<span></span></th>' for name in NAMES.values())
    dest.write_text(PAGE.replace("@HEAD@", header).replace("@ROWS@", "\n".join(render_rows())), encoding="utf-8")
    print(dest.relative_to(ROOT))
