'use strict';
const designs=[["화이트","10번과 같은 흰 바탕 위에 두 고리를 얹었어요. 배경화면이 달라져도 보라와 민트가 선명하게 구분돼요.","기본 두께 14 · 05와 비교",["violet","mint","white"]],
["오리지널","처음 디자인한 겹고리예요. 보라색을 바탕에 가득 채우고 흰색과 민트로 두 사람의 순간을 이었어요.","기본 두께 14 · 최초 버전",["violet","white","mint"]],
["투명","두 고리 안팎으로 배경이 그대로 비쳐요. 사진 위에 얹는 로고와 앱 상단에서 비교해 보세요.","기본 두께 14 · 배경 없음",["violet","mint"]],
["교차","한쪽은 보라에서 민트로, 다른 쪽은 민트에서 보라로 흘러요. 두 사람의 시선이 만나는 자리에 흰빛을 놓았어요.","흰 바탕 · 서로 반대 방향으로 흐르는 세 색",["violet","mint","white"]],
["굵은 선","01번의 선을 두껍게 채웠어요. 작은 화면에서도 두 고리가 하나로 맞물리는 모양이 또렷해요.","굵은 두께 18 · 01보다 29% 굵게",["violet","mint","white"]],
["물결","두 고리의 색이 서로 다른 각도로 흐르며 흰빛을 만들어요. 각자 보낸 하루가 한 장면에서 겹치는 모습이에요.","연보라 바탕 · 엇갈리는 두 그라데이션",["violet","mint","white"]],
["잔광","한쪽의 흰빛이 민트를 지나 보라로, 다른 쪽은 반대 방향으로 이어져요. 멀리서도 서로의 빛을 주고받는 모습이에요.","보라 바탕 · 두꺼운 고리와 넓은 흰빛",["white","mint","violet"]],
["오로라","깊게 엮인 두 고리에 보라와 민트, 흰빛이 번갈아 돌아요. 늦은 밤에도 같은 시간을 보내는 사람들을 담았어요.","짙은 남색 바탕 · 반복되는 세 색",["violet","mint","white","ink"]],
["지금","nowgether의 첫 글자를 앞으로 기울이고 라임색 점을 찍었어요. 방금 올라온 새 사진을 뜻해요.","기존 09 · 글자 중심",["purple9","white","lime"]],
["이어짐","한 줄의 리본이 두 번 감겨 다시 만나요. 오늘의 사진이 훗날 함께 보는 추억으로 이어지는 모습이에요.","기존 10 · 리본 형태",["blue","purple10","pink","white"]]];
const swatches={
 "violet": [
  "보라",
  "#6237FF",
  "서로 다른 일상을 잇는 연결"
 ],
 "mint": [
  "민트",
  "#43F6D6",
  "방금 찍은 한 장의 생생함"
 ],
 "white": [
  "흰색",
  "#FFFFFF",
  "서로의 순간을 담는 열린 공간"
 ],
 "purple9": [
  "보라",
  "#5230FF",
  "서로 다른 일상을 잇는 연결"
 ],
 "lime": [
  "라임",
  "#D7FF52",
  "새 사진이 도착했다는 신호"
 ],
 "blue": [
  "파랑",
  "#2C9DFF",
  "시간이 흘러도 남는 기록"
 ],
 "purple10": [
  "보라",
  "#4D34FF",
  "오늘과 추억을 잇는 연결"
 ],
 "pink": [
  "분홍",
  "#FF64A0",
  "함께한 순간의 다정함"
 ],
 "ink": [
  "남색",
  "#0D0E24",
  "서로의 빛을 드러내는 밤하늘"
 ]
};
const find = s => document.querySelector(s);
const number = i => String(i+1).padStart(2,'0');
const read = () => {
  const saved=iconSelection.read();
  return designs.findIndex((_,i)=>number(i)===saved);
};
let saved = read(), choice = Math.max(saved,0);
find('#choices').innerHTML = designs.map(([name],i)=>`<label><input type="radio" name="design" value="${i}" aria-label="${number(i)} ${name}"><span class="tile"><img src="${iconSelection.src(number(i))}" alt=""><span class="label"><small>${number(i)}</small><strong>${name}</strong></span></span></label>`).join('');
function show(){
  const [name,meaning,fit,colors]=designs[choice], id=number(choice);
  find(`input[value="${choice}"]`).checked=true;
  find('#home').src=find('#mini').src=find('#svg').href=iconSelection.src(id);
  find('#png').href=iconSelection.src(id,'png');
  for(const ext of ['svg','png'])find('#'+ext).download=`nowgether-${id}.${ext}`;
  find('h2').innerHTML=`<small>${id}</small> ${name}`;
  find('#meaning').textContent=meaning;
  find('#fit').textContent=fit;
  find('#palette').innerHTML=colors.map(key=>{
    const [label,hex,message]=swatches[key];
    return `<li><i style="background:${hex}"></i><b>${label}</b><code>${hex}</code><span>${message}</span></li>`;
  }).join('');
  find('#apply').disabled=choice===saved;
  find('#apply').textContent=choice===saved?'✓ 적용 중':'이 아이콘 적용';
  find('#current').textContent='이 브라우저의 앱 목업  ·  '+(saved<0?'기본 로고':number(saved)+' '+designs[saved][0]);
  find('#reset').hidden=saved<0;
}
let timer;
function notify(message){
  find('#status').textContent=message;
  clearTimeout(timer);
  timer=setTimeout(()=>find('#status').textContent='',2800);
}
function apply(i){
  try {
    iconSelection.write(i<0?null:number(i));
  } catch {notify('브라우저 저장이 차단되어 적용할 수 없어요.');return;}
  saved=i;
  show();
  notify(i<0?'기본 로고로 돌아왔어요.':'앱 로고와 탭 아이콘에 적용했어요.');
}
find('#choices').onchange=e=>{choice=Number(e.target.value);show();};
find('#apply').onclick=()=>apply(choice);
find('#reset').onclick=()=>apply(-1);
find('#dark').onclick=e=>e.currentTarget.setAttribute('aria-pressed',find('.wall').classList.toggle('night'));
for(const type of ['pageshow','storage'])window.addEventListener(type,()=>{saved=read();show();});
show();
