#!/usr/bin/env python3
"""섀도잉 새 회화 → GB10 젬마 패러프레이즈(12-03 uk 전달 사용자 지시). 한 번에 한 편, 한 편 제한 30분, 실패하면 5분 뒤 다시.
  python3 tools/shadow_para.py [--watch]   data/review/shadow/<편>.json 중 para/<편>.json 이 없는 편을 차례로.
  --watch = 새 편이 생길 때까지 기다리며 돈다(data/review/shadow/.done 이 생기면 멈춤).
결과 para/<편>.json = {"id", "model", "turns":[{"num","it","para":[문장1, 문장2]}]} — 검토 전 원본. 검토는 Claude 가 따로(review 칸)."""
import glob, json, os, re, sys, time, urllib.request
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = f'{R}/data/review/shadow'; P = f'{D}/para'; os.makedirs(P, exist_ok=True)
URL = 'http://100.84.94.23:11434/api/chat'; MODEL = 'gemma4:31b-it-qat'
SYS = ("Sei un madrelingua italiano e insegnante. Ti do un dialogo breve per studenti coreani che fanno shadowing. "
       "Per OGNI battuta scrivi 2 modi diversi in cui un italiano direbbe la stessa cosa nella stessa situazione: stesso significato, "
       "stesso registro (tu resta tu, Lei resta Lei), stessa persona e stesso genere, livello di lingua uguale (parole altrettanto semplici), "
       "lunghezza simile. Lascia {name} così com'è. Solo italiano, niente spiegazioni. "
       'Rispondi SOLO con JSON: {"turns":[{"num":1,"para":["...","..."]}, ...]} con tutte le battute.')
log = lambda *a: print(time.strftime('%H:%M:%S'), *a, flush=True)


def ask(ep):
    lines = '\n'.join(f"{t['num']}. {t['speaker']}: {t['it']}" for t in ep['turns'])
    body = {'model': MODEL, 'stream': False, 'think': False, 'format': 'json', 'options': {'temperature': 0.7, 'num_ctx': 4096},
            'messages': [{'role': 'system', 'content': SYS}, {'role': 'user', 'content': f"Livello {ep['level']}. Scena: {ep.get('scene_it') or ep['scene']}\n\n{lines}"}]}
    req = urllib.request.Request(URL, json.dumps(body).encode(), {'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=1800) as r:
        txt = json.load(r)['message']['content']
    m = re.search(r'\{.*\}', txt, re.S)
    txt_of = lambda s: (s if isinstance(s, str) else next((v for v in s.values() if isinstance(v, str)), '')).strip()   # 젬마가 문장을 {"text":…} 로 줄 때가 있다
    got = {int(x['num']): [t for t in map(txt_of, x['para']) if t][:2] for x in json.loads(m.group(0))['turns']}
    return [{'num': t['num'], 'it': t['it'], 'para': got.get(t['num'], [])} for t in ep['turns']]


def todo():
    # 쓰는 중인 편은 건너뛴다: 마지막 수정 뒤 15분이 지난 편만(검사·고치기가 끝난 편)
    return [f for f in sorted(glob.glob(f'{D}/*.json')) if not os.path.exists(f'{P}/{os.path.basename(f)}') and (os.path.exists(f'{D}/.done') or time.time() - os.path.getmtime(f) > 900)]


while True:
    fs = todo()
    if not fs:
        if '--watch' in sys.argv and not os.path.exists(f'{D}/.done'):
            time.sleep(60); continue
        break
    f = fs[0]; ep = json.load(open(f, encoding='utf-8')); t0 = time.time()
    try:
        turns = ask(ep)
    except Exception as e:
        log('실패', ep['id'], str(e)[:200], '— 5분 뒤 다시'); time.sleep(300); continue
    miss = sum(len(t['para']) < 2 for t in turns)
    json.dump({'id': ep['id'], 'model': MODEL, 'turns': turns}, open(f'{P}/{os.path.basename(f)}', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    log(ep['id'], f'{time.time() - t0:.0f}초', '빠진 줄', miss)
log('끝')
