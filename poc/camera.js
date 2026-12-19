'use strict';
const cam=document.createElement('dialog');
cam.id='camera';cam.setAttribute('aria-label','사진 촬영');document.body.append(cam);
const el=selector=>cam.querySelector(selector);
const control=name=>el('[data-cam="'+name+'"]');
const cb=(id,label,body)=>`<button type="button" data-cam="${id}" aria-label="${label}">${body}</button>`;
const settings={...photoDefaults};
let frame,selected,source,stream,previewURL,compare=false,hints=true,front=false,busy=false;
let version=0,paintFrame,focusTimeout,zoomTimeout,noticeTimeout,lastRender=0;
Object.assign(paths,{
 sun:'M12 7a5 5 0 1 0 .1 0M12 1v3m0 16v3M1 12h3m16 0h3M4 4l2.2 2.2m11.6 11.6L20 20M20 4l-2.2 2.2M6.2 17.8 4 20',
 compare:'M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2ZM12 2v20M8 8v8'
});
const locks={};
let meterKey='',lastMeter=0,lesson=null,demo=null;
function readMeter(){
 if(!source||!frame)return;
 const {rect}=frameGeometry();
 const id=stream?null:samplePics[camera],key=JSON.stringify([id,rect,locks]);
 const now=performance.now();
 if(key===meterKey&&(!stream||now-lastMeter<650))return;
 meterKey=key;lastMeter=now;
 const base=sceneBases[id]||photoDefaults;
 // The reference exposure corresponds to the opening crop, not an arbitrary JPEG average.
 const reading=meterPhoto(source,id,rect,front&&!!stream);
 const original=frameRect(id===14?cafeFrame('latte'):newFrame(),frameGeometry().aspect,frameGeometry().sourceRatio);
 const light=stream?reading:reading-meterPhoto(source,id,original,false);
 Object.assign(settings,solvePhoto(base,light,locks));
}
function selectLesson(key){
 lesson=key;selected=photoControls[key]?key:null;
 setupAdjustment();syncCamera();
}
function updateCoach(){
 const hint=el('.photoHint'),marks=el('.framing');
 hint.hidden=!hints||compare||!source;
 const show=hints&&!compare&&!lesson&&!!source;
 marks.hidden=!show;
 if(hint.hidden||!source)return;
 const guide=composition(frame,frameGeometry().rect,!stream&&camera===cafeIndex);
 if(show){
  marks.classList.toggle('ready',!!guide.ready);
  marks.classList.toggle('blank',guide.x==null||!!guide.out);
  if(guide.x!=null){
   for(const key of ['x','y','tx','ty'])marks.style.setProperty('--'+key,guide[key]*100+'%');
   const dx=(guide.tx-guide.x)*marks.clientWidth,dy=(guide.ty-guide.y)*marks.clientHeight;
   marks.style.setProperty('--angle',Math.atan2(dy,dx)+'rad');
   marks.style.setProperty('--len',Math.hypot(dx,dy)+'px');
  }
 }
 const msg=demo&&lesson==='finish'?'시연을 마치고 내 설정으로 돌아가요.':
  demo&&lesson==='depth'?'같은 구도에서 ƒ1.8과 ƒ5.6을 비교해요.':
  demo&&lesson==='shutter'&&locks.shutter==null?'이번엔 셔터 속도만 바꿔볼게요.':
  photoHint(lesson,settings,locks,guide);
 const mode=priorityLabel(locks);
 const stepTitle=lesson==='finish'?'촬영 준비':(lessons.indexOf(lesson)+1)+' / 5　'+(photoControls[lesson]?.name||'구도');
 const title=mode?stepTitle+'　│　'+mode:stepTitle;
 const label=el('.photoHint small'),desc=el('.photoHint strong');
 if(label.textContent!==title)label.textContent=title;
 if(desc.textContent!==msg)desc.textContent=msg;
 control('demo').hidden=!!stream||camera!==cafeIndex;
 control('demo').textContent=demo?'중지':'시연';
 control('demo').setAttribute('aria-label',demo?'시연 중지':'코칭 시연');
 control('next').hidden=!!demo;
 control('next').setAttribute('aria-label',lesson==='finish'?'구도로 돌아가기':'다음 코칭');
}
// The optional walkthrough borrows the viewfinder and restores the exact practice state.
function stopDemo(restore=true){
 if(!demo)return;
 clearTimeout(demo.timer);cancelAnimationFrame(demo.raf);
 const previous=demo;demo=null;
 if(!restore)return;
 frame=previous.frame;
 for(const key of Object.keys(locks))delete locks[key];
 Object.assign(locks,previous.locks);
 selectLesson(previous.lesson);
}
function playDemo(arcOnly=false){
 if(demo){stopDemo();return}
 if(!source||stream||camera!==cafeIndex)return;
 demo={frame:{...frame},locks:{...locks},lesson};
 for(const key of Object.keys(locks))delete locks[key];
 frame=cafeFrame(pickedSubject(frame));el('.meter').hidden=true;
 selectLesson(arcOnly?'depth':null);
 const steps=[['iso',400],['ev',.3],['depth',1.8],['depth',5.6],['shutter',30],['shutter',250],['finish']];
 function step(){
  const pair=steps.shift();
  if(!pair){stopDemo();return}
  const [key,value]=pair;
  if(key==='shutter'){delete locks.iso;delete locks.depth}
  selectLesson(key);
  if(value==null){demo.timer=setTimeout(step,1800);return}
  const values=photoControls[key].values,first=values.indexOf(settings[key]),last=values.indexOf(value);
  const startAt=performance.now()+700;
  function sweep(time){
   const t=limitPhoto((time-startAt)/700,0,1);
   if(t>0){
    const i=Math.round(first+(last-first)*(reduce?Math.floor(t):t*t*(3-2*t)));
    if(locks[key]!==values[i]){locks[key]=values[i];syncCamera()}
   }
   if(t<1)demo.raf=requestAnimationFrame(sweep);
   else demo.timer=setTimeout(step,1300);
  }
  demo.raf=requestAnimationFrame(sweep);
 }
 const from={...frame},to=composition(frame,frameGeometry().rect,true);
 const start=performance.now()+900;
 const reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
 function move(now){
  const t=limitPhoto((now-start)/900,0,1),u=reduce?Math.floor(t):t*t*(3-2*t);
  frame.x=from.x+(to.destX-from.x)*u;frame.y=from.y+(to.destY-from.y)*u;
  if(t>0)syncCamera();
  if(t<1)demo.raf=requestAnimationFrame(move);
  else demo.timer=setTimeout(step,1200);
 }
 if(arcOnly){steps.splice(0,2);step()}
 else demo.raf=requestAnimationFrame(move);
}
function cafeFrame(id){
 const s=cafeSubjects[id];
 return {...newFrame(),zoom:1.35,x:s.x,y:s.y,focusX:s.x,focusY:s.y};
}


