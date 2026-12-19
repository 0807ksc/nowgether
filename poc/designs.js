'use strict';
const tips=[
  '보라색 손잡이를 당겨 팟을 펼쳐요. 가운데 카메라에서 구도 코칭을 켜고 자동 설정을 하나씩 바꿔보세요.',
  '같은 팟의 사진 두 장을 나란히 봐요. ‘다른 시선’을 눌러 오른쪽 사진만 바꿔 보세요.',
  '공개된 시간대로 사진을 묶었어요. 모자이크에서 눈길이 가는 장면을 골라 보세요.',
  '한 장에 집중하고 옆으로 넘겨요. 아래 필름에서 보고 싶은 순간으로 바로 이동하세요.'
];
const $=selector=>document.querySelector(selector);
const variants=layoutChoice.ids;
const letters=['V4','A','B','C'];
const nameOf=id=>layoutChoice.names[variants.indexOf(id)];
let selected=variants.includes(location.hash.slice(1))?location.hash.slice(1):layoutChoice.read()||'drawer';
$('nav').innerHTML=variants.map((id,i)=>`<button data-select="${id}"><b>${letters[i]}</b> ${nameOf(id)}</button>`).join('');
$('#variants').innerHTML=variants.map((id,i)=>`<section data-id="${id}">
  <div class="toolbar"><h2><b>${letters[i]}</b>${nameOf(id)}</h2>
   <button data-apply="${id}"></button>
  </div>
  <p>${tips[i]}</p>
  <iframe src="index.html?v=14.2&amp;scene=preview&amp;view=${id}" allow="camera 'none'" title="${nameOf(id)} 미리보기"></iframe>
 </section>`).join('');
function update(){
 const saved=layoutChoice.read();
 const active=variants.includes(location.hash.slice(1))?location.hash.slice(1):selected;
 for(const id of variants){
   const button=$(`[data-apply="${id}"]`);
   button.setAttribute('aria-label',nameOf(id)+(saved===id?' 적용 중':' 디자인 적용'));
   button.textContent=saved===id?'✓ 적용 중':'이 디자인 적용';
   button.disabled=saved===id;
   $(`[data-id="${id}"]`).classList.toggle('active',id===active);
   $(`[data-select="${id}"]`).setAttribute('aria-pressed',String(id===active));
 }
}
let timeout;
function message(content){
 const box=$('[role=status]');
 box.textContent=content;clearTimeout(timeout);
 timeout=setTimeout(()=>box.textContent='',2400);
}
function choose(id){
 selected=id;
 history.replaceState(null,'','#'+id);
 update();
}
document.addEventListener('click',e=>{
 const target=e.target.closest('button');
 if(!target)return;
 if(target.dataset.select)choose(target.dataset.select);
 if(target.dataset.apply){
   const id=target.dataset.apply;
   try{localStorage.setItem(layoutChoice.key,id)}
   catch{message('브라우저에서 저장을 허용해 주세요.');return}
   choose(id);
   message('‘'+nameOf(id)+'’ 디자인을 앱에 적용했어요.');
 }
});
for(const type of ['storage','pageshow','hashchange'])window.addEventListener(type,update);
update();
