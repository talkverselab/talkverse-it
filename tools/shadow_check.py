#!/usr/bin/env python3
"""섀도잉 새 회화 검사(12-03): 형식·길이·핵심 표현·레벨 밖 낱말.
  ~/venvs/spacy-it/bin/python tools/shadow_check.py data/review/shadow/<편>.json ...
낱말 순위 = 저장소 밖 ~/cliff_work/it/words2500.json(원형 상위 2,500). 레벨 끝 L1 253 · L2 836 · L3 1066 · L4 1378(사용자 확정 전 제안 값)."""
import json, os, re, sys
import spacy
END = {'L1': 253, 'L2': 836, 'L3': 1066, 'L4': 1378}
TURNS = {'L1': (8, 10), 'L2': (10, 12), 'L3': (12, 14), 'L4': (12, 16)}
WORDS = {'L1': 8, 'L2': 10, 'L3': 12, 'L4': 14}
EMO = set('neutral polite stiff cheerful amused teasing excited surprised shout tsukkomi annoyed sad worried flustered shy gentle'.split())
RANK = {w: r for r, w, *_ in json.load(open(os.path.expanduser('~/cliff_work/it/words2500.json')))}
nlp = spacy.load('it_core_news_md')
SKIP = {'PROPN', 'PUNCT', 'NUM', 'SPACE', 'X', 'SYM'}
norm = lambda s: re.sub(r'\W+', ' ', s.lower()).strip()


def check(f):
    ep = json.load(open(f, encoding='utf-8')); L = ep.get('level'); errs, warns = [], []
    for k in ('id', 'level', 'part', 'title', 'scene', 'speakers', 'turns', 'key_expressions'):
        if k not in ep:
            errs.append(f'칸 없음 {k}')
    if errs:
        return errs, warns, []
    T = ep['turns']; lo, hi = TURNS[L]
    if not lo <= len(T) <= hi:
        warns.append(f'턴 {len(T)} (기준 {lo}~{hi})')
    for t in T:
        for k in ('num', 'speaker', 'it', 'ko', 'note'):
            if not t.get(k):
                errs.append(f"턴 {t.get('num')} {k} 비었음")
        emos = [s[0] for s in t['segs']] if t.get('segs') else [t.get('emotion')]
        if any(e not in EMO for e in emos):
            errs.append(f"턴 {t['num']} 감정 {emos}")
        if t.get('segs') and ''.join(s[1] for s in t['segs']).replace(' ', '') != t['it'].replace(' ', ''):
            errs.append(f"턴 {t['num']} segs 이은 글 ≠ it")
        n = len(re.findall(r"[\w']+", t['it'].replace('{name}', 'X')))
        if n > WORDS[L] + 2:
            warns.append(f"턴 {t['num']} {n}낱말")
        if re.search(r'cor[ea]+an|corea|seoul', t['it'], re.I):
            errs.append(f"턴 {t['num']} 출신·국적")
    K = ep['key_expressions']
    if not 5 <= len(K) <= 7:
        warns.append(f'핵심 표현 {len(K)}개 (5~7)')
    for k in K:
        if not any(norm(k['it']) in norm(t['it']) or norm(k['it']) in norm(t.get('it_f', '')) for t in T):
            errs.append(f"핵심 표현 본문에 없음 「{k['it']}」")
        for c in ('def_it', 'ko'):
            if not k.get(c):
                errs.append(f"핵심 표현 {c} 없음 「{k['it']}」")
    out = {}
    for t in T:
        for x in (t['it'], t.get('it_f', '')):
            for tok in nlp(x.replace('{name}', 'Alex')):
                if tok.pos_ in SKIP or not tok.is_alpha:
                    continue
                lem = tok.lemma_.lower(); r = RANK.get(lem, 9999)
                if r > END[L]:
                    out[lem] = r
    return errs, warns, sorted(out.items(), key=lambda x: x[1])


bad = 0
for f in sys.argv[1:]:
    e, w, o = check(f)
    bad += bool(e)
    print(os.path.basename(f), '오류', len(e), *e[:8], '| 경고', *w[:6], f'| 레벨 밖 {len(o)}:', ' '.join(f'{a}({b if b < 9999 else "-"})' for a, b in o[:12]))
sys.exit(1 if bad else 0)
