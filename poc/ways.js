'use strict';
// These views share the visibility, pod and author rules of the social prototype.
const tryLayout = new URLSearchParams(location.search).get('view');
const isTrial = scene==='preview' && layoutChoice.ids.includes(tryLayout);
let way = isTrial?tryLayout:scene?'drawer':layoutChoice.read()||'drawer';
let pairTopic=null, secondId=null, filmId=null;
const labels=Object.fromEntries(layoutChoice.ids.map((key,i)=>[key,layoutChoice.names[i]]));
const moveSymbols={
  circlePeople:'M15 21v-2a5 5 0 0 0-5-5H7a5 5 0 0 0-5 5v2M12.5 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM16 4a3.5 3.5 0 0 1 0 7M18 15a5 5 0 0 1 4 5',
  sparkle:'M10 3C9 10 8 11 2 12c6 1 7 2 8 9 1-7 2-8 8-9-6-1-7-2-8-9ZM19 2v6m-3-3h6M19 17v4m-2-2h4',
  lines:'M4 6h16M4 12h16M4 18h11',
  focus:'M3 9V6a3 3 0 0 1 3-3h3m6 0h3a3 3 0 0 1 3 3v3m0 6v3a3 3 0 0 1-3 3h-3m-6 0H6a3 3 0 0 1-3-3v-3M16 12a4 4 0 1 1-8 0 4 4 0 1 1 8 0',
  tiles:'M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3ZM14 14h7v7h-7Z',
  lenses:'M3 5q0-2 2-2h6v18H5q-2 0-2-2ZM15 3h4q2 0 2 2v14q0 2-2 2h-4Z',
  film:'M2 6h3v12H2zM9 3h6v18H9zM19 6h3v12h-3z',
  swap:'M4 8h16l-4-4M20 16H4l4 4',
  left:'M14.5 5 7.5 12l7 7',
  down:'M5 9l7 7 7-7',
  rise:'M6 18 18 6M6 6h12v12'
};
function syncWay(){
  const next=layoutChoice.read()||'drawer';
  if(scene||next===way)return;
  way=next;
  render();
}
window.addEventListener('pageshow',syncWay);
window.addEventListener('storage',e=>{if(!e.key||e.key===layoutChoice.key)syncWay()});

function topAndNav(){
  const film=way==='film', time=way==='time';
  document.body.dataset.view=way;
  document.body.dataset.screen=page;
  document.querySelector('meta[name="theme-color"]').content=film?'#141327':time?'#f3faf7':'#ffffff';
  if(way==='drawer')return drawerNav();
  const nav=[['home','지금',film?'film':time?'tiles':'lenses'],['find','발견','find'],['pod','팟','pod']].map(([to,text,sign])=>
    btn(to,icon(sign,20)+'<span>'+text+'</span>','wayNav',to==='home'?'홈':text,page===to?'aria-current="page"':'')).join('');
  const shutter=btn('camera',icon('focus',26)+'<span>지금 찍기</span>','wayShoot','지금 찍기');
  const menu=ib('more','내 메뉴','more',22);
  const personal=btn('user:0',avatar(0,31),'wayUser','내 프로필');
  $('#rail').innerHTML=`<div class="mast">
    ${brand}
    <nav class="wayLinks" aria-label="주요 메뉴">${nav}</nav>
    <div class="utilities">
    ${ib('search','검색','search',21)}
    ${ib('bell','알림','bell',21,state.read?'':'dot')}
    ${personal}${menu}</div>
    ${shutter}
  </div>`;
}
function availableFeed(){
  const list=live().filter(p=>feed==='following'?!p.who||has('following',p.who):p.who&&!has('following',p.who));
  if(feed==='following'&&state.sort==='star')list.sort((a,b)=>Number(has('stars',b.who))-Number(has('stars',a.who)));
  return list;
}
function switchSource(){
  const option=(name,title)=>btn(name,title+(feed===name?icon('check',19):''),'option');
  modal('사진 보기',option('following','팔로잉')+option('recommend','추천')+
   (feed==='following'?btn('sort','피드 정렬<small>'+(state.sort==='star'?'즐겨찾기 먼저':'최신순')+'</small>','option'):'')+btn('explore','사진 탐색'+icon('rise',17),'option'));
}
const sourceBtn=()=>btn('source',(feed==='following'?'팔로잉':'추천')+icon('down',16),'sourceButton','사진 보기 · '+(feed==='following'?'팔로잉':'추천'));
const waitingLink=()=>queue().length?btn('queue',icon('clock',16)+'발행 대기 '+queue().length,'waiting'):'';
const missing=()=>blank('아직 새 사진이 없어요.')+people(suggestions(),4);

