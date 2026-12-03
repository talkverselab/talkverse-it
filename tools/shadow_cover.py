#!/usr/bin/env python3
"""새 회화(data/review/shadow)의 절벽구간 커버률: 구간 낱말 중 회화에 나온 수 ÷ 구간 낱말 수(원형 기준).
  ~/venvs/spacy-it/bin/python tools/shadow_cover.py [--missing L1]   L0 는 L0 문장 200개도 함께 센다.
낱말 순위 = 저장소 밖 ~/cliff_work/it/words2500.json. 표면형이 원형과 같거나 원형으로 풀리면 나온 것으로 본다."""
import glob, json, os, sys
import spacy
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = json.load(open(os.path.expanduser('~/cliff_work/it/words2500.json')))
RANK = {w: r for r, w, *_ in W}
BAND = [('L0', 1, 50), ('L1', 51, 253), ('L2', 254, 836), ('L3', 837, 1066), ('L4', 1067, 1378)]
nlp = spacy.load('it_core_news_md', disable=['ner', 'parser'])
seen = {}   # 원형 → 처음 나온 레벨


def feed(texts, lv):
    for doc in nlp.pipe(texts):
        for t in doc:
            for w in (t.lemma_.lower(), t.text.lower()):
                if w in RANK:
                    seen.setdefault(w, lv)


l0 = json.load(open(f'{R}/assets/data/sentences/l0_sentences_it.json'))
feed([s['it'] for d in l0['days'] for s in d['sentences']], 'L0')
eps = sorted(glob.glob(f'{R}/data/review/shadow/*.json')); n = {}
for lv in ('L1', 'L2', 'L3', 'L4'):
    fs = [json.load(open(f)) for f in eps if os.path.basename(f).startswith(lv.lower())]
    n[lv] = len(fs)
    feed([x.replace('{name}', 'Alex') for e in fs for t in e['turns'] for x in (t['it'], t.get('it_f', '')) if x], lv)
out = {'eps': n, 'bands': []}
for b, a, z in BAND:
    ws = [w for r, w, *_ in W if a <= r <= z]; hit = [w for w in ws if w in seen]
    out['bands'].append({'band': b, 'words': len(ws), 'seen': len(hit), 'pct': round(len(hit) * 100 / len(ws), 1)})
    print(b, len(ws), len(hit), f'{len(hit) * 100 / len(ws):.1f}%')
    if '--missing' in sys.argv and sys.argv[sys.argv.index('--missing') + 1] == b:
        print(' '.join(w for w in ws if w not in seen))
json.dump(out, open(os.path.expanduser('~/cliff_work/it/shadow_cover.json'), 'w'), ensure_ascii=False)
