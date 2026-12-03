#!/usr/bin/env python3
"""뜻풀이 번역 작업 도구(번역 담당용). 번호로 주고받아 원문 키를 타이핑하지 않는다. 중간에 끊겨도 남은 것부터 이어 한다.
  python3 tools/i18n/tr_chunk.py status <코드>                 # 묶음별 남은 수
  python3 tools/i18n/tr_chunk.py show <코드> [묶음]             # 남은 항목을 「번호<TAB>원문(JSON)<TAB>이탈리아어」로(묶음을 안 주면 첫 남은 묶음)
  python3 tools/i18n/tr_chunk.py save <코드> <묶음> <번역.json>  # {"번호": "번역", …} 을 검사해 data/i18n/content_tr/<코드>/<묶음>.json 에 합침
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHUNKS = ROOT / 'data/i18n/content_chunks'
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]')
PH = re.compile(r'\{[^{}|]*\}')
MARK = re.compile(r'\{[^{}|]+\|(\d+)\}')


def done(code):
    out = {}
    for p in (ROOT / 'data/i18n/content_tr' / code).glob('*.json'):
        out.update({k: v for k, v in json.loads(p.read_text(encoding='utf-8')).items() if v})
    return out


def rows(name):
    return json.loads((CHUNKS / f'{name}.json').read_text(encoding='utf-8'))


def missing(code, name, d):
    return [(i, r) for i, r in enumerate(rows(name)) if r['ko'] not in d]


def main():
    cmd, code = sys.argv[1], sys.argv[2]
    names = sorted(p.stem for p in CHUNKS.glob('*.json'))
    d = done(code)
    if cmd == 'status':
        left = {n: len(missing(code, n, d)) for n in names}
        print(' '.join(f'{n}:{v}' for n, v in left.items() if v) or '남은 것 없음')
        print('남은 합', sum(left.values()))
    elif cmd == 'show':
        name = sys.argv[3] if len(sys.argv) > 3 else next((n for n in names if missing(code, n, d)), None)
        if not name:
            print('남은 것 없음')
            return
        m = missing(code, name, d)
        print(f'# 묶음 {name} · 남은 {len(m)}')
        for i, r in m:
            print(f'{i}\t{json.dumps(r["ko"], ensure_ascii=False)}\t{r.get("it", "")}')
    elif cmd == 'save':
        name = sys.argv[3]
        tr = json.loads(Path(sys.argv[4]).read_text(encoding='utf-8'))
        src = rows(name)
        dst = ROOT / 'data/i18n/content_tr' / code / f'{name}.json'
        dst.parent.mkdir(parents=True, exist_ok=True)
        cur = json.loads(dst.read_text(encoding='utf-8')) if dst.exists() else {}
        ok, bad = 0, []
        for k, v in tr.items():
            ko = src[int(k)]['ko']
            if not v or HAN.search(v) or sorted(PH.findall(ko)) != sorted(PH.findall(v)) or sorted(MARK.findall(ko)) != sorted(MARK.findall(v)):
                bad.append(k)
                continue
            cur[ko] = v
            ok += 1
        dst.write_text(json.dumps(cur, ensure_ascii=False, indent=0), encoding='utf-8')
        print(f'저장 {ok} · 검사에 걸려 안 넣은 번호 {len(bad)} {bad[:30]}')
        print('이 묶음 남은', len(missing(code, name, done(code))))


if __name__ == '__main__':
    main()
