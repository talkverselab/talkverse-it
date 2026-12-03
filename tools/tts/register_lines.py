#!/usr/bin/python3
"""이미 R2 에 올라간 회화 음성을 서버 음성 목록(D1 `audio_lines`)에 싣는다 — 다시 묶거나 올리지 않는다.
`pack.py --upload --no-db` 로 올린 편(목록 data/tts/audio_it.json)을 사용자가 쓰기로 정했을 때 쓴다.
  python3 tools/tts/register_lines.py <편id>... [--apply]     --apply 없으면 대조만
R2 파일의 sha1 이 목록과 같은 줄만 싣는다(다르면 그 편은 건너뛰고 알린다). 본문(text·rd·ko)은 지금 원고에서 읽는다 —
앱은 목록의 text 가 화면 대사와 같을 때만 녹음을 튼다."""
import datetime, hashlib, json, subprocess, sys, tempfile, urllib.request
from concurrent.futures import ThreadPoolExecutor
import ttslib as L
R = L.R
BASE = 'https://auth.talkverse.uk/art/'


def sha(key):
    try:
        req = urllib.request.Request(BASE + key, headers={'User-Agent': 'curl/8'})
        return hashlib.sha1(urllib.request.urlopen(req, timeout=60).read()).hexdigest()
    except Exception as e:
        return f'ERR {e}'


def main():
    apply = '--apply' in sys.argv; eps = [x for x in sys.argv[1:] if x != '--apply']
    M = json.load(open(f'{R}/data/tts/audio_it.json', encoding='utf-8'))
    q = lambda s: "'" + s.replace("'", "''") + "'"
    now = datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%d %H:%M:%S')
    sql, ok, bad = [], 0, []
    for ep in eps:
        rows = M.get(ep) or []
        T = {(t['num'], g): t[g] for t in L.turns(ep) for g in 'mf'}
        with ThreadPoolExecutor(12) as ex:
            got = list(ex.map(sha, [r['key'] for r in rows]))
        miss = [r['key'] for r, s in zip(rows, got) if s != r['sha1']] + [f'{ep} 원고에 없는 턴 {r["turn"]}' for r in rows if (r['turn'], r['voice']) not in T]
        if miss or not rows or len(rows) != len(T):
            bad.append((ep, len(miss), miss[:2])); continue
        sql.append(f"DELETE FROM audio_lines WHERE lang='it' AND episode='{ep}';")
        for r in rows:
            x = T[(r['turn'], r['voice'])]
            sql.append("INSERT INTO audio_lines (lang,episode,turn,voice,speaker,emotion,key,ms,sha1,text,reading,rd,ko,created_at) VALUES "
                       f"('it','{ep}',{r['turn']},'{r['voice']}','{r['speaker']}','{r['emotion']}','{r['key']}',{r['ms']},'{r['sha1']}',{q(x['text'])},{q(x['reading'])},{q(x['rd'])},{q(x['ko'])},'{now}');")
        ok += 1
    print(f'실을 편 {ok} · 줄 {sum(1 for s in sql if s.startswith("INSERT"))} · 건너뛴 편 {len(bad)}')
    for b in bad:
        print('  건너뜀', *b)
    if apply and sql:
        with tempfile.NamedTemporaryFile('w', suffix='.sql', delete=False, encoding='utf-8') as f:
            f.write('\n'.join(sql) + '\n')
        x = subprocess.run(['npx', '-y', 'wrangler@4', 'd1', 'execute', 'talkverse-db', '--remote', '--file', f.name, '-y'], cwd=R, capture_output=True, text=True)
        print('D1', '올림' if x.returncode == 0 else '실패 ' + x.stderr[-400:] + x.stdout[-300:])


if __name__ == '__main__':
    main()
