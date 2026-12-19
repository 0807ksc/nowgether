'use strict';
const isDrop=k=>k==='iso'||k==='ev';
const isArc=k=>k==='depth'||k==='shutter';
// The radius is 90% of the first shallow arc. Its highest tick stays at y=18. One step spans ~24px at 390px width.
const arc={width:390,height:110,cx:195,cy:504,radius:486,step:24/486};
function arcIndex(key,value){
 return limitPhoto(value,0,photoControls[key].values.length-1);
}
function tapIndex(key,start,x,y){
 const offset=Math.atan2(x-arc.cx,arc.cy-y)/arc.step;
 return Math.round(arcIndex(key,start+offset));
}
function dragPosition(key,start,dx,width){
 return arcIndex(key,start-dx*arc.width/(width*arc.radius*arc.step));
}
function drawScale(key){
 const k=photoControls[key],last=k.values.length-1;
 // Leave the scale unlabelled beyond the end stops so the entire arc stays draggable.
 const marks=Array.from({length:last+21},(_,i)=>{
  const index=i-10,v=k.values[index],end=index===0||index===last;
  const major=v!=null&&(key==='depth'?[1.8,2.8,4,5.6,8,11,16].includes(v):end||index%3===0&&last-index>1);
  const label=key==='depth'?'ƒ'+v:'1/'+v;
  const angle=index*arc.step*180/Math.PI;
  return `<g transform="rotate(${angle} ${arc.cx} ${arc.cy})" opacity="${v==null ? .22 : 1}">
   <path d="M195 13v${major?16:9}" stroke="white" opacity="${major?1:.75}" stroke-width="${major?2:1.3}" stroke-linecap="round"/>
   ${major?`<text data-stop="${index}" x="195" y="47">${label}</text>`:''}
  </g>`;
 }).join('');
 return `<g class="scaleDisc" style="transform-origin:${arc.cx}px ${arc.cy}px">${marks}</g>
 <path class="indexLine" d="M195 6V32" stroke="currentColor" stroke-width="4" stroke-linecap="round"/>`;
}
function adjustmentMarkup(){
 return `<div class="adjust" hidden>
  <div class="vertical">
   <div class="vmarks"></div><input type="range" step="1" min="0" aria-orientation="vertical">
  </div>
  <svg class="arcScale" viewBox="0 0 390 110" preserveAspectRatio="none" fill="none" tabindex="0" role="slider" aria-orientation="horizontal" aria-valuemin="0"></svg>
  <div class="adjustHead"><strong></strong>${cb('auto','자동으로 복귀','자동')}${cb('reset','전체 자동','전체 자동')}</div>
 </div>`;
}

