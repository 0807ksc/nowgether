'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const path=require('node:path');
const js=n=>fs.readFileSync(path.join(__dirname,'../poc',n+'.js'),'utf8');
vm.runInNewContext(js('board-data')+`
assert.equal(frames.length,32);
const ids=new Set(frames.map(f=>f[0]));
assert.equal(ids.size,frames.length);
for(const frame of frames){
 assert.equal(frame.length,10);
 for(const id of frame[9].split(','))assert(ids.has(id),id);
}
`,{assert});
const {targets,rows}=require('./exposure-report.cjs');
const camera=js('camera');
const gestures=camera.slice(camera.indexOf('function initGestures'),camera.indexOf('function fire()'));
vm.runInNewContext(js('optics')+js('coach')+js('controls')+gestures+`
assert.deepEqual(Object.keys(photoControls),['iso','ev','depth','shutter']);
const settings={...photoDefaults},frame=newFrame();
for(const [key,k] of Object.entries(photoControls)){
 assert(k.values.includes(photoDefaults[key]));
 for(const v of k.values){
  const values={...settings,[key]:v},before=JSON.stringify(values);
  assert(photoHint(key,values,{[key]:v}).length);
  assert.equal(before,JSON.stringify(values));
  assert(Object.values(exposureModel(values)).every(Number.isFinite));
 }
}
assert(exposureModel({...settings,ev:.5}).gain>exposureModel(settings).gain);
assert(exposureModel({...settings,iso:400}).noise>exposureModel(settings).noise);
assert(exposureModel({...settings,depth:1.8}).blur>exposureModel(settings).blur);
assert.equal(rows.length,38);
assert.equal(rows.filter(r=>r[0]===1.8).length,34);
const ids=[8,14,9,4];
for(const [i,id] of ids.entries()){
 const base=sceneBases[id],result=solvePhoto(base,0,{});
 assert.equal(base.level,targets[i]);
 assert(Math.abs(lightValue(result)-targets[i])<.1);
}
assert.equal(photoControls.depth.values[0],1.8);
assert.equal(photoControls.iso.values[0],64);
assert.equal(photoControls.shutter.values.at(-1),8000);
assert.equal(arc.radius,540*.9);
assert.equal(arc.cy-arc.radius,18);
assert.equal(priorityLabel({iso:400,ev:1}),'');
assert.equal(priorityLabel({depth:4}),'A · 조리개 우선');
assert.equal(priorityLabel({shutter:125}),'S · 셔터 우선');
assert.equal(priorityLabel({depth:4,shutter:125}),'M · 자동 ISO');
assert.equal(priorityLabel({depth:4,shutter:125,iso:200}),'M · 수동');
assert(isDrop('iso')&&isDrop('ev'));
assert(!isDrop('depth')&&!isDrop('shutter'));
assert.equal((adjustmentMarkup().match(/<svg/g)||[]).length,1);
for(const key of ['depth','shutter']){
 const values=photoControls[key].values;
 assert(isArc(key));
 assert(drawScale(key).includes(key==='depth'?'ƒ1.8':'1/8000'));
 assert(!drawScale(key).includes(key==='depth'?'1/125':'ƒ4'));
 for(const width of [320,390,430,550]){
  for(let start=0;start<values.length;start++)for(let step=-7;step<=7;step++){
   const end=arcIndex(key,start+step);
   const angle=arc.step*step;
   assert.equal(tapIndex(key,start,arc.cx+511*Math.sin(angle),arc.cy-511*Math.cos(angle)),end);
   assert.equal(Math.round(dragPosition(key,start,-step*24*width/390,width)),end);
  }
 }
}
const testCrop={left:0,top:0,w:1,h:1,zoom:1.35,fx:.608,fy:.548,depth:1.8};
const s1=defocusSigma(testCrop,14,390,584);
const s2=defocusSigma({...testCrop,depth:5.6},14,390,584);
assert.equal(s1(.608,.548),0);
assert(s1(.33,.42)>0&&s1(.33,.42)<s1(.5,.1));
assert(s1(.5,.1)>s2(.5,.1)&&s1(.5,.1)<7.2);
assert.equal(cocDiameter(1.8,750,750),0);
assert.equal(solvePhoto(sceneBases[14],0,{depth:1.8,shutter:125}).depth,1.8);
const keys=Object.keys(photoControls);
for(let mask=0;mask<16;mask++){
 const locks={},target={iso:640,depth:4,ev:.7,shutter:500};
 keys.forEach((key,i)=>{if(mask&(1<<i))locks[key]=target[key]});
 for(const light of [-1,0,1,2]){
  const v=solvePhoto(settings,light,locks);
  for(const [k,value] of Object.entries(locks))assert.equal(v[k],value);
  for(const key of keys)assert(photoControls[key].values.includes(v[key]));
  assert(Number.isFinite(v.stops));
  assert(shotLabel({...v,manual:Object.keys(locks),version:12}).includes('초'));
 }
}
const manual={iso:200,depth:4,shutter:60};
assert.equal(solvePhoto(settings,0,manual).stops,solvePhoto(settings,0,{...manual,ev:1}).stops);
assert(solvePhoto(settings,0,{iso:400}).shutter>125);
assert(solvePhoto(settings,0,{ev:1}).stops>.75);
assert(solvePhoto(settings,-1,{}).stops<0);
assert(exposureModel({...settings,shutter:30}).motion>0);
for(const subject of Object.values(cafeSubjects)){
 const f={...newFrame(),zoom:1.35,x:subject.x,y:subject.y,focusX:subject.x,focusY:subject.y};
 const guide=()=>composition(f,frameRect(f,2/3,.75),true);
 const g=guide();assert(!g.ready);
 f.x=g.destX;f.y=g.destY;assert(guide().ready);
}
for(const aspect of [.51,.65,.75,1,1.4])for(const ratio of [.5625,.75,1,1.778]){
 for(const zoom of [1,1.2,2,3.5,5])for(const x of [-1,.3,.5,1.8]){
  const f={...newFrame(),zoom,x,y:1-x};
  const c=frameSettings(f,settings,aspect,ratio);
  assert(c.left>=0&&c.top>=0&&c.left+c.w<=1.000001&&c.top+c.h<=1.000001);
  assert(Math.abs(c.w*ratio/c.h-aspect)<.000001);
 }
}
const area={clientWidth:400,clientHeight:600,getBoundingClientRect:()=>({left:0,top:0,width:400,height:600}),
 setPointerCapture(){},addEventListener(type,fn){this[type]=fn}};
const compareButton={setPointerCapture(){}};
const el=()=>area,control=()=>compareButton;
let selected=null,lesson=null,demo=null,source=true,busy=false,compare=false,zoomCount=0;
function frameGeometry(){return {aspect:2/3,sourceRatio:.75,rect:frameRect(frame,2/3,.75)}}
function showZoom(){zoomCount++}
function schedulePaint(){}
function syncCamera(){}
function showMeter(){}
const pt=(i,x,y)=>({pointerId:i,clientX:x,clientY:y,button:0,target:{closest:()=>null}});
initGestures();
area.onpointerdown(pt(1,80,150));area.onpointerup(pt(1,80,150));
assert(frame.touched);assert.equal(frame.zoom,1);
const old=JSON.stringify(settings);
area.onpointerdown(pt(1,100,300));area.onpointerdown(pt(2,300,300));
area.onpointermove(pt(2,400,300));assert.equal(frame.zoom,1.5);
area.onpointermove(pt(2,200,300));assert.equal(frame.zoom,1);
area.onpointerup(pt(2,200,300));area.onpointerup(pt(1,100,300));
assert.equal(zoomCount,2);
area.wheel({...pt(1,180,150),ctrlKey:false,deltaY:-100});assert.equal(frame.zoom,1);
area.wheel({...pt(1,180,150),ctrlKey:true,deltaY:-200,preventDefault(){}});assert.equal(frame.zoom,5);
area.wheel({...pt(1,180,150),ctrlKey:true,deltaY:200,preventDefault(){}});assert.equal(frame.zoom,1);
compareButton.onpointerdown(pt(1,0,0));assert(compare);compareButton.onpointerup();assert(!compare);
assert.equal(JSON.stringify(settings),old);
`,{assert,targets,rows,cb:()=>"",customElements:{define(){}},HTMLElement:class{}});
assert(!/zoomRail|dialTicks|openPanel|applyCoach|MediaRecorder|modeCache/.test(camera));
console.log('38 exposure records · 4 reference scenes · 90% arc · A/S/M · taps and swipes · 32 screens · 4 controls · 16 lock combinations · 400 crop cases · focus, pinch, trackpad, comparison and hint checks passed');