function viewTile(p,kind='tile'){
 const pod=p.pod!=null&&podPosts(p.pod).length;
 return btn('detail:'+p.id,photo(p)+
   `<span class="tileCopy">${kind==='pair'?avatar(p.who,24):''}<b>${names[p.who]}</b><small>${p.when}</small></span>`+
   (pod&&kind!=='pair'?`<i>${icon('pod',17)}</i>`:''),'viewTile '+kind+'Photo',names[p.who]+' · '+descriptions[p.pic]);
}
function pairing(shown){
 const order=podOrder();
 if(!order.length)return '';
 if(!order.includes(pairTopic))pairTopic=order[0];
 const members=podPosts(pairTopic);
 const first=members[0];
 const others=members.filter(p=>p.who!==first.who);
 const right=others.find(p=>p.id===secondId)||others[0];
 secondId=right.id;
 shown.add(first.id);shown.add(right.id);
 const pairName=pods[pairTopic];
 return `<section class="pairFeature">
  <div class="pairHead">
   <div><span class="todayLabel">오늘의 팟</span>
   ${btn('group:'+pairTopic,`<h1>${pairName}</h1><span>${distinct(members)}명 ${icon('go',13)}</span>`,'pairName',pairName+' 팟 열기')}</div>
   ${btn('other',icon('swap',18)+'다른 시선','otherView')}
  </div>
  <div class="pairFrame">
   ${viewTile(first,'pair')}${viewTile(right,'pair')}
   ${btn('group:'+pairTopic,'<img alt="" src="icons/03.svg?v=4">','clasp',pairName+' 모두 보기')}
  </div>
  <div class="podPicker" aria-label="오늘의 팟 선택">${order.map(id=>btn('pair:'+id,pods[id],'pickPod','',`aria-pressed="${pairTopic===id}"`)).join('')}</div>
 </section>`;
}
function pairedHome(list){
 const shown=new Set();
 const feature=pairing(shown);
 const rest=list.filter(p=>!shown.has(p.id));
 const tiles=rest.length?`<div class="pairedTiles">${rest.map(p=>viewTile(p)).join('')}</div>`:
   list.length?blank('이 목록의 사진은 위의 팟에서 볼 수 있어요.'):missing();
 return `<div class="pairHome">${feature}<section class="pairList">
   <div class="sourceRow">${sourceBtn()}${waitingLink()}${feed==='following'?ib('sort','피드 정렬','tune',19):''}</div>
   ${tiles}
 </section></div>`;
}
function ageInMinutes(p){
 if(p.publishedAt)return Math.max(0,Math.floor((Date.now()-p.publishedAt)/60000));
 if(p.when.includes('시간'))return parseInt(p.when)*60;
 return parseInt(p.when)||0;
}
function timedHome(list){
 const groups=[[],[],[]];
 for(const p of list){
   const mins=ageInMinutes(p);
   groups[mins<60?0:mins<180?1:2].push(p);
 }
 return `<div class="timedHome">
  <div class="sourceRow">${sourceBtn()}${waitingLink()}${feed==='following'?ib('sort','피드 정렬','tune',19):''}</div>
  ${list.length?groups.map((chunk,i)=>chunk.length?`<section class="timeBlock">
   <div class="timeTitle"><span aria-hidden="true"></span><h2>${['최근 1시간','1~3시간 전','3시간 이전'][i]}</h2><small>${chunk.length}장</small></div>
   <div class="mosaic">${chunk.map(p=>viewTile(p,'time')).join('')}</div>
  </section>`:'').join(''):missing()}
 </div>`;
}
function filmHome(list){
 const index=Math.max(0,list.findIndex(p=>p.id===filmId));
 const p=list[index];
 const pad=n=>String(n).padStart(2,'0');
 filmId=p?.id;
 const pod=p?.pod!=null&&podPosts(p.pod).length;
 return `<div class="filmHome">
   <div class="sourceRow">${sourceBtn()}${waitingLink()}
   ${p?`<span class="counter">${pad(index+1)} <i>/</i> ${pad(list.length)}</span>`:''}</div>
   ${!p?missing():`<div class="still">
    ${btn('detail:'+p.id,photo(p),'stillPhoto',descriptions[p.pic]+' 상세')}
    ${pod?btn('group:'+p.pod,icon('pod',18)+pods[p.pod]+icon('go',12),'stillPod'):''}
    <div class="stillCaption">${account(p.who,p.when,34)}<p>${escape(p.caption)}</p></div>
   </div>
   <div class="filmControls">${ib('step:-1','이전 사진','left',22)}
    <div class="filmTrack">${list.map(item=>btn('still:'+item.id,photo(item),'stillThumb',names[item.who]+'의 사진 선택',`aria-pressed="${p===item}"`)).join('')}</div>
    ${ib('step:1','다음 사진','go',22)}
   </div>`}
 </div>`;
}
function home(){
 const list=availableFeed();
 if(way==='drawer')return drawerFeed(list);
 return way==='time'?timedHome(list):way==='film'?filmHome(list):pairedHome(list);
}
function centerChoice(){
 const selected=$('.stillThumb[aria-pressed=true],.pickPod[aria-pressed=true]');
 if(selected){
   const strip=selected.parentElement;
   strip.scrollLeft=selected.offsetLeft-(strip.clientWidth-selected.offsetWidth)/2;
 }
}
function refreshWay(){
 const last=document.activeElement?.dataset.do;
 main.innerHTML=home();centerChoice();
 if(last)Array.from(main.querySelectorAll('button')).find(b=>b.dataset.do===last)?.focus({preventScroll:true});
}
function changeWay(action,id){
 if(action==='source')return switchSource();
 if(action==='design')return location.assign('designs.html#'+way);
 if(action==='pair'){pairTopic=id;secondId=null}
 if(action==='other'){
   const members=podPosts(pairTopic);
   if(!members.length)return;
   const candidates=members.filter(p=>p.who!==members[0].who);
   secondId=candidates[(candidates.findIndex(p=>p.id===secondId)+1)%candidates.length].id;
 }
 if(action==='still')filmId=id;
 if(action==='step'){
   const list=availableFeed();
   if(!list.length)return;
   const idx=list.findIndex(p=>p.id===filmId);
   filmId=list[(idx+id+list.length)%list.length].id;
 }
 refreshWay();
}
let gestureStart;
document.addEventListener('touchstart',e=>{
 const pos=e.touches[0];
 gestureStart=e.touches.length===1&&e.target.closest('.still')?[pos.clientX,pos.clientY]:null;
},{passive:true});
document.addEventListener('touchend',e=>{
 if(!gestureStart||!e.target.closest('.still'))return;
 const [x,y]=gestureStart,pos=e.changedTouches[0];
 gestureStart=null;
 const dx=pos.clientX-x;
 if(Math.abs(dx)>44&&Math.abs(dx)>Math.abs(pos.clientY-y)*1.4){
   if(e.cancelable)e.preventDefault();
   changeWay('step',dx<0?1:-1);
 }
},{passive:false});
document.addEventListener('keydown',e=>{
 if(way==='film'&&page==='home'&&!document.querySelector('dialog[open]')&&
   !e.metaKey&&!e.ctrlKey&&!e.altKey&&['ArrowRight','ArrowLeft'].includes(e.key)){
   e.preventDefault();changeWay('step',e.key==='ArrowRight'?1:-1);
 }
});

function podWindows(ids){
 if(!ids.length)return blank('아직 완성된 팟이 없어요.');
 return '<div class="podWindows">'+ids.map(id=>{
   const list=podPosts(id);
   const pair=[list[0],list.find(p=>p.who!==list[0].who)];
   return btn('group:'+id,`<span class="diptych">${pair.map(p=>photo(p)).join('')}</span><span class="stack"><b>${pods[id]}</b><small>${distinct(list)}명 · ${list.length}장</small></span>${icon('go',17)}`,'podWindow');
 }).join('')+'</div>';
}
Object.assign(paths,moveSymbols);
refreshQueue(true);openLink();
