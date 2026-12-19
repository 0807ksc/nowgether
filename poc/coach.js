'use strict';
// Landmarks are hand-annotated only for the café sample. On other images, tap to choose an anchor.
const cafeSubjects={
 latte:{name:'라테',x:.608,y:.548,target:2/3},
 cake:{name:'케이크',x:.331,y:.418,target:1/3}
};
function pickedSubject(frame){
 const distance=s=>Math.hypot(frame.focusX-s.x,frame.focusY-s.y);
 return distance(cafeSubjects.cake)<distance(cafeSubjects.latte)?'cake':'latte';
}
function composition(frame,rect,cafe){
 if(!cafe&&!frame.touched)return {text:'눈길이 가는 곳을 톡 눌러보세요.'};
 const anchor=cafe?cafeSubjects[pickedSubject(frame)]:{x:frame.focusX,y:frame.focusY,name:'피사체',target:frame.focusX<.5?1/3:2/3};
 const x=(anchor.x-rect.left)/rect.w,y=(anchor.y-rect.top)/rect.h;
 const destX=limitPhoto(anchor.x+(.5-anchor.target)*rect.w,rect.w/2,1-rect.w/2);
 const destY=limitPhoto(anchor.y+(.5-anchor.target)*rect.h,rect.h/2,1-rect.h/2);
 const tx=(anchor.x-destX)/rect.w+.5,ty=(anchor.y-destY)/rect.h+.5;
 const dx=tx-x,dy=ty-y,ready=Math.hypot(dx,dy)<.046;
 const direction=[Math.abs(dx)>.035?(dx>0?'오른쪽':'왼쪽'):'',Math.abs(dy)>.035?(dy>0?'아래':'위'):''].filter(Boolean).join(' ');
 const out=x<0||x>1||y<0||y>1;
 const text=out?'두 손가락을 모아 피사체를 다시 찾아보세요.':
  !ready?anchor.name+'를 '+direction+' 원에 맞춰보세요.':
  Math.abs(tx-anchor.target)>.05||Math.abs(ty-anchor.target)>.05?'두 손가락을 벌려 구도를 좁혀보세요.':
  '여백이 생겼어요. 다음은 감도를 볼까요?';
 return {x,y,tx,ty,destX,destY,ready,out,text};
}
const lessons=[null,'iso','ev','depth','shutter','finish'];
// Describe existing priority behavior without another mode selector.
function priorityLabel(locks){
 const a=locks.depth!=null,s=locks.shutter!=null;
 if(a&&s)return locks.iso==null?'M · 자동 ISO':'M · 수동';
 if(a)return 'A · 조리개 우선';
 if(s)return 'S · 셔터 우선';
 return '';
}
function photoHint(key,v,locks,guide){
 const manual=locks[key]!=null;
 if(key==='finish')return '원본과 비교하고 마음에 들 때 찍어보세요.';
 if(!key)return guide.text;
 if(key==='depth')return !manual?'눈금을 오른쪽으로 밀어 ƒ1.8을 맞춰보세요.':v.depth<=3.5?'초점을 옮겨 배경 흐림을 비교해 보세요.':'ƒ값이 클수록 배경까지 또렷해져요.';
 if(key==='ev'&&['iso','depth','shutter'].every(k=>locks[k]!=null))return '밝기 목표만 바뀌어요. 셔터를 자동으로 풀어보세요.';
 if(Math.abs(v.delta)>.35)return v.delta>0?'빛이 넘쳐요. 셔터를 더 빠르게 해보세요.':'빛이 부족해요. ISO를 높여보세요.';
 if(key==='iso'&&locks.shutter!=null&&!manual)return 'ISO를 낮추고 그림자의 입자를 살펴보세요.';
 if(key==='iso')return !manual?'ISO를 올려 셔터가 어떻게 바뀌는지 보세요.':v.iso>=800?'그림자의 입자가 보여요. ISO를 낮춰보세요.':locks.shutter==null?'자동 셔터가 밝기를 맞추고 있어요.':'ISO가 낮으면 어두운 곳의 입자가 줄어요.';
 if(key==='ev')return !manual?'밝기를 +0.3 EV로 올려 그늘을 살펴보세요.':v.ev>0?'밝은 곳에 무늬가 남아 있나요?':'빛을 낮추면 밝은 곳의 무늬가 살아나요.';
 return !manual?'눈금을 밀어 1/30초에서 흔들림을 보세요.':v.shutter<60?'흔들릴 수 있어요. 1/250초로 올려보세요.':'짧은 노출은 움직임을 선명하게 잡아요.';
}