function positionDrop(){
 if(!isDrop(selected))return;
 const button=control(selected).getBoundingClientRect(),finder=el('.finder').getBoundingClientRect();
 const box=el('.adjust');
 box.style.setProperty('--left',limitPhoto(button.left-finder.left,5,finder.width-button.width-5)+'px');
 box.style.setProperty('--span',button.width+'px');
 box.style.setProperty('--drop',limitPhoto(innerHeight/3-finder.top,110,finder.height*.68)+'px');
}
function setupAdjustment(){
 arcDrag=null;
 el('.arcScale').classList.remove('sliding');
 const k=photoControls[selected],box=el('.adjust'),drop=isDrop(selected);
 box.hidden=!k;
 el('.finder').classList.toggle('dropOpen',drop);
 if(!k)return;
 box.classList.toggle('dropped',drop);
 box.classList.toggle('singleArc',!drop);
 box.classList.toggle('speed',selected==='shutter');
 if(!drop){
  const wheel=el('.arcScale');
  if(wheel.dataset.key!==selected){
   wheel.dataset.key=selected;
   wheel.innerHTML=drawScale(selected);
   wheel.setAttribute('aria-label',k.name+' 조절');
   wheel.setAttribute('aria-valuemax',k.values.length-1);
  }
 }
 if(drop){
  positionDrop();
  const slider=el('.vertical input');
  slider.max=k.values.length-1;slider.setAttribute('aria-label',k.name+' 조절');
  el('.vmarks').innerHTML=k.values.map((v,i)=>{
   const label=selected==='iso'?[64,400,3200,25600].includes(v):[2,1,0,-1,-2].includes(v);
   return `<i class="${label?'major':''}" style="bottom:${i*100/(k.values.length-1)}%">${label?(v>0&&selected==='ev'?'+':'')+v:''}</i>`;
  }).join('');
 }
}
function syncAdjust(){
 if(!selected)return;
 const manual=locks[selected]!=null,toggle=control('auto');
 toggle.textContent=manual?'자동':'값 고정';
 toggle.setAttribute('aria-label',manual?'자동으로 복귀':'현재 값 고정');
 const k=photoControls[selected],val=k.format(settings[selected]);
 if(isDrop(selected)){
  const slider=el('.vertical input');
  slider.disabled=!!demo;
  slider.value=k.values.indexOf(settings[selected]);slider.setAttribute('aria-valuetext',val);
  return;
 }
 const wheel=el('.arcScale'),i=k.values.indexOf(settings[selected]);
 wheel.setAttribute('aria-valuenow',i);
 wheel.setAttribute('aria-valuetext',val+(selected==='shutter'?'초':''));
 wheel.setAttribute('aria-disabled',!!demo);
 el('.adjustHead strong').textContent=k.name+' '+val+(selected==='shutter'?'초':'');
 rotateScale(arcDrag?.key===selected&&arcDrag.moved?arcDrag.position:i);
}
let arcDrag=null;
function rotateScale(position){
 const disk=el('.scaleDisc');
 if(!disk)return;
 disk.style.transform='rotate('+(-position*arc.step)+'rad)';
 for(const label of disk.querySelectorAll('text')){
  const offset=Math.abs(Number(label.dataset.stop)-position);
  label.style.opacity=String(limitPhoto(7.55-offset,0,1));
 }
}
function initAdjustment(){
 const slider=el('.vertical input');
 slider.oninput=e=>{
  if(compare||busy||demo||!isDrop(selected))return;
  locks[selected]=photoControls[selected].values[Number(e.target.value)];syncCamera();
 };
 const wheel=el('.arcScale');
 function change(index){
  if(compare||busy||demo||!isArc(selected))return;
  const next=photoControls[selected].values[index];
  if(locks[selected]===next)return;
  locks[selected]=next;syncCamera();
 }
 function current(){
  return photoControls[selected].values.indexOf(settings[selected]);
 }
 wheel.onpointerdown=e=>{
  if(e.button!==0||arcDrag||demo||compare||busy||!source||!isArc(selected))return;
  e.preventDefault();
  const rect=wheel.getBoundingClientRect();
  arcDrag={key:selected,id:e.pointerId,start:current(),x:e.clientX,y:e.clientY,rect,moved:false};
  wheel.setPointerCapture(e.pointerId);
  wheel.classList.add('sliding');
 };
 wheel.onpointermove=e=>{
  const d=arcDrag;
  if(!d||e.pointerId!==d.id||d.key!==selected||demo||compare)return;
  const dx=e.clientX-d.x;
  if(!d.moved&&Math.abs(dx)<5)return;
  d.moved=true;
  d.position=dragPosition(selected,d.start,dx,d.rect.width);
  rotateScale(d.position);
  const index=Math.round(d.position);
  if(index!==current())change(index);
 };
 function finish(e){
  const d=arcDrag;
  if(!d||e.pointerId!==d.id)return;
  arcDrag=null;
  wheel.classList.remove('sliding');
  if(d.key!==selected||demo)return;
  if(e.type==='pointerup'&&!d.moved&&Math.hypot(e.clientX-d.x,e.clientY-d.y)<6){
   const x=(d.x-d.rect.left)*arc.width/d.rect.width,y=(d.y-d.rect.top)*arc.height/d.rect.height;
   change(tapIndex(selected,d.start,x,y));
  }
  rotateScale(current());
 }
 wheel.onpointerup=wheel.onpointercancel=wheel.onlostpointercapture=finish;
 wheel.onkeydown=e=>{
  if(!isArc(selected)||arcDrag)return;
  const i=current(),last=photoControls[selected].values.length-1;
  const dest={ArrowDown:i-1,ArrowLeft:i-1,ArrowUp:i+1,ArrowRight:i+1,PageDown:i-3,PageUp:i+3,Home:0,End:last}[e.key];
  if(dest!=null){e.preventDefault();change(arcIndex(selected,dest))}
 };
}

