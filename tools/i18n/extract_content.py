#!/usr/bin/env python3
"""학습 자료 뜻풀이 뽑기 — assets/data 의 한국어 뜻풀이·설명을 번역 원본 묶음 `data/i18n/content_chunks/<갈래>_<번호>.json` 으로.

  python3 tools/i18n/extract_content.py

· 갈래 차례 = 배우는 차례(L0 문장 → 문법·언어감각 → 주제 낱말 → 회화). 앞에 나온 문장은 뒤에서 뺀다. 한 묶음 = 250문장.
· 한글 독음(rd)·낱말 칩(lemmas)·id 는 뽑지 않는다(앱의 UiLang.deep 이 바꾸지 않는 칸과 같다).
· 항목 = {"ko": 한국어, "it": 같은 칸의 이탈리아어(있으면 — 번역할 때 뜻을 잡는 데 쓴다)}.
· 번역 원고 data/i18n/content_tr/<코드>/<묶음>.json {한국어: 번역} → tools/i18n/pack_content.py 가 서버 묶음으로.
"""
import csv
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets/data'
HAN = re.compile('[가-힣]')
LAT = re.compile('[a-zA-Zà-ùÀ-Ù]')
SKIP = {'rd', 'rd_f', 'lemmas', 'lemmas_f', 'id', 'it', 'it_f', 'goal', 'purpose', 'domain'}  # goal·purpose·domain 은 화면에 안 나오는 제작 메모
CTX = ('it', 'tl', 'tx', 'word', 'text', 'answer', 'q')
AREAS = ['sentences', 'grammar', 'vocab', 'dialogues', 'freq']  # freq = 단어장 뜻(열쇠 「낱말<탭>한국어 뜻」, 앱의 UiLang.trWord)
N = 250


def walk(o, out):
    if isinstance(o, dict):
        ctx = next((o[k] for k in CTX if isinstance(o.get(k), str) and LAT.search(o[k]) and not HAN.search(o[k])), '')
        for k, v in o.items():
            if k in SKIP:
                continue
            if isinstance(v, str):
                if HAN.search(v):
                    out.append((v, ctx if k in ('ko', 'ko_f', 'note', 'gloss') else ''))
            else:
                walk(v, out)
    elif isinstance(o, list):
        for v in o:
            if isinstance(v, str):
                if HAN.search(v):
                    out.append((v, ''))
            else:
                walk(v, out)


def main():
    seen, dst = set(), ROOT / 'data/i18n/content_chunks'
    dst.mkdir(parents=True, exist_ok=True)
    for old in dst.glob('*.json'):
        old.unlink()
    total = 0
    for a in AREAS:
        out = []
        for p in sorted(glob.glob(str(DATA / a / '**/*.json'), recursive=True)):
            if Path(p).name == '_meta.json':
                continue
            walk(json.loads(Path(p).read_text(encoding='utf-8')), out)
        if a == 'freq':
            with (DATA / 'freq/lang_it_top.csv').open(encoding='utf-8') as f:
                out = [(f"{r['word']}\t{r['ko']}", r['en']) for r in csv.DictReader(f)]
        rows = []
        for ko, it in out:
            if ko in seen:
                continue
            seen.add(ko)
            rows.append({'ko': ko, 'it': it} if it else {'ko': ko})
        for i in range(0, len(rows), N):
            (dst / f'{a}_{i // N + 1:02d}.json').write_text(json.dumps(rows[i:i + N], ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        total += len(rows)
        print(f'{a}: {len(rows)}문장 · {sum(len(r["ko"]) for r in rows):,}글자 · 묶음 {-(-len(rows) // N)}')
    print('모두', total)


if __name__ == '__main__':
    main()
