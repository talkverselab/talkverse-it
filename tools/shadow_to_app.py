#!/usr/bin/env python3
"""확정한 새 회화(data/review/shadow/<편>.json, draft=false)를 앱 회화 자료로 옮긴다.
  python3 tools/shadow_to_app.py        # → assets/data/dialogues/R<1~3>/<갈래>/<편>.json
레벨 L1·L2·L3 → 앱 안 단계 R1·R2·R3(L1 = R0·R1 묶음, 사용자 확정 12-03). 묶음(파트) → 갈래: 1 만남 survival · 2 연애 love · 3 친구 friends · 4 취미 culture · 5 학교·일 work · 6 쇼핑·맛집 life.
무료: L1 은 묶음마다 앞쪽 편(4·4·3·3·3·3 = 20편 — 옛 L1 13편과 합쳐 66편의 절반), L2·L3 는 옛 편 다섯 편이 이미 무료라 새 편은 이용권.
작업 표시(written_by·draft·confirmed)는 앱 자료·서버 원고에 넣지 않는다. 그 뒤 `check_dialogues.py --fix-rd`(독음) → `add_lemmas.py`(낱말 칩)."""
import glob
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGION = {'L1': 'R1', 'L2': 'R2', 'L3': 'R3'}
ISLAND = {1: 'survival', 2: 'love', 3: 'friends', 4: 'culture', 5: 'work', 6: 'life'}
FREE_L1 = {1: 4, 2: 4, 3: 3, 4: 3, 5: 3, 6: 3}


def main():
    n = free = 0
    for p in sorted(glob.glob(str(ROOT / 'data/review/shadow/l[123]_p*.json'))):
        s = json.load(open(p, encoding='utf-8'))
        if s.get('draft') is not False:
            continue
        num = int(s['id'].rsplit('_', 1)[1])
        is_free = s['level'] == 'L1' and num <= FREE_L1[s['part']]
        d = {'id': s['id']}
        if is_free:
            d['free'] = True
        d.update(region=REGION[s['level']], island=ISLAND[s['part']], kind='shadow', level=s['level'], part=s['part'], title=s['title'], emoji=s['emoji'], scene=s['scene'],
                 speakers=s['speakers'], register=s.get('register', 'casual'), flags=s.get('flags', []),
                 expressions=[k['it'] for k in s['key_expressions']], key_expressions=s['key_expressions'])
        dst = ROOT / 'assets/data/dialogues' / d['region'] / d['island'] / f"{s['id']}.json"
        old = json.load(open(dst, encoding='utf-8')) if dst.exists() else None
        keep = {t['num']: t for t in (old or {}).get('turns', [])}
        turns = []
        for t in s['turns']:
            t = dict(t)
            k = keep.get(t['num'])
            if k and k.get('it') == t.get('it') and k.get('it_f') == t.get('it_f'):   # 본문이 같으면 붙여 둔 독음·낱말 칩을 지킨다
                for f in ('rd', 'rd_f', 'lemmas'):
                    if k.get(f):
                        t[f] = k[f]
            t.setdefault('tags', []); t.setdefault('new', [])
            turns.append(t)
        d['turns'] = turns
        dst.parent.mkdir(parents=True, exist_ok=True)
        json.dump(d, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        n += 1; free += is_free
    print(f'옮긴 편 {n} · 무료 {free}')


if __name__ == '__main__':
    main()