function settingButton(id){
 const name=photoControls[id].name;
 return cb(id,name,`<span>${name}<em></em></span><b></b>`);
}
function photoUI(){
 return `<div class="capture">
  <header class="photoTop">${cb('exit','카메라 닫기',icon('close',23))}
   <div class="choices upper" role="group" aria-label="감도와 밝기">${settingButton('iso')}${settingButton('ev')}</div>
   ${cb('compare','누르고 원본 비교',icon('compare',16)+'원본')}</header>
  <div class="finder">
   <canvas aria-label="촬영 화면" role="img"></canvas><video muted playsinline autoplay hidden></video>
   <div class="framing" aria-hidden="true" hidden><i></i><u></u><b></b></div>
   <div class="photoHint" hidden>
    <div role="status"><small></small><strong></strong></div>
    ${cb('demo','코칭 시연','시연')}${cb('next','다음 코칭','<i></i>')}
   </div><div class="meter" hidden><span>${icon('sun',19)}</span></div>
   <div class="scaleLabel" hidden></div><div class="camMessage" role="status" hidden></div>
   ${adjustmentMarkup()}
  </div>
  <div class="photoBase">
   <div class="choices lower" role="group" aria-label="조리개와 셔터">${settingButton('depth')}
    ${cb('hint','촬영 코칭',icon('sparkle',15)+'코칭')}${settingButton('shutter')}</div>
   <div class="shutterRow">${cb('cycle','다음 예시 사진','')}${cb('fire','사진 찍기','<i></i>')}${cb('device','기기 카메라 연결',icon('camera',24))}</div>
   <div class="camHint"></div>
  </div></div>`;
}
function openCamera(key=null,preview=false){
 closeSheet();
 if(!cam.open){
  camera=cafeIndex;front=false;for(const id of Object.keys(locks))delete locks[id];Object.assign(settings,photoDefaults);cam.showModal();
 }
 source=null;selected=Object.hasOwn(photoControls,key)?key:null;compare=false;
 lesson=selected;cam.innerHTML=photoUI();
 initGestures();
 initAdjustment();
 setupAdjustment();
 const loading=loadScene();
 if(preview){
  const ticket=version;
  loading.then(()=>{if(cam.open&&source&&ticket===version&&!demo){hints=true;playDemo(preview==='arc')}});
 }
}
function disposeSource(){
 stopDemo(false);meterKey="";version++;cancelAnimationFrame(paintFrame);paintFrame=0;
 stream?.getTracks().forEach(track=>track.stop());stream=null;
 if(previewURL)URL.revokeObjectURL(previewURL);
 source=null;previewURL=null;busy=false;compare=false;
 for(const timer of [focusTimeout,zoomTimeout,noticeTimeout])clearTimeout(timer);
}
function prepareScene(){
 disposeSource();
 frame=newFrame();
 if(camera===cafeIndex)frame=cafeFrame("latte");
 for(const name of ['.meter','.scaleLabel','.camMessage'])el(name).hidden=true;
 el('video').srcObject=null;
 control('fire').disabled=true;
}
async function loadScene(){
 prepareScene();
 const ticket=version;
 syncCamera();
 try{
  const image=await photoSource(samplePics[camera]);
  if(ticket!==version||!cam.open)return;
  source=image;syncCamera();
 }catch{if(ticket===version)message('예시를 불러오지 못했어요. 다른 사진을 골라보세요.')}
}
async function connect(){
 prepareScene();frame=newFrame();const ticket=version;
 busy=true;syncCamera();message('기기 카메라를 연결하고 있어요.');
 try{
  const media=await navigator.mediaDevices.getUserMedia({audio:false,video:{facingMode:{ideal:front?'user':'environment'}}});
  if(ticket!==version||!cam.open){media.getTracks().forEach(t=>t.stop());return}
  stream=media;
  const v=el('video');v.srcObject=stream;await v.play();
  if(ticket!==version||!cam.open)return;
  source=v;busy=false;el('.camMessage').hidden=true;syncCamera();
 }catch{
  if(ticket!==version||!cam.open)return;
  await loadScene();
  if(cam.open&&el('.finder'))message('카메라 연결과 권한을 확인해 주세요.');
 }
}
function message(text){
 const node=el('.camMessage');node.hidden=false;node.textContent=text;
 clearTimeout(noticeTimeout);noticeTimeout=setTimeout(()=>node.hidden=true,2600);
}
function syncCamera(){
 if(!cam.open||!el('.finder'))return;
 const previous=control('cycle'),nextPic=stream?samplePics[camera]:samplePics[(camera+1)%samplePics.length];
 if(previous.dataset.pic!==String(nextPic)){previous.dataset.pic=nextPic;previous.innerHTML=photo(nextPic)}
 previous.setAttribute('aria-label',stream?'예시 사진으로 돌아가기':'다음 예시 사진');
 const device=control('device');
 if(device.dataset.live!==String(!!stream)){
  device.innerHTML=stream?icon('switch',25):icon('camera',24);
  device.dataset.live=!!stream;
  device.setAttribute('aria-label',stream?'전후면 전환':'기기 카메라 연결');
 }
 
 control('hint').setAttribute('aria-pressed',hints);
 control('compare').setAttribute('aria-pressed',compare);
 readMeter();
 updateCoach();
 control('fire').disabled=busy||!source||!!demo;
 el('.capture').classList.toggle('playing',!!demo);
 for(const btn of cam.querySelectorAll('button:not([data-cam=fire],[data-cam=demo],[data-cam=exit])'))btn.disabled=!!demo||(busy&&btn===device);
 cam.classList.toggle('comparing',compare);
 for(const [id,k] of Object.entries(photoControls)){
  const b=control(id),val=k.format(settings[id]);
  b.setAttribute('aria-pressed',selected===id);
  b.querySelector('b').textContent=val;
  const manual=locks[id]!=null;
  b.classList.toggle('changed',manual);
  b.querySelector('em').textContent=manual?'M':'AUTO';
  b.setAttribute('aria-description',(manual?'수동 ':'자동 ')+val);
 }
 syncAdjust();
 el('.camHint').textContent=stream?'이 기기에만 저장 · 촬영 효과 예시':'Z 7 · 35mm 예시　전체 공개 · '+timingLabel();
 schedulePaint();
}
function frameGeometry(){
 const area=el('.finder'),aspect=area.clientWidth/area.clientHeight;
 const bounds=sourceBounds(source,stream?null:samplePics[camera]);
 const sourceRatio=bounds.w/bounds.h;
 return {aspect,sourceRatio,rect:frameRect(frame,aspect,sourceRatio)};
}
function schedulePaint(){
 if(paintFrame||!source||!cam.open)return;
 paintFrame=requestAnimationFrame(time=>{
  paintFrame=0;
  if(!source||!cam.open||!el('.finder'))return;
  if(!stream||time-lastRender>=50){
   lastRender=time;
   const {aspect,sourceRatio}=frameGeometry(),canvas=el('.finder canvas');
   const width=Math.min(900,Math.round(el('.finder').clientWidth*Math.min(2,devicePixelRatio||1)));
   const height=Math.round(width/aspect);
   if(width&&height){
    if(canvas.width!==width||canvas.height!==height){canvas.width=width;canvas.height=height}
    drawPhoto(canvas,source,stream?null:samplePics[camera],frameSettings(frame,settings,aspect,sourceRatio),compare,front&&!!stream);
   }
  }
  if(stream){if(time-lastMeter>=650)syncCamera();else schedulePaint()}
 });
}
function showMeter(point){
 const node=el('.meter'),area=el('.finder');
 const x=point.x*area.clientWidth;
 node.style.left=limitPhoto(x,32,area.clientWidth-32)+'px';
 node.style.top=limitPhoto(point.y*area.clientHeight,36,area.clientHeight-36)+'px';
 node.classList.toggle('flip',point.x>.78);
 node.style.setProperty('--offset',(-settings.ev*20)+'px');
 node.hidden=false;
 clearTimeout(focusTimeout);focusTimeout=setTimeout(()=>node.hidden=true,2000);
}
function showZoom(){
 const label=el('.scaleLabel');label.hidden=false;
 label.textContent=frame.zoom.toFixed(1)+'×';
 clearTimeout(zoomTimeout);zoomTimeout=setTimeout(()=>label.hidden=true,850);
}
function initGestures(){
 const area=el('.finder'),points=new Map(),original=control('compare');
 let start=null;
 const point=e=>{
  const r=area.getBoundingClientRect();
  return {x:(e.clientX-r.left)/r.width,y:(e.clientY-r.top)/r.height};
 };
 const pair=()=>{
  const [a,b]=points.values();
  return {x:(a.x+b.x)/2,y:(a.y+b.y)/2,distance:Math.max(1,Math.hypot((a.x-b.x)*area.clientWidth,(a.y-b.y)*area.clientHeight))};
 };
 function beginPinch(mid){
  const {rect}=frameGeometry();
  return {x:rect.left+mid.x*rect.w,y:rect.top+mid.y*rect.h,zoom:frame.zoom,distance:mid.distance};
 }
 function zoom(initial,mid){
  const {aspect,sourceRatio}=frameGeometry();
  pinchFrame(frame,initial,mid,mid.distance,aspect,sourceRatio);
  el('.meter').hidden=true;showZoom();syncCamera();
 }
 area.onpointerdown=e=>{
  if(!source||busy||compare||e.button!==0||e.target.closest('.adjust,.photoHint')||demo||points.size>=2)return;
  const p=point(e);
  area.setPointerCapture(e.pointerId);points.set(e.pointerId,p);
  if(points.size===2){start={pinch:beginPinch(pair())};return}
  start={p,rect:frameGeometry().rect,ev:settings.ev,action:e.target.closest('.meter span')?'light':null};
 };
 area.onpointermove=e=>{
  if(!source||demo||compare||!points.has(e.pointerId)||!start)return;
  const p=point(e);points.set(e.pointerId,p);
  if(points.size===2){zoom(start.pinch,pair());return}
  const dx=p.x-start.p.x,dy=p.y-start.p.y;
  if(!start.action&&Math.hypot(dx*area.clientWidth,dy*area.clientHeight)>6)start.action='pan';
  if(start.action==='light'){
   locks.ev=limitPhoto(Math.round((start.ev-dy*area.clientHeight/75)*10)/10,-2,2);
   if(lesson!=='ev'){lesson='ev';selected='ev';setupAdjustment()}
   showMeter({x:parseFloat(el('.meter').style.left)/area.clientWidth,y:parseFloat(el('.meter').style.top)/area.clientHeight});
   syncCamera();
  }else if(start.action==='pan'){
   const r=start.rect;
   placeFrame(frame,r,r.left+(.5-dx)*r.w,r.top+(.5-dy)*r.h);
   el('.meter').hidden=true;syncCamera();
  }
 };
 area.onpointerup=e=>{
  if(!points.delete(e.pointerId)||!start)return;
  if(!start.action&&!start.pinch&&source){
   const {rect:r,p}=start;
   frame.focusX=r.left+p.x*r.w;frame.focusY=r.top+p.y*r.h;frame.touched=true;
   if(!selected)lesson=null;
   showMeter(p);syncCamera();
  }
  start=null;
 };
 area.onpointercancel=area.onlostpointercapture=e=>{if(points.delete(e.pointerId))start=null};
 // Trackpads expose a pinch as a ctrl-modified wheel event. Ordinary scrolling never zooms.
 area.addEventListener('wheel',e=>{
  if(!e.ctrlKey||!source||compare||e.target.closest('.adjust,.photoHint')||demo)return;
  e.preventDefault();
  const mid={...point(e),distance:1},initial=beginPinch(mid);
  mid.distance=Math.exp(-e.deltaY*.01);zoom(initial,mid);
 },{passive:false});
 const preview=value=>{compare=value;syncCamera()};
 original.oncontextmenu=e=>e.preventDefault();
 original.onpointerdown=e=>{original.setPointerCapture(e.pointerId);preview(true)};
 original.onkeydown=e=>{if([' ','Enter'].includes(e.key)){e.preventDefault();preview(true)}};
 original.onkeyup=original.onpointerup=original.onpointercancel=original.onlostpointercapture=original.onblur=()=>{if(compare)preview(false)};
}
function fire(){
 if(!source||busy||compare||demo)return;
 const {aspect,sourceRatio}=frameGeometry();
 const crop=frameSettings(frame,settings,aspect,sourceRatio);
 crop.manual=Object.keys(locks);
 if(scene==="beta")return saveBetaShot(crop);
 if(!stream){
  crop.subject=pickedSubject(frame);
  cam.close();addPhoto(crop);return;
 }
 busy=true;control('fire').disabled=true;
 const canvas=document.createElement('canvas');
 canvas.width=Math.max(1,Math.min(1600,Math.round(source.videoWidth*crop.w)));
 canvas.height=Math.round(canvas.width/aspect);
 drawPhoto(canvas,source,null,crop,false,front);
 const token=version;
 canvas.toBlob(blob=>{
  if(token!==version||!cam.open)return;
  if(!blob){busy=false;syncCamera();message('저장할 수 없어요. 다시 찍어 주세요.');return}
  disposeSource();previewURL=URL.createObjectURL(blob);
  cam.innerHTML=`<div class="localPreview"><img alt="촬영 결과" src="${previewURL}"><p>${shotLabel(crop)}</p><div>${cb('exit','닫기','닫기')}<a href="${previewURL}" download="now.jpg">기기에 저장</a>${cb('again','다시 찍기','다시 찍기')}</div></div>`;
 },'image/jpeg',.93);
}
cam.addEventListener('click',e=>{
 const a=e.target.closest('button')?.dataset.cam;
 if(!a)return;
 if(a==='exit')return cam.close();
 if(a==='demo')return playDemo();
 if(demo||compare)return;
 if(a==='next')return selectLesson(lessons[(lessons.indexOf(lesson)+1)%lessons.length]);
 if(a==='auto'){if(locks[selected]!=null)delete locks[selected];else locks[selected]=settings[selected];syncCamera();return}
 if(a==='reset'){for(const key of Object.keys(locks))delete locks[key];selectLesson(null);return}
 if(a==='again'){openCamera();connect();return}
 if(a==='hint'){hints=!hints;syncCamera();return}
 if(a==='device'){if(stream)front=!front;connect();return}
 if(a==='cycle'){if(!stream)camera=(camera+1)%samplePics.length;loadScene();return}
 if(a==='fire')return fire();
 if(Object.hasOwn(photoControls,a)){
  selectLesson(selected===a?null:a);
 }
});
cam.addEventListener('cancel',e=>{
 if(demo){e.preventDefault();stopDemo()}else if(selected&&el('.finder')){e.preventDefault();selectLesson(null)}
});
cam.addEventListener('close',()=>{arcDrag=null;disposeSource()});
new ResizeObserver(()=>{if(cam.open&&el('.finder')){positionDrop();syncCamera()}}).observe(cam);
window.addEventListener('pagehide',()=>cam.close());
document.addEventListener('visibilitychange',()=>{if(document.hidden&&cam.open)cam.close()});
