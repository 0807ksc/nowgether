'use strict';
// The demo uses pre-approved samples. Only the author controls scheduling here.
const delays = [10,30,60];
const durationText = minutes => minutes===60?'1시간':minutes+'분';
const queue = () => state.mine.filter(p=>p.pending);
const timingLabel = () => state.timing==='manual'?'수동 발행':
  state.timing===0?'즉시 발행':durationText(state.timing)+' 뒤 발행';
function scheduledLabel(p) {
  if(!Number.isFinite(p.releaseAt))return p.held?'보류 중':'수동 발행';
  const t=new Date(p.releaseAt);
  const prefix=t.toDateString()===new Date().toDateString()?'':'내일 ';
  return prefix+t.toLocaleTimeString('ko-KR',{hour:'numeric',minute:'2-digit',hour12:true})+' 발행 예정';
}
function queueShortcut(){
  const count=queue().length;
  return btn('queue',icon('clock',19)+'발행 대기'+(count?`<b>${count}</b>`:'')+icon('go',16),'queueShortcut');
}
function publishButtons(p){
  const pause=Number.isFinite(p.releaseAt)?btn('pause:'+p.id,'보류','pause'):'';
  return `<div class="publishButtons">${pause}${btn('publish:'+p.id,'발행','release')}</div>`;
}
function queuePage(){
  const list=queue();
  return heading('발행 대기',btn('timing',icon('tune',17)+'발행 설정','link timing'))+
   (list.length?list.map(p=>`<div class="queueRow">
     ${btn('detail:'+p.id,photo(p),'thumb',descriptions[p.pic]+' 상세')}
     <span class="queueCopy"><strong>${scheduledLabel(p)}</strong><small>${escape(p.caption||descriptions[p.pic])}</small></span>
     ${publishButtons(p)}</div>`).join(''):
   `<div class="queueEmpty">${icon('clock',32)}<b>발행 대기 중인 사진이 없어요.</b>${btn('camera','지금 찍기','soft')}</div>`);
}
function timingSheet(){
  const mode=state.timing==='manual'?'manual':state.timing===0?'immediate':'delay';
  const option=(value,title)=>`<label class="modeOption">
    <input type="radio" name="mode" value="${value}" ${mode===value?'checked':''}>${title}</label>`;
  const selected=mode==='delay'?state.timing:state.lastDelay;
  modal('발행 설정',`<form id="timingForm">
   ${option('immediate','즉시 발행')}${option('delay','지연 발행')}
   <div class="intervals" ${mode==='delay'?'':'hidden'}>${delays.map(n=>`<label>
     <input type="radio" name="minutes" value="${n}" ${selected===n?'checked':''}><span>${durationText(n)}</span>
   </label>`).join('')}</div>
   ${option('manual','수동 발행')}
   <p class="note">다음 촬영부터 적용돼요. 사진은 심사를 거쳐 공개돼요.</p>
   <button class="primary">완료</button></form>`);
  const form=$('#timingForm');
  form.onchange=()=>$('.intervals').hidden=form.elements.mode.value!=='delay';
  form.onsubmit=e=>{
    e.preventDefault();
    const {mode,minutes}=form.elements;
    if(mode.value==='delay')state.lastDelay=Number(minutes.value);
    state.timing=mode.value==='manual'?'manual':mode.value==='immediate'?0:state.lastDelay;
    closeSheet();save();render();notify('다음 촬영부터 '+timingLabel());
  };
}
function releasePhoto(p){
  p.pending=false;
  p.when='방금 전';
  p.publishedAt=Date.now();
  delete p.held;
  delete p.releaseAt;
  state.mine.splice(state.mine.indexOf(p),1);
  state.mine.unshift(p);
}
function managePhoto(p,hold){
  if(!p?.pending||p.who!==0)return;
  if(hold){
    if(!Number.isFinite(p.releaseAt))return;
    p.held=true;
    p.releaseAt=null;
  }else releasePhoto(p);
  closeSheet();save();render();
  notify(hold?'자동 발행을 멈췄어요.':'발행했어요.');
}
let releaseTimer;
function scheduleNext(){
  clearTimeout(releaseTimer);
  const times=queue().map(p=>p.releaseAt).filter(Number.isFinite);
  if(!times.length)return;
  const now=Date.now();
  const midnight=new Date(now).setHours(24,0,0,0);
  releaseTimer=setTimeout(()=>refreshQueue(true),Math.max(0,Math.min(midnight,...times)-now));
}
function refreshQueue(force=false){
  const now=Date.now();
  const due=queue().filter(p=>Number.isFinite(p.releaseAt)&&p.releaseAt<=now)
    .sort((a,b)=>a.releaseAt-b.releaseAt||a.id-b.id);
  if(due.length){
    due.forEach(releasePhoto);
    save();
    const active=due.find(p=>sheet.classList.contains('detail')&&sheet.querySelector('[data-post="'+p.id+'"]'));
    if(active&&sheet.open)detail(active);
  }
  if(force||due.length)render();
  else scheduleNext();
}
function syncQueue(){
  if(!scene){
    try {
      const current=JSON.parse(localStorage.getItem(key));
      if(current)state={...initial,...current};
    }catch{}
  }
  refreshQueue(true);
}
window.addEventListener('pageshow',e=>{if(e.persisted)syncQueue()});
document.addEventListener('visibilitychange',()=>{if(!document.hidden)syncQueue()});
window.addEventListener('storage',e=>{
  if(scene||e.key!==key)return;
  if(!e.newValue)return location.reload();
  syncQueue();
});
