"use strict";
const $ = s => document.querySelector(s);
const main = $("#main"), sheet = $("#sheet");
const paths = {
  clock:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM12 6v6l4 2',
  home:'M3 10Q3 8.8 4 8L10 3Q12 1.3 14 3L20 8Q21 8.8 21 10V19Q21 21 19 21H15V15Q15 14 14 14H10Q9 14 9 15V21H5Q3 21 3 19Z',
  find:'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM16.4 7.6l-2.8 6-6 2.8 2.8-6Z',
  search:'M18.5 10.5a8 8 0 1 1-16 0 8 8 0 0 1 16 0ZM16.5 16.5l5 5',
  bell:'M4.5 10a7.5 7.5 0 0 1 15 0c0 5 2.1 5 2.1 7q0 1.3-2 1.3H4.4q-2 0-2-1.3c0-2 2.1-2 2.1-7M10 21q2 2 4 0',
  pod:'M13.5 12a5.5 5.5 0 1 1-11 0 5.5 5.5 0 0 1 11 0ZM21.5 12a5.5 5.5 0 1 1-11 0 5.5 5.5 0 0 1 11 0Z',
  save:'M5 5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v16l-7-4.5L5 21Z',
  heart:'M12 21S2 15 2 8.5a5.4 5.4 0 0 1 10-3 5.4 5.4 0 0 1 10 3C22 15 12 21 12 21Z',
  comment:'M21.5 11.6a9.4 9.4 0 0 1-13.2 8.8l-5.8 1 1.4-5.3a9.4 9.4 0 1 1 17.6-4.5Z',
  send:'M2 10 22 2l-8 20-3.7-8.3ZM10.3 13.7 22 2',
  tune:'M3 7h8m5 0h5M3 17h3m5 0h10M16 7a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0ZM11 17a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0Z',
  camera:'M7 6 9 3.5h6L17 6h2q3 0 3 3v8q0 3-3 3H5q-3 0-3-3V9q0-3 3-3ZM16 13a4 4 0 1 1-8 0 4 4 0 0 1 8 0Z',
  close:'M5.5 5.5l13 13m0-13-13 13',go:'M9 5l7 7-7 7', back:'M20 12H4l7 7m-7-7 7-7',
  plus:'M5 12h14M12 5v14',trend:'M2 17l7-7 4 4 8-9m-7 0h7v7',
  more:'M4 12h.01M12 12h.01M20 12h.01',check:'M4 12l5 5L20 6',
  star:'M12 2l3 6.5L22 10l-5.2 5.2L18 22l-6-3.5L6 22l1.2-6.8L2 10l7-1.5Z',
  history:'M3 5v5h5M3 10a9.4 9.4 0 1 1 .5 6M12 7v5l3 2',
  world:'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM2 12h20M12 2q-9 10 0 20 9-10 0-20Z',
  switch:'M21 4v6h-6M3 20v-6h6M21 10A9 9 0 0 0 5 6M3 14a9 9 0 0 0 16 4'
};
const icon = (id,size=23) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" stroke="currentColor" stroke-width="${id==='more'?3.4:1.9}" fill="none" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="${paths[id]}"/></svg>`;
const defaultBrand=`<button class="brand" data-do="home" aria-label="나우게더 홈"><svg viewBox="0 0 44 34" width="41" height="34" fill="none" stroke="currentColor" stroke-width="6.7"><rect x="6" y="3.7" width="16.8" height="26.2" rx="8.4" transform="rotate(34 14.4 17)"/><rect x="21.2" y="3.7" width="16.8" height="26.2" rx="8.4" transform="rotate(34 29.6 17)"/></svg>nowgether</button>`;
function chosenBrand(){
 const id=iconSelection.read();
 let favicon=document.querySelector('link[rel="icon"]');
 if(!favicon){
   favicon=document.createElement('link');
   favicon.rel='icon';
   document.head.append(favicon);
 }
 if (!id) {
   const mark=defaultBrand.match(/<svg.*<\/svg>/)[0].replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ').replace('currentColor','#6844f6');
   favicon.href='data:image/svg+xml,'+encodeURIComponent(mark);
   return defaultBrand;
 }
 favicon.href=iconSelection.src(id);
 return defaultBrand.replace(/<svg.*<\/svg>/,`<img width="32" height="32" style="border-radius:23%" src="${iconSelection.src(id)}" alt="">`);
}
let brand=chosenBrand();
function syncBrand(){
 const next=chosenBrand();
 if (next===brand) return;
 brand=next;
 if(document.body.dataset.view==='drawer')return drawerNav();
 document.querySelectorAll('button.brand').forEach(el=>el.outerHTML=brand);
}
window.addEventListener('storage',e=>{if(!e.key||e.key===iconSelection.key)syncBrand();});
window.addEventListener('pageshow',syncBrand);
const names=['지우','서윤','도현','하은','민준','유진','준호','두부','소희','현우','다은','정우','후추','나연','재현','하린'];
const handles=['jiwoo.now','yoon.day','do.hyun','haeun.zip','minjun','yujin.log','junho','dubu.walk','sohee.kr','hyunwoo','daeun.lee','jeong.woo','pepper_cat','nayeon.j','jaehyun','harin.y'];
const pods=['여름 바다','오늘의 러닝','오늘의 커피','멍멍이 산책','야구장 직관','하늘 수집','디저트 타임','꽃 한 다발'];
const descriptions=['파란 바다와 흰 모자를 쓴 여행자','아이스 커피와 크루아상','한강을 따라 달리는 두 사람','잔디밭에서 웃는 강아지','파라솔이 있는 해변','응원석에서 본 야구장','빌딩 사이 구름','바다와 빨간 보드','딸기 빙수','분홍 튤립','하늘 아래 아이스커피','라테 아트','강변을 달리는 사람','러닝 트랙 위의 발','창가의 라테와 딸기 케이크'];
// Each publication has an independent id, author, photo, potential pod, caption and relative publication time.
const examples=[
 [1,0,0,'바다 보러 훌쩍 떠난 하루 🌊',128,'12분 전'],
 [2,1,2,'오늘의 첫 잔은 여기서 ☕',72,'18분 전'],
 [3,2,1,'바람이 좋아서 5km 더!',93,'26분 전'],
 [7,3,3,'산책이라는 말만 나와도 이 표정 🐾',185,'35분 전'],
 [4,5,4,'오늘은 꼭 이기자 ⚾',86,'48분 전'],
 [5,6,5,'신호 기다리다 고개를 들었는데',122,'1시간 전'],
 [6,4,0,'파라솔 아래서 아무것도 안 하기',54,'2시간 전'],
 [8,8,6,'빙수는 역시 딸기 🍓',65,'3시간 전'],
 [9,7,0,'올해 첫 서핑 성공!',79,'4시간 전'],
 [10,9,7,'나한테 주는 꽃',36,'5시간 전'],
 [11,10,2,'더울 땐 아메리카노',54,'6시간 전'],
 [12,11,2,'라테로 시작',23,'7시간 전'],
 [13,12,1,'강변을 따라',21,'8시간 전'],
 [14,13,1,'새 러닝화 첫날',33,'9시간 전']
].map(([who,pic,pod,caption,likes,when],i)=>({id:i+1,who,pic,pod,caption,likes,when}));
const key='nowgether.social.v2';
const initial={timing:30,lastDelay:30,following:[1,2,3,4,5,6,7],stars:[1],liked:[],saved:[],blocked:[],reported:[],read:false,mine:[],seen:[],comments:{1:[[3,'바다 색 진짜 예쁘다 😍'],[2,'나도 이번 주말엔 바다로!'],[5,'파도 소리 들리는 것 같아'],[4,'청량하다!']]},sort:'latest',seq:0};
const scene=new URLSearchParams(location.search).get('scene');
let topic=-1, state;
try{state={...initial,...(scene?{}:JSON.parse(localStorage.getItem(key)))}}catch{state=initial}
let page='home', feed='following', person=0, historyStack=[], camera=0, timer;
const escape=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const btn=(action,body,cls='',label='',extra='')=>`<button type="button" data-do="${action}" class="${cls}" ${label?'aria-label="'+label+'"':''} ${extra}>${body}</button>`;
const ib=(action,title,id,size=23,cls='')=>btn(action,icon(id,size),'ib '+cls,title);
const has=(k,id)=>state[k].includes(id);
function toggle(k,id){state[k]=has(k,id)?state[k].filter(n=>n!==id):[...state[k],id];save()}
function notify(text){clearTimeout(timer);$('#toast').textContent=text;timer=setTimeout(()=>$('#toast').textContent='',2300)}
function save(){if(scene)return;try{localStorage.setItem(key,JSON.stringify(state))}catch{notify('이 브라우저에서는 변경 내용을 저장할 수 없어요.')}}
const visible=p=>!has('blocked',p.who)&&!has('reported',p.id);
const all=()=>[...state.mine,...examples].filter(visible);
const live=()=>all().filter(p=>!p.pending);
const post=id=>all().find(p=>p.id===id);
const coords=(n,cols)=>`${n%cols*100/(cols-1)}% ${Math.floor(n/cols)*100/(cols-1)}%`;
const avatar=(id,size=40)=>`<span class="avatar" style="width:${size}px;height:${size}px;background-position:${coords(id,4)}"></span>`;
const photo=source=>{
 const n=source.pic??source;
 if(source.crop?.version>=11)return printPhoto(source);
 if(n===14)return cafePhoto(source.crop);
 return `<span class="visual" role="img" aria-label="${descriptions[n]}">${n===0?'<img src="assets/surf.webp" alt="">':`<span style="background-position:${n>9?coords(n-10,2):coords(n-1,3)};${n>9?'background-image:url(assets/day.webp);background-size:200% 200%':''}"></span>`}</span>`;
};
const badge=`<svg class="badge" width="16" height="16" viewBox="0 0 24 24" aria-label="인증 계정"><path fill="#5384ff" d="M12 0l3 2 3-.3 1.5 3 3 1.5L22 9l2 3-2 3 .5 3-3 1.5-1.5 3-3-.5-3 2-3-2-3 .5-1.5-3-3-1.5.5-3-2-3 2-3-.5-3 3-1.5L6 1.7l3 .3Z"/><path stroke="white" stroke-width="2.6" stroke-linecap="round" fill="none" d="m7.5 12 3 3 6-6"/></svg>`;
function account(id,sub,sz=41){
 return btn('user:'+id,avatar(id,sz)+`<span class="stack"><b>${names[id]}${id===1?badge:''}</b><small>${sub??'@'+handles[id]}</small></span>`,'account');
}
function follow(id){return btn('follow:'+id,has('following',id)?'팔로잉':'팔로우','follow '+(has('following',id)?'following':''),names[id]+' '+(has('following',id)?'팔로잉':'팔로우'))}
function people(ids,limit=20){
 const list=ids.filter(id=>!has('blocked',id)).slice(0,limit);
 return list.map(id=>`<div class="row buddy">${account(id)}${id?follow(id):''}</div>`).join('')||blank('표시할 계정이 없어요.');
}
const blank=text=>`<div class="blank">${text}</div>`;
const navPages=['home','find','pod','bell','save','history'];
const suggestions=()=>[8,9,10,11,12,13,14,15,1,2,3,4,5,6,7].filter(id=>!has('following',id)&&!has('blocked',id));
const distinct=list=>new Set(list.map(p=>p.who)).size;
function podPosts(id){
 const matches=live().filter(p=>p.pod===id);
 return distinct(matches)>=3?matches:[];
}
function discover(){
 const list=live().filter(p=>p.who&&!has('following',p.who));
 return heading('발견',ib('search','검색','search'))+
   section('오늘의 팟','pod',icon('pod',22))+(podList(podOrder().slice(0,3))||blank('아직 완성된 팟이 없어요.'))+
   section('새로운 시선','explore')+'<p class="rule">아직 팔로우하지 않은 사람들의 최신 사진</p>'+grid(list.slice(0,6))+
   section('추천 계정','people')+people(suggestions(),3);
}
function explore(){
 const filters=['전체',...pods].map((t,i)=>tab('topic:'+(i-1),t,topic===i-1)).join('');
 return heading('탐색',ib('search','검색','search'))+'<div class="topics">'+filters+'</div><p class="note">공개된 사진 · 최신순</p>'+grid(live().filter(p=>topic===-1||p.pod===topic));
}
const podOrder=()=>[0,1,2,3,4,5,6,7].filter(i=>podPosts(i).length).sort((a,b)=>distinct(podPosts(b))-distinct(podPosts(a))||live().indexOf(podPosts(a)[0])-live().indexOf(podPosts(b)[0]));
function podList(ids){
 return ids.map(i=>{
   const group=podPosts(i);
   if(!group.length)return '';
   const cover=group.find(p=>p.pic===[4,2,1,3,5,6,8,9][i])||group[0];
   return btn('group:'+i,`<span class="thumb">${photo(cover)}</span><span class="stack"><b>${pods[i]}</b><small>${distinct(group)}명 · ${group.length}장</small></span>${icon('go',16)}`,'podline');
 }).join('');
}
const section=(name,action,sign='')=>`<div class="row section"><h2>${name}${sign}</h2>${btn(action,action==='explore'?'사진 탐색':'모두 보기','link')}</div>`;
const tab=(action,title,on)=>btn(action,title,'tab'+(on?' active':''),'',`aria-pressed="${on}"`);
function reactions(p){
 const id=p.id;
 return `<div class="actions">${btn('heart:'+id,icon('heart',25)+(p.likes+Number(has('liked',id))),'react heart','좋아요',`aria-pressed="${has('liked',id)}"`)}
 ${btn('comments:'+id,icon('comment',19)+(state.comments[id]?.length||0),'react','댓글')}
 ${ib('share:'+id,'공유','send',20)}
 ${btn('bookmark:'+id,icon('save',25),'ib mark','저장',`aria-pressed="${has('saved',id)}"`)}</div>`;
}
function article(p){
 if(!p.pending)return drawerPost(p);
 const id=p.id;
 return `<article data-post="${id}"><header class="row">${account(p.who,p.pending?scheduledLabel(p):p.when,42)}
 ${p.who&&!has('following',p.who)?follow(p.who):''}${ib('options:'+id,'게시물 메뉴','more')}</header>
 <div class="frame ${p.pic===0?'lead':''}">${btn('zoom:'+id,photo(p),'photoBtn','사진 크게 보기')}</div>
 <p class="caption">${escape(p.caption)}</p>
 ${p.tags?`<small class="tags">${escape(p.tags)}</small>`:''}
 <div class="row pending">${btn('cancel:'+id,'게시 취소','danger')}${publishButtons(p)}</div></article>`;
}
function grid(list){
 return list.length?`<div class="grid">${list.map(p=>btn('detail:'+p.id,photo(p)+(p.pending?'<em>발행 대기</em>':''),'cell',descriptions[p.pic])).join('')}</div>`:blank('아직 사진이 없어요.');
}
const heading=(title,end='')=>`<div class="row heading">${ib('back','뒤로','back')}<h1>${title}</h1>${end}</div>`;
function content(){
 switch(page){
  case 'home':return home();
  case 'queue':return queuePage();
  case 'find':return discover();
  case 'explore':return explore();
  case 'pod':return heading('오늘의 팟')+podWindows(podOrder());
  case 'save':return heading('저장됨')+grid(live().filter(p=>has('saved',p.id)));
  case 'history':return heading('추억')+'<h2 class="sub">나의 Now</h2>'+grid(state.mine.filter(p=>!p.pending))+'<h2 class="sub">함께한 팟</h2>'+(podList([...new Set(state.mine.filter(p=>!p.pending&&p.pod!=null).map(p=>p.pod))])||blank('팟에 연결된 사진이 여기에 모여요.'));
  case 'user': {
   const mine=!person;
   return heading('프로필',mine&&way!=='drawer'?ib('more','프로필 메뉴','more'):'')+`<div class="profile">${avatar(person,80)}<div><h2>${names[person]}</h2><small>@${handles[person]}</small></div>${mine?btn('friends','팔로잉 '+state.following.length,'soft'):follow(person)}${!mine&&has('following',person)?btn('star:'+person,icon('star'),'ib fav','즐겨찾기 알림',`aria-pressed="${has('stars',person)}"`):''}</div>`+(mine?queueShortcut():'')+grid(live().filter(p=>p.who===person));
  }
  case 'bell':return heading('알림',ib('friends','알림 관리','tune'))+`<h2 class="sub">오늘</h2>`+(live().filter(p=>has('stars',p.who)).map(p=>btn('detail:'+p.id,avatar(p.who)+`<span class="stack"><b>${names[p.who]}님이 새 사진을 올렸어요.</b><small>${p.when}</small></span><span class="thumb">${photo(p)}</span>`,'alarm')).join('')||blank('즐겨찾기한 사람의 새 사진이 여기에 보여요.'))+btn('friends','즐겨찾기 관리','link');
 }
}
function render(){
 scheduleNext();
 topAndNav();
 main.innerHTML=content();
 centerChoice();
}
function move(next,id=0,push=true){
 closeSheet();
 if(push&&(page!==next||person!==id))historyStack.push([page,person,scrollY]);
 page=next;person=id;
 if(next==='bell'){state.read=true;save()}
 render();window.scrollTo(0,0);
}
function modal(title,html,cls=''){
 sheet.className=cls;
 sheet.innerHTML=`<div class="row modhead"><h2 id="modal-title">${title}</h2>${ib('close','닫기','close',21)}</div><div class="body">${html}</div>`;
 if(!sheet.open)sheet.showModal();
 sheet.scrollTop=0;
}
function closeSheet(){if(sheet.open)sheet.close()}
function detail(p){
 if(!p)return closeSheet();
 modal(p.pending?'발행 대기':'지금 이 순간',article(p),'detail');
}
function group(id,index=0){
 const list=podPosts(id);
 const selected=list[index];
 if(!selected)return closeSheet();
 const thumbnails=list.map((p,i)=>btn('pick:'+id+':'+i,photo(p),'mini',descriptions[p.pic],`aria-pressed="${i===index}"`)).join('');
 modal(pods[id],`<div class="panorama">${btn('detail:'+selected.id,photo(selected),'photoBtn','게시물 보기')}<div>${account(selected.who,selected.when,35)}<span>${index+1} / ${list.length}</span></div></div>
 <div class="row groupTop">${icon('pod',24)} 오늘 · ${distinct(list)}명이 담은 ${pods[id]}</div><div class="film">${thumbnails}</div>`,'wide');
}
function friends(){
 modal('팔로잉',`<p class="note">별을 누르면 새 사진 알림을 받아요.</p>`+state.following.map(i=>`<div class="row buddy">${account(i)}${btn('star:'+i,icon('star',22),'fav ib',names[i]+' 즐겨찾기',`aria-pressed="${has('stars',i)}"`)}${follow(i)}</div>`).join(''));
}
function comments(id){
 const items=(state.comments[id]||[]).filter(([i])=>!has('blocked',i));
 modal('댓글 '+items.length,`<div class="thread">${items.map(([i,t])=>`<div>${btn('user:'+i,avatar(i,34),'ib',names[i])}<span><b>${names[i]}</b><p>${escape(t)}</p></span></div>`).join('')||blank('첫 댓글을 남겨 보세요.')}</div>
 <form id="reply" data-id="${id}"><input name="text" placeholder="댓글 달기…" aria-label="댓글" maxlength="200" required><button class="link">게시</button></form>`);
 $('#reply input').focus();
}
function refreshReactions(p){
 document.querySelectorAll(`[data-post="${p.id}"] .actions`).forEach(el=>el.outerHTML=reactions(p));
}
function results(value){
 const str=value.toLowerCase().trim().replace(/^@/,'');
 const users=names.map((_,i)=>i).filter(i=>i&&!has('blocked',i)&&(names[i]+handles[i]).includes(str));
 const matches=str?live().filter(p=>[p.caption,p.tags,pods[p.pod]].join(' ').toLowerCase().includes(str)):[];
 const groups=podOrder().filter(i=>pods[i].includes(str));
 $('#results').innerHTML=(matches.length?'<h2 class="sub">사진</h2>'+grid(matches):'')+(groups.length?'<h2 class="sub">팟</h2>'+podList(groups):'')+(users.length?'<h2 class="sub">계정</h2>'+people(users):'')||blank('검색 결과가 없어요.');
}
function addPhoto(crop){
 const [pic,pod,caption,tags]=[[4,0,'바다 앞에 도착!','#여름바다 #파라솔'],[8,6,'딸기 듬뿍 🍓','#빙수'],[9,null,'오늘의 작은 선물','#튤립'],
   crop?.subject==='cake'?[14,6,'오늘은 딸기 케이크 한 조각 🍓','#딸기케이크 #디저트']:[14,2,'창가에서 마신 라테 ☕','#라테 #카페']][camera];
 const p={id:101+state.seq++,who:0,pic,pod,caption,tags,crop,when:'방금 전',likes:0,pending:true};
 p.releaseAt=state.timing==='manual'?null:Date.now()+state.timing*60_000;
 state.mine.unshift(p);
 if(state.timing===0)releasePhoto(p);
 save();feed='following';filmId=null;
 if(p.pending)move('queue');
 else {move('home');notify('발행했어요.')}
}
function removePost(id){
 state.mine=state.mine.filter(p=>p.id!==id);
 for(const key of ['liked','saved'])state[key]=state[key].filter(i=>i!==id);
 delete state.comments[id];save();closeSheet();render();
}
function action(command){
 const [a,b]=command.split(':'), id=Number(b), p=post(id);
 if(navPages.includes(a))return move(a);
 switch(a){
 case 'back':{const [dest,uid,y]=historyStack.pop()||['home',0,0];move(dest,uid,false);window.scrollTo(0,y);break}
 case 'user':move('user',id);break;
 case 'following':case 'recommend':feed=a;filmId=null;move('home');break;
 case 'close':closeSheet();break;
 case 'design':case 'source':case 'pair':case 'other':case 'still':case 'step':
   changeWay(a,id);break;
 case 'sort':modal('피드 정렬',['latest','star'].map((mode,i)=>btn('order:'+mode,(i?'즐겨찾기 먼저':'최신순')+(state.sort===mode?icon('check',19):''),'option')).join(''));break;
 case 'order':state.sort=b;filmId=null;save();move('home');break;
 case 'explore':topic=-1;move('explore');break;
 case 'topic':topic=id;render();document.querySelector('.topics .active').scrollIntoView({block:'nearest',inline:'center'});break;
 case 'camera':openCamera();break;
 
 case 'test':modal('촬영 미리보기',btn('denied','카메라 권한 거절','option')+btn('failed','저장 실패','option')+btn('camera','촬영으로','option'));break;
 case 'denied':modal('카메라 권한이 필요해요',btn('camera','카메라 허용','option'));break;
 case 'failed':modal('사진을 저장하지 못했어요',btn('take','다시 시도','option'));break;
 case 'take':addPhoto();break;
 case 'queue':move('queue');break;
 case 'timing':timingSheet();break;
 case 'pause':case 'publish':managePhoto(p,a==='pause');break;
 case 'cancel':if(p?.pending){removePost(id);notify('게시를 취소했어요.')}break;
 case 'delete':modal('사진을 삭제할까요?',btn('remove:'+id,'사진 삭제','option danger')+btn('close','돌아가기','option'));break;
 case 'remove':removePost(id);notify('사진을 삭제했어요.');break;
 case 'edit':modal('사진 편집',`<form id="edit" data-id="${id}"><label>한 줄 기록<input name="caption" maxlength="80" required value="${escape(p.caption)}"></label><label>해시태그<input name="tags" maxlength="80" value="${escape(p.tags)}"></label><button class="primary">저장하기</button></form>`);break;
 case 'detail':detail(p);break;
 case 'zoom':modal(names[p.who]+'의 Now',photo(p)+(p.who===0&&p.crop?.version>=11?'<p class="shotData">'+escape(shotLabel(p.crop))+'</p>':''),'zoom');break;
 case 'group':group(id);break;
 case 'pick':group(id,Number(command.split(':')[2]));break;
 case 'search':modal('검색','<input id="query" type="search" placeholder="사진, 사람, 팟 검색" aria-label="사진, 사람, 팟 검색"><div id="results"></div>');$('#query').focus();results('');break;
 case 'heart':case 'bookmark':toggle(a==='heart'?'liked':'saved',id);refreshReactions(p);
   if(page==='save')render();
   break;
 case 'share':{
   const url=location.href.split('#')[0]+'#now-'+id;
   modal('게시물 공유',`<input id="shareurl" value="${escape(url)}" readonly aria-label="링크">`+btn('copy','링크 복사','option'));break;
 }
 case 'copy':{
   const input=$('#shareurl'); input.select();
   navigator.clipboard?.writeText(input.value).then(()=>{closeSheet();notify('링크를 복사했어요.')}).catch(()=>{input.select()});break;
 }
 case 'comments':comments(id);break;
 case 'icons':location.href='icons.html';break;
 case 'more':modal('내 메뉴',btn('user:0','내 프로필','option')+
  btn('queue','발행 대기'+(queue().length?'<small>'+queue().length+'장</small>':''),'option')+
  btn('timing','발행 설정<small>'+timingLabel()+'</small>','option')+btn('friends','팔로잉 · 즐겨찾기','option')+btn('save','저장됨','option')+btn('history','추억','option')+btn('blocked','차단한 계정','option')+(isTrial?'':btn('design','화면 디자인<small>'+labels[way]+'</small>','option')+btn('icons','앱 아이콘','option'))+btn('help','미리보기 안내','option'));break;
 case 'help':modal('미리보기 안내','<p>샘플 사진을 사용해요. 촬영, 게시, 신고와 알림은 이 브라우저에서만 작동해요. 내 프로필에서 발행 대기와 발행 설정을 확인하세요.</p>'+btn('reset','미리보기 초기화','option danger'));break;
 case 'reset':modal('이 브라우저의 목업 기록을 지울까요?',btn('clear','초기화','option danger'));break;
 case 'clear':if(scene)return location.reload();try{localStorage.removeItem(key)}catch{}location.replace(location.href.split('#')[0]);location.reload();break;
 case 'options':modal('게시물 메뉴',p.who?btn('user:'+p.who,'프로필 보기','option')+btn('report:'+id,'신고하기','option danger')+btn('block:'+p.who,names[p.who]+'님 차단','option danger'):btn('edit:'+id,'사진 편집','option')+btn((p.pending?'cancel:':'delete:')+id,p.pending?'게시 취소':'삭제하기','option danger'));break;
 case 'report':modal('신고 사유',['개인정보 노출','스팸','부적절한 사진'].map(t=>btn('reportNow:'+id,t,'option')).join(''));break;
 case 'reportNow':toggle('reported',id);closeSheet();render();notify('이 브라우저에서 게시물을 숨겼어요.');break;
 case 'block':modal(names[id]+'님을 차단할까요?',btn('blockNow:'+id,'차단하기','option danger'));break;
 case 'blockNow':historyStack=[];toggle('blocked',id);if(has('following',id))toggle('following',id);if(has('stars',id))toggle('stars',id);move('home',0,false);break;
 case 'blocked':modal('차단한 계정',state.blocked.map(i=>btn('unblock:'+i,names[i]+' 차단 해제','option')).join('')||blank('차단한 계정이 없어요.'));break;
 case 'unblock':toggle('blocked',id);closeSheet();render();break;
 case 'people':modal('추천 계정',people(suggestions()));break;
 case 'friends':friends();break;
 case 'star':toggle('stars',id);render();if(sheet.open)friends();break;
 case 'follow':
   toggle('following',id);if(!has('following',id)&&has('stars',id))toggle('stars',id);
   render();
   if(sheet.open){
    if($('#query'))results($('#query').value);
    else if($('#modal-title').textContent==='팔로잉')friends();
    else document.querySelectorAll(`#sheet [data-do="follow:${id}"]`).forEach(el=>el.outerHTML=follow(id));
   }
   notify(has('following',id)?names[id]+'님을 팔로우해요.':'팔로우를 취소했어요.');break;
 }
}
document.addEventListener('click',e=>{
 const target=e.target.closest('[data-do]');
 if(target)action(target.dataset.do);
 else if(e.target===sheet&& !e.target.closest('button')){
  const r=sheet.getBoundingClientRect();
  if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)closeSheet();
 }
});
sheet.addEventListener('input',e=>{if(e.target.id==='query')results(e.target.value)});
sheet.addEventListener('submit',e=>{
 e.preventDefault();
 const form=e.target,id=+form.dataset.id,p=post(id);
 if(!p)return;
 if(form.id==='reply'){
   const input=form.elements.text;
   if(!input.value.trim())return;
   (state.comments[id]??=[]).push([0,input.value.trim()]);save();refreshReactions(p);comments(id);
   const list=$('.thread');list.scrollTop=list.scrollHeight;
 }else if(form.id==='edit'){
   p.caption=form.elements.caption.value.trim();p.tags=form.elements.tags.value.trim();save();render();detail(p);
 }
});
function openLink(){
 const match=location.hash.match(/^#now-(\d+)$/);
 if(match){const p=post(+match[1]);if(p&&!p.pending)detail(p);else notify('열 수 없는 게시물이에요.')}
}
window.addEventListener('hashchange',openLink);

