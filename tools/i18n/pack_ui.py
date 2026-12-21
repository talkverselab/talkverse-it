#!/usr/bin/env python3
"""화면 문구 번역 묶음 만들기 — data/i18n/tr/<코드>.json(번역 원고) → assets/data/i18n/<코드>.json(앱·서버 원고).

  python3 tools/i18n/pack_ui.py

검사: 원본(data/i18n/ui_src.json)에 없는 키는 버리고, 자리표가 원문과 다른 것·한글이 남은 번역은 빼고 알린다(앱에서는 한국어로 나온다).
묶음 형식 {"s": {한국어: 번역}}. 새 문구가 생기면 extract_ui.py → 빠진 키만 번역해 tr/<코드>.json 에 더함 → 이 도구 → tools/script_publish.py --publish.
`_` 로 시작하는 파일은 참고용이라 묶지 않는다.
"""
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣]')
PH = re.compile(r'\{\d+\}')
CODES = 'en ja zh-Hant th id ms fil my km lo hi uz kk mn es pt de fr vi nl zh-Hans ru tr pl hu el ar fa'.split()


def sound_only(k, v):
    """번역에 남은 한글이 소리 예시(「아」·께·끼처럼 원문에 있던 짧은 글자)뿐인가 — 발음 설명은 한글 소리를 그대로 둔다."""
    runs = re.findall('[가-힣]+', v)
    han = sum(len(r) for r in runs)
    return all(len(r) <= 5 and r in k for r in runs) and han * 2 < len(v)


def main():
    S = set(json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))['s'])
    out_dir = ROOT / 'assets/data/i18n'
    out_dir.mkdir(parents=True, exist_ok=True)
    for p in sorted(glob.glob(str(ROOT / 'data/i18n/tr/*.json'))):
        code = Path(p).stem
        if code.startswith('_'):
            continue
        assert code in CODES, code
        d = json.loads(Path(p).read_text(encoding='utf-8')).get('s', {})
        s, bad, han = {}, 0, 0
        for k, v in d.items():
            if k not in S or not v or v == k:
                continue
            if sorted(PH.findall(k)) != sorted(PH.findall(v)):
                bad += 1
                continue
            if HAN.search(v) and not sound_only(k, v):
                han += 1
                continue
            s[k] = v
        (out_dir / f'{code}.json').write_text(json.dumps({'s': dict(sorted(s.items()))}, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
        print(f'{code}: 문구 {len(s)}/{len(S)} · 자리표가 달라 뺀 것 {bad} · 한글이 남아 뺀 것 {han}')


if __name__ == '__main__':
    main()
