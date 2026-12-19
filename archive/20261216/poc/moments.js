'use strict';
const $=s=>document.querySelector(s);
const surf=$('#surf'),orbit=$('#orbit'),canvas=$('#view');
const reduce=matchMedia('(prefers-reduced-motion: reduce)');
let field=false,render3D,loading,auto=false,frame,lastTime,start,x=0,y=0,phase=0;
const limit=n=>Math.min(1,Math.max(-1,n));
async function ballpark(){
 const gl=canvas.getContext('webgl',{antialias:true,alpha:false,preserveDrawingBuffer:true});
 if(!gl)throw Error('WebGL unavailable');
 const photo=new Image();
 photo.src='assets/moments/ballpark.png';
 const [buffer]=await Promise.all([fetch('assets/moments/ballpark.depth').then(r=>r.arrayBuffer()),photo.decode()]);
 const depth=new Uint8Array(buffer);
 if(depth.length!==259*259||photo.width!==1162)throw Error('Missing geometry');
 const program=gl.createProgram();
 function compile(type,src){
  const shader=gl.createShader(type);
  gl.shaderSource(shader,src);gl.compileShader(shader);
  if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader));
  gl.attachShader(program,shader);
 }
 // Unproject relative depth into camera space. Only the photograph within the supplied screenshot is textured.
 compile(gl.VERTEX_SHADER,`
 attribute vec3 point;
 uniform vec3 eye;
 varying vec2 uv;
 void main(){
   uv=(vec2(23.5,127.5)+point.xy*vec2(1115.,1082.))/vec2(1162.,1226.);
   float z=1./(.11+point.z);
   vec2 pos=(point.xy-.5)*z-eye.xy*(1.-.33*z);
   float d=z-eye.z;
   gl_Position=vec4(pos*vec2(2.22,-2.16),d-.7,d);
 }`);
 compile(gl.FRAGMENT_SHADER,`
 precision highp float;
 uniform sampler2D photo;
 varying vec2 uv;
 void main(){gl_FragColor=texture2D(photo,uv);}
 `);
 gl.linkProgram(program);
 if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error('WebGL program');
 gl.useProgram(program);
 const size=259,vertices=new Float32Array((size-1)*size*6);
 let k=0;
 for(let row=0;row<size-1;row++)for(let col=0;col<size;col++)for(let j=0;j<2;j++){
   vertices[k++]=col/(size-1);vertices[k++]=(row+j)/(size-1);vertices[k++]=depth[(row+j)*size+col]/255;
 }
 gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
 gl.bufferData(gl.ARRAY_BUFFER,vertices,gl.STATIC_DRAW);
 const attr=gl.getAttribLocation(program,'point');
 gl.enableVertexAttribArray(attr);gl.vertexAttribPointer(attr,3,gl.FLOAT,false,0,0);
 gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
 for(const pname of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,pname,gl.CLAMP_TO_EDGE);
 gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
 gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,photo);
 gl.enable(gl.DEPTH_TEST);gl.viewport(0,0,canvas.width,canvas.height);
 const eye=gl.getUniformLocation(program,'eye');
 return (x,y,z=0)=>{
   gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
   gl.uniform3f(eye,.021*x,.014*y,z);
   for(let row=0;row<size-1;row++)gl.drawArrays(gl.TRIANGLE_STRIP,row*size*2,size*2);
 };
}
const scrub=$('#scrub input');
function progress(){
 const active=field?orbit:surf;
 const length=field?6:5;
 scrub.max=length;scrub.value=active.currentTime;
 $('#scrub span').textContent='0:0'+Math.floor(active.currentTime);
 $('#scrub span:last-child').textContent='0:0'+length;
}
for(const v of [surf,orbit])v.ontimeupdate=progress;
scrub.oninput=()=>{(field?orbit:surf).currentTime=Number(scrub.value)};
function update(){
 const active=field?orbit:surf;
 const spatial=field&&!!render3D;
 $('#scrub').hidden=spatial;progress();
 $('#toggle').textContent=spatial?auto?'멈추기':'자동 이동':active.paused?'재생':'일시정지';
 $('#sound').textContent=surf.muted?'소리 켜기':'소리 끄기';
 $('#sound').hidden=field;$('#reset').hidden=!spatial;
}
function animate(t){
 if(!field||!auto||document.hidden)return;
 if(lastTime)phase+=Math.min(60,t-lastTime)*Math.PI/3000;
 lastTime=t;x=Math.sin(phase);y=.6*Math.sin(2*phase);
 render3D(x,y,.028*(1-Math.cos(phase)));
 frame=requestAnimationFrame(animate);
}
function move(on){
 cancelAnimationFrame(frame);auto=on;lastTime=null;
 if(on)frame=requestAnimationFrame(animate);
 update();
}
function play(video){video.play().catch(update)}
async function show(){
 field=location.hash==='#park';
 start=null;move(false);surf.pause();orbit.pause();surf.muted=true;
 surf.hidden=field;orbit.hidden=!field;canvas.hidden=true;
 $('#park').setAttribute('aria-pressed',field);
 $('#sea').setAttribute('aria-pressed',!field);
 $('h1').textContent=field?'오늘은 꼭 이기자':'바다 보러 훌쩍 떠난 하루';
 $('.download').href=field?orbit.src:surf.src;
 $('small').textContent=field?'6초 · 깊이 추정':'5초 · 합성 영상과 소리';
 $('#hint').textContent=field?'관중석에서 바라본 풍경을 불러오고 있어요.':'소리를 켜고 밀려오는 파도를 들어보세요.';
 if(!field){if(!reduce.matches)play(surf);update();return}
 update();
 try{
  loading??=ballpark();
  render3D=await loading;
  if(!field)return;
  orbit.pause();orbit.hidden=true;canvas.hidden=false;
  $('#hint').textContent='사진을 드래그하거나 방향키로 시점을 옮겨 보세요.';
  x=y=phase=0;render3D(x,y);move(!reduce.matches);
 }catch{
  if(!field)return;
  render3D=null;canvas.hidden=true;orbit.hidden=false;
  $('#hint').textContent='이 브라우저에서는 시점이 움직이는 영상으로 보여 드려요.';
  if(!reduce.matches)play(orbit);update();
 }
}
function manual(dx,dy){move(false);x=limit(dx);y=limit(dy);render3D(x,y)}
canvas.onpointerdown=e=>{
 if(!e.isPrimary)return;
 move(false);canvas.setPointerCapture(e.pointerId);
 start={id:e.pointerId,x,y,px:e.clientX,py:e.clientY};
};
canvas.onpointermove=e=>{
 if(start?.id===e.pointerId)manual(start.x-(e.clientX-start.px)*3/canvas.clientWidth,start.y-(e.clientY-start.py)*3/canvas.clientHeight);
};
canvas.onlostpointercapture=()=>{start=null};
canvas.onkeydown=e=>{
 const dir={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key];
 if(dir){e.preventDefault();manual(x+dir[0]*.25,y+dir[1]*.25)}
};
$('#sea').onclick=()=>location.replace('#sea');
$('#park').onclick=()=>location.replace('#park');
$('#reset').onclick=()=>{phase=0;manual(0,0)};
$('#toggle').onclick=()=>{
 if(field&&render3D)return move(!auto);
 const active=field?orbit:surf;
 if(active.paused)play(active);else active.pause();
};
$('#sound').onclick=()=>{
 surf.muted=!surf.muted;
 if(!surf.muted&&surf.paused)play(surf);
 update();
};
for(const v of [surf,orbit]){v.onplay=update;v.onpause=update;v.onerror=()=>{if(!v.hidden)$('#hint').textContent='영상을 불러올 수 없어요. MP4 저장을 이용해 주세요.'}}
if(window!==parent){
 $('#quit').textContent='닫기 ×';
 $('#quit').onclick=$('.logo').onclick=e=>{e.preventDefault();parent.postMessage('close-moments',location.origin)};
 document.addEventListener('keydown',e=>{if(e.key==='Escape')$('#quit').click()});
}
document.addEventListener('visibilitychange',()=>{if(document.hidden){move(false);surf.pause();orbit.pause()}});
window.onhashchange=show;
show();
