#!/usr/bin/env python3
"""학습 자료 뜻풀이 번역 묶음 — data/i18n/content_tr/<코드>/<묶음>.json → 서버 `script/it/i18n_content/<코드>.json` {한국어: 번역}.

  python3 tools/i18n/pack_content.py            # 검사만(무엇이 빠졌는지)
  python3 tools/i18n/pack_content.py [코드…] --upload   # 검사하고 R2 에 올림(앱은 고른 언어 것만 받아 다음 화면부터 쓴다 — 빌드 없음)

검사: 원본 묶음(content_chunks)에 없는 키·한글이 남은 번역·`{…}` 자리표가 원문과 다른 번역은 뺀다(앱에서는 한국어로 나온다).
묶음은 커서 앱에 싣지 않고 서버에만 둔다(서버 원고 목록 index.json 에도 넣지 않는다).
"""
import glob
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]')
PH = re.compile(r'\{[^{}|]*\}')
MARK = re.compile(r'\{[^{}|]+\|(\d+)\}')   # 문법 자리 표시 — 숫자가 그대로 남아야 색이 맞는다


def main():
    src = set()
    for p in glob.glob(str(ROOT / 'data/i18n/content_chunks/*.json')):
        src.update(r['ko'] for r in json.loads(Path(p).read_text(encoding='utf-8')))
    for d in sorted(glob.glob(str(ROOT / 'data/i18n/content_tr/*/'))):
        code = Path(d).name
        want = [x for x in sys.argv[1:] if not x.startswith('--')]
        if want and code not in want:
            continue
        out, bad = {}, 0
        for p in sorted(glob.glob(d + '/*.json')):
            for k, v in json.loads(Path(p).read_text(encoding='utf-8')).items():
                if k not in src or not v:
                    continue
                if HAN.search(v) or sorted(PH.findall(k)) != sorted(PH.findall(v)) or sorted(MARK.findall(k)) != sorted(MARK.findall(v)):
                    bad += 1
                    continue
                out[k] = v
        print(f'{code}: {len(out)}/{len(src)} · 뺀 것 {bad}')
        if '--upload' in sys.argv and out:
            with tempfile.NamedTemporaryFile('w', suffix='.json', delete=False, encoding='utf-8') as f:
                json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
            r = subprocess.run(['npx', '-y', 'wrangler@4', 'r2', 'object', 'put', f'talkverse-art/script/it/i18n_content/{code}.json', '--file', f.name,
                                '--content-type', 'application/json; charset=utf-8', '--remote'], cwd=ROOT, capture_output=True, text=True)
            Path(f.name).unlink()
            if r.returncode != 0:
                sys.exit(f'올리기 실패 {code}\n{r.stdout[-300:]}{r.stderr[-300:]}')
            print(f'  올림 script/it/i18n_content/{code}.json')


if __name__ == '__main__':
    main()
