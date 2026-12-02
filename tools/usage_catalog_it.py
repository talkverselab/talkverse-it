#!/usr/bin/env python3
"""화면 열람 기록의 화면 목록을 tool/usage_catalog.json 으로 내보낸다(USAGE_LOG.md §앱 5).
  python3 tools/usage_catalog_it.py [빌드 번호]
L0 자주 쓰는 문장 = l0/day<일차>(무료). ID·tier 는 lib/services/usage.dart(ID)·lib/data/entitlement.dart(잠금)와 같은 기준. 내용·잠금이 바뀌면 다시 내고 uk 에 알린다(올리기는 uk)."""
import glob, json, os, re, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
J = lambda p: json.load(open(p, encoding='utf-8'))
cur = J(f'{R}/assets/curriculum_it.json')
free_ids = {i for s in cur['stages'] if s.get('free') for i in s['dialogueIds']}
pages = []
add = lambda page, free, title: pages.append({'page': page, 'tier': 'free' if free else 'pro', 'title': title})
for f in sorted(glob.glob(f'{R}/assets/data/dialogues/R*/*/*.json')):
    d = J(f); add(d['id'], d['id'] in free_ids, d.get('title') or d['id'])
for i, lv in enumerate(l for l in J(f'{R}/assets/data/grammar/sense_course.json')['levels'] if l.get('lessons')):
    for ls in lv['lessons']:
        add(f"sense/{ls['id']}", i < cur['freeSenseLevels'], f"S{lv['id'][1:]} {ls.get('title', '')}".strip())
for d in J(f'{R}/assets/data/sentences/l0_sentences_it.json')['days']:
    add(f"l0/day{d['day']}", True, f"자주 쓰는 문장 {d['day']}일차")
for f in sorted(glob.glob(f'{R}/assets/data/grammar/lesson*.json')):
    d = J(f); add(f"grammar/lesson{d['lesson']}", d['lesson'] <= cur['freeSteps'], d['title'])
ok = re.compile(r'^[\w./:#-]{1,120}$', re.A)
assert all(ok.match(p['page']) for p in pages)
assert len({p['page'] for p in pages}) == len(pages), '겹치는 화면 ID'
out = {**({'build': int(sys.argv[1])} if len(sys.argv) > 1 else {}), 'pages': pages}
os.makedirs(f'{R}/tool', exist_ok=True)
json.dump(out, open(f'{R}/tool/usage_catalog.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('화면', len(pages), {t: sum(p['tier'] == t for p in pages) for t in ('free', 'pro')})
