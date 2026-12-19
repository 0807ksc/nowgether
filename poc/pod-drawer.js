'use strict';
// A pod lives inside one post. Both sides use the same width, hit area and travel.
const drawerThreshold=.32;
function drawerNav(){
 const subscribed=feed==='following';
 const option=(on,action,title,sign)=>btn(action,icon(sign,18)+title+(on?icon('down',13):''),'lensTab',on?title+(subscribed?' · 피드 정렬':' · 사진 탐색'):title,`aria-pressed="${on}"`);
 const selector=`<nav class="lensSwitch" aria-label="피드 선택" data-feed="${feed}">
   ${option(subscribed,subscribed?'sort':'following','팔로잉','circlePeople')}
   ${option(!subscribed,subscribed?'recommend':'explore','추천','sparkle')}
 </nav>`;
 const selected=page==='user'&&person===0||['queue','history','save'].includes(page)?'user:0':page==='explore'?'find':page;
 const tab=(id,name,glyph)=>btn(id,glyph+`<span>${name}</span>`,'dockItem',name,selected===id?'aria-current="page"':'');
 const logo=brand.replace('class="brand"','class="brand v4Brand"');
 $('#rail').innerHTML=`<div class="v4Top">
  ${page==='home'?logo:ib('more','내 메뉴','lines',22)}
  ${page==='home'?selector:logo}
  ${ib('bell','알림','bell',22,state.read?'':'dot')}
 </div>
 <div class="dockBase"><nav class="v4Dock" aria-label="하단 메뉴">
  ${tab('home','홈',icon('home',23))}
  ${tab('find','발견',icon('find',24))}
  ${btn('camera',icon('camera',26),'dockCamera','지금 찍기')}
  ${tab('pod','팟',icon('pod',25))}
  ${tab('user:0','내 프로필',avatar(0,23))}
 </nav></div>`;
}
function drawerFeed(list){
 return `<section class="drawerFeed">
  ${waitingLink()}
  ${list.length?list.map(p=>drawerPost(p)).join(''):missing()}
 </section>`;
}
function drawerMembers(p){
 if(p.pending||p.pod==null)return [];
 const list=podPosts(p.pod);
 // Start with a different photographer. Include the source once in the album.
 const start=list.findIndex(item=>item.who!==p.who);
 return start<0?[]:list.slice(start).concat(list.slice(0,start));
}
function drawerPost(p,opened=false){
 const list=drawerMembers(p);
 const inside=opened&&list.length>0;
 return `<article class="drawer" data-origin="${p.id}" data-open="${inside}">
  <div class="drawerTrack">
   <div class="drawerFace" data-post="${p.id}" ${inside?'inert':''}>${drawerBody(p,list,-1)}</div>
   ${list.length?`<div class="drawerFace album" data-post="${list[0].id}" data-index="0" ${inside?'':'inert'}>${drawerBody(list[0],list,0)}</div>`:''}
  </div></article>`;
}
function drawerBody(p,list,index){
 const inside=index>=0;
 const title=pods[p.pod];
 const heading=inside?btn('user:'+p.who,avatar(p.who,36)+
   `<span class="stack"><small>${icon('pod',16)}${title} POD</small><b>${names[p.who]}</b></span>`,'account'):account(p.who,p.when,36);
 const menu=ib('options:'+p.id,'게시물 메뉴','more',21);
 const controls=inside?`<button class="fold" data-drawer="close">접기 ${icon('go',13)}</button>`:
   (p.who&&!has('following',p.who)?follow(p.who):'');
 const label=inside?'오른쪽으로 밀어 팟 접기':'왼쪽으로 당겨 팟 열기';
 const grip=list.length?`<button class="grip" data-drawer="${inside?'close':'open'}" aria-label="${label}" aria-expanded="${inside}"></button>`:'';
 const status=inside?`<span class="podCount" aria-live="polite">${index+1} / ${list.length}</span>
  <div class="podDots">${list.map((item,i)=>`<button data-drawer="${i}" aria-label="${i+1}번째 사진" aria-pressed="${i===index}"></button>`).join('')}</div>`:
  list.length?`<span class="podLabel">${icon('pod',16)}${title} · ${list.length}</span>`:'';
 const stepper=inside?`<div class="podStep"><button data-drawer="prev" aria-label="이전 팟 사진" ${!index?'disabled':''}>${icon('left',17)}</button>
   <button data-drawer="next" aria-label="다음 팟 사진" ${index===list.length-1?'disabled':''}>${icon('go',17)}</button></div>`:'';
 return `<header class="row">${heading}${controls}${menu}</header>
  <div class="frame">${btn('zoom:'+p.id,photo(p),'photoBtn','사진 크게 보기')}${status}${grip}</div>
  <div class="drawerFoot">${reactions(p)}${stepper}</div>
  <p class="drawerCopy">${escape(p.caption)} ${p.tags?`<span>${escape(p.tags)}</span>`:''}</p>`;
}
function setDrawer(root,opened,focus=false){
 const [front,album]=root.querySelectorAll('.drawerFace');
 if(!album)return;
 root.dataset.open=String(opened);
 front.inert=opened;
 album.inert=!opened;
 if(focus)(opened?album:front).querySelector('.grip').focus({preventScroll:true});
}
function browseDrawer(root,action,focus=false){
 const album=root.querySelector('.album');
 const origin=post(Number(root.dataset.origin));
 if(!origin||!album)return;
 const list=drawerMembers(origin);
 if(!list.length){root.outerHTML=drawerPost(origin);return}
 const from=Number(album.dataset.index);
 const index=action==='prev'?from-1:action==='next'?from+1:Number(action);
 const target=list[index];
 if(!target||from===index)return;
 album.dataset.index=index;
 album.dataset.post=target.id;
 album.innerHTML=drawerBody(target,list,index);
 if(!matchMedia('(prefers-reduced-motion: reduce)').matches){
   album.querySelector('.visual').animate([{transform:'translateX('+(index>from?12:-12)+'%)',opacity:.5},{transform:'none',opacity:1}],{duration:190});
 }
 if(focus)(album.querySelector(`[data-drawer="${action}"]:enabled`)||album.querySelector('.podDots [aria-pressed=true]')).focus({preventScroll:true});
}
let drag=null, suppress=null;
document.addEventListener('pointerdown',e=>{
 suppress=null;
 const control=e.target.closest('.drawer .grip,.drawer .photoBtn');
 if(!control||!e.isPrimary||e.button!==0||drag)return;
 const root=control.closest('.drawer');
 if(!root.querySelector('.album'))return;
 const open=root.dataset.open==='true';
 control.setPointerCapture(e.pointerId);
 drag={root,control,id:e.pointerId,x:e.clientX,y:e.clientY,width:root.getBoundingClientRect().width,
    open,slide:open&&!control.matches('.grip'),track:root.firstElementChild};
});
document.addEventListener('pointermove',e=>{
 if(!drag||e.pointerId!==drag.id)return;
 const d=drag,dx=e.clientX-d.x,dy=e.clientY-d.y;
 if(!d.axis&&Math.max(Math.abs(dx),Math.abs(dy))>5)d.axis=Math.abs(dx)>Math.abs(dy)*1.25?'x':'y';
 if(d.axis!=='x')return;
 if(d.slide){
   d.control.style.transform='translateX('+Math.max(-28,Math.min(28,dx*.27))+'px)';
 }else{
   const travel=Math.min(d.width,Math.max(0,d.open?dx:-dx));
   const progress=travel*.88;
   d.track.style.transition='none';
   d.track.style.transform='translateX('+(d.open?progress-d.width:-progress)+'px)';
 }
});
function releaseDrawer(e){
 if(!drag||drag.id!==e.pointerId)return;
 const d=drag;drag=null;
 d.track.style.removeProperty('transition');
 d.track.style.removeProperty('transform');
 d.control.style.removeProperty('transform');
 if(e.type!=='pointerup')return;
 const dx=e.clientX-d.x,dy=e.clientY-d.y;
 if(Math.max(Math.abs(dx),Math.abs(dy))<=5&&!d.axis)return;
 // A completed drag may also produce a click, including after a short pull.
 suppress=d.root;
 if(d.axis==='y'||Math.abs(dx)<=Math.abs(dy)*1.25)return;
 if(d.slide){
   if(Math.abs(dx)>=36)browseDrawer(d.root,dx<0?'next':'prev');
 }else if((d.open?dx:-dx)>=d.width*drawerThreshold)setDrawer(d.root,!d.open);
}
for(const event of ['pointerup','pointercancel','lostpointercapture'])document.addEventListener(event,releaseDrawer);
document.addEventListener('click',e=>{
 if(suppress&&e.detail&&suppress.contains(e.target)){
   e.preventDefault();e.stopImmediatePropagation();suppress=null;return;
 }
 const button=e.target.closest('[data-drawer]');
 if(!button)return;
 const root=button.closest('.drawer'),action=button.dataset.drawer;
 if(action==='open'||action==='close')setDrawer(root,action==='open',!e.detail);
 else browseDrawer(root,action,!e.detail);
},true);
document.addEventListener('keydown',e=>{
 const root=e.target.closest('.drawer');
 if(!root||e.altKey||e.metaKey||e.ctrlKey)return;
 const inside=root.dataset.open==='true';
 if(inside&&e.key==='Escape')setDrawer(root,false,true);
 else if(inside&&['ArrowLeft','ArrowRight'].includes(e.key))browseDrawer(root,e.key==='ArrowLeft'?'prev':'next',true);
 else if(!inside&&e.key==='ArrowLeft'&&root.querySelector('.album'))setDrawer(root,true,true);
 else return;
 e.preventDefault();
});
