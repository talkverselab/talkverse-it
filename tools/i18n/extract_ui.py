#!/usr/bin/env python3
"""화면 문구 뽑기 — lib/**/*.dart 의 tr('…')·trf('…') 한국어 문구를 번역 원본 `data/i18n/ui_src.json` 으로.

  python3 tools/i18n/extract_ui.py

· 이 앱은 화면 문구를 모두 tr()/trf() 로 감싼다 — 그 첫 인자(글자 그대로의 문자열)가 번역 키다. 틀의 `{0}` 자리표도 키에 그대로 든다.
· 변수로 넘기는 문구(레벨·주제 이름, 언어감각 회차 제목처럼 자료에서 오는 것)는 `data/i18n/extra_keys.json` 에 적어 둔 것을 더한다.
· 번역 원고 `data/i18n/tr/<코드>.json` {"s": {한국어: 번역}} → tools/i18n/pack_ui.py → `assets/data/i18n/<코드>.json`(앱·서버 원고).
"""
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣]')
LIT = r"""'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)\""""
CALL = re.compile(r"\btrf?\(\s*((?:(?:%s)\s*)+)" % LIT)
ESC = {'n': '\n', 't': '\t', "'": "'", '"': '"', '\\': '\\', '$': '$'}


def unesc(s):
    return re.sub(r'\\(.)', lambda m: ESC.get(m.group(1), m.group(1)), s)


def keys_in(src):
    src = re.sub(r'^\s*//.*$', '', src, flags=re.M)
    for m in CALL.finditer(src):
        yield ''.join(unesc(a or b) for a, b in re.findall(LIT, m.group(1)))  # 붙여 쓴 문자열은 한 문장


def main():
    keys = set()
    for p in glob.glob(str(ROOT / 'lib/**/*.dart'), recursive=True):
        keys.update(keys_in(Path(p).read_text(encoding='utf-8')))
    extra = ROOT / 'data/i18n/extra_keys.json'
    if extra.exists():
        keys.update(json.loads(extra.read_text(encoding='utf-8')))
    # 코드 밖 화면 문구: L0 동네 지도 장소 이름(12-13, uk NOTICES — hi a00368d) — 화면에서 tr(place.name) 로 옮긴다
    mp = ROOT / 'assets/data/map_places.json'
    if mp.exists():
        keys.update(p['name'] for p in json.loads(mp.read_text(encoding='utf-8'))['places'])
    keys = sorted(k for k in keys if HAN.search(k))
    (ROOT / 'data/i18n/ui_src.json').write_text(json.dumps({'s': keys}, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
    print(f'문구 {len(keys)}개 → data/i18n/ui_src.json')
    for p in sorted(glob.glob(str(ROOT / 'data/i18n/tr/*.json'))):
        d = json.loads(Path(p).read_text(encoding='utf-8')).get('s', {})
        miss = [k for k in keys if not d.get(k)]
        print(f'  {Path(p).stem}: 빠진 번역 {len(miss)}')


if __name__ == '__main__':
    main()
