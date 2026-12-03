#!/usr/bin/env python3
"""uk 의 화면 문구 번역표(~/talkverse/_shared/menu/)를 data/i18n/tr/<code>.json 에 반영한다. shared 먼저, app/it 이 우선.
값이 "" 인 문구와 표에 없는 문구는 지금 번역 그대로. KEEP = 이 앱에서 뜻이 달라 표를 쓰면 틀리는 키(uk 에 알림, 표는 고치지 않음)."""
import json, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MENU = Path.home() / 'talkverse/_shared/menu'
KEEP = {
    '일',        # 이 앱에서는 일요일(요일 띠). 표 = '일(work)'
    '대상어',    # 「배우는 말」 쪽 카드 표시 → 이탈리아어. 표 = object
    '한국어',    # 「뜻」 쪽 카드·뜻 보기 칩. 표 = Korean
    '{0}묶음',   # 차례(몇 번째 묶음). 표 = 개수
    '최상급',    # 회화 단계 이름(가장 높은 단계). 표 = 문법 용어 superlative
    '묶음', '편', '턴',  # 숫자 뒤 단위(소문자·복수). 표 = 첫 글자 대문자 단수
}
PH = re.compile(r'\{\d+\}')


def main():
    for p in sorted((ROOT / 'data/i18n/tr').glob('*.json')):
        if p.name.startswith('_'):
            continue
        code = p.stem
        table = {}
        for f in (MENU / 'shared' / p.name, MENU / 'app/it' / p.name):
            if f.exists():
                table.update(json.loads(f.read_text(encoding='utf-8')))
        d = json.loads(p.read_text(encoding='utf-8'))
        n = 0
        for k, v in d['s'].items():
            t = table.get(k)
            if k in KEEP or not t or t == v or sorted(PH.findall(k)) != sorted(PH.findall(t)) or re.search('[가-힣]', t):
                continue
            d['s'][k] = t
            n += 1
        p.write_text(json.dumps(d, ensure_ascii=False, indent=0), encoding='utf-8')
        print(code, '바꿈', n)


if __name__ == '__main__':
    main()
