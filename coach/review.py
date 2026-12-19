"""Assemble local evidence and replay cases with the actual Swift CLI. No network."""
import json, sys, hashlib, subprocess
from pathlib import Path
from copy import deepcopy
from llm.corpus import checked

def read(p):return json.loads(Path(p).read_text())
def lines(p):return [json.loads(row) for row in Path(p).read_text().splitlines()]
sources=read('library/sources.json')
refs={s['id']:s['url'] for s in sources}
assert len(refs)==len(set(refs.values()))==len(sources)
for k,v in read('llm/refs.json').items():assert refs[k]==v
photos=read('library/photos.json')
measurements=lines('library/observations.jsonl')
for ph in photos:
 path=Path('library/photos')/ph['file']
 assert path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest()==ph['sha256']
 assert (Path('library')/ph['preview']).is_file()
 ph['stats']=[m for m in measurements if m['file']==ph['file']]
 assert ph['stats']
examples=lines('engine/Examples/scenes.jsonl')
expected=['frame_thirds','abstain','level_horizon','protect_highlights','lift_subject','abstain','freeze_motion','show_motion','steady_camera','open_aperture','blur_background']
titles=['삼분할','중앙 구도','수평 맞추기','밝은 부분 보호','인물 밝히기','실루엣 유지','순간 정지','잔상 표현','손떨림 줄이기','광학 조리개','가상 심도']
cases=[dict(title=t,input=e,kind='합성 장면',expect=a) for t,e,a in zip(titles,examples,expected,strict=True)]
def append(title,kind,scene,expect):
 cases.append(dict(title=title,kind=kind,input=scene,expect=expect))
# Editorial intent, user tap & stability are assumptions. Coordinates for the tree crown
# are pre-annotated. Only the described intensity inputs are measured from pixels.
for row,t in zip(photos[0]['stats'],['위 · 밝게','가운데 · 표준','아래 · 어둡게'],strict=True):
 for goal in ['subject','detail']:
  d=deepcopy(examples[4])
  d.update(intent={'light':goal},subjectLuma=row['treeLuma'],clippedFraction=row['channelSaturation'],specularOnly=False)
  expect='lift_subject' if (goal=='subject' and row['section']=='bottom') else 'abstain'
  append(t+' / '+('잎을 밝게' if goal=='subject' else '밝은 곳 보호'),'P01 픽셀 측정 + 가정한 의도',d,expect)
for i,case in enumerate(['성곽 질감 보기','성곽 실루엣 유지','해상 표지 중앙 유지','해상 표지 삼분할 연습']):
 d=deepcopy(examples[[4,5,1,0][i]])
 if i>1:d.update(tapX=0.5,tapY=0.52)
 append(case,('DC11' if i<2 else 'DC12')+' 관찰에서 착안한 가상 입력',d,['lift_subject','abstain','abstain','frame_thirds'][i])
result=subprocess.run([sys.argv[1]],input=''.join(json.dumps(c['input'])+'\n' for c in cases),text=True,capture_output=True,check=True)
for case,data in zip(cases,result.stdout.splitlines(),strict=True):
 out=json.loads(data); case['output']=out
 assert set(out['sources'])<=refs.keys() and out['reason']!='invalid_json_or_schema'
 case['matches']=out['action']==case['expect']
 if not case['matches']:print('Review:',case['title'],case['expect'],out['action'])
assert all(c['matches'] for c in cases if not c['kind'].startswith('P01'))
assert len({c['output']['action'] for c in cases})==10
before=read('llm/run/before.json');after=read('llm/run/after.json')
for group in [before,after]:
 for p in group['predictions']:
  assert set(p['refs'])<=refs.keys()
  assert checked(p['action'],p['style'],p['raw'])==p['approved']
obj=dict(sources=sources,photos=photos,cases=cases,before=before['metrics'],after=after['metrics'])
out=Path('library')
(out/'cases.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2)+'\n')
(out/'review-data.js').write_text("const study="+json.dumps(obj,ensure_ascii=False,separators=(',',':'))+";\n")
print('Sources, images, cases',len(sources),len(photos),len(cases))
