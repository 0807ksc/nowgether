'use strict';
// Each unlocked control follows the current meter reading. Shutter is stored as 1/n.
const photoControls={
 iso:{name:'ISO',values:[64,80,100,125,160,200,250,320,400,500,640,800,1000,1250,1600,2000,2500,3200,4000,5000,6400,8000,10000,12800,16000,20000,25600],format:String,ends:['고운 입자','높은 감도']},
 ev:{name:'밝기',values:Array.from({length:41},(_,i)=>(i-20)/10),format:v=>(v>0?'+':'')+v.toFixed(1),ends:['−2 EV','+2 EV']},
 depth:{name:'조리개',values:[1.8,2,2.2,2.5,2.8,3.2,3.5,4,4.5,5,5.6,6.3,7.1,8,9,10,11,13,16],format:v=>'ƒ'+v.toFixed(1),ends:['얕은 심도','깊은 심도']},
 shutter:{name:'셔터',values:[4,5,6,8,10,13,15,20,25,30,40,50,60,80,100,125,160,200,250,320,400,500,640,800,1000,1250,1600,2000,2500,3200,4000,5000,6400,8000],format:v=>'1/'+v,ends:['1/4초 · 느리게','1/8000초 · 빠르게']}
};
// Reference light levels (EV100) from tools/exposure-report.cjs. These are scene assignments,
// not measurements of illuminance or the EXIF of the supplied demo assets.
const sceneProfiles={
 8:{level:8.904,depth:2.8,shutter:125,near:550,far:1500},
 14:{level:10.018,depth:4,shutter:125,near:750,far:3500},
 9:{level:11.581,depth:2.8,shutter:250,near:650,far:2100},
 4:{level:13.032,depth:8,shutter:125,near:5500,far:100000}
};
const lightValue=({iso,depth,shutter})=>Math.log2(100*depth*depth*shutter/iso);
function exposureBase(p){
 // Protect the artistic aperture, then look for a usable shutter without unnecessary gain.
 let best,score=Infinity;
 for(const shutter of photoControls.shutter.values)for(const iso of photoControls.iso.values){
  const option={depth:p.depth,shutter,iso},error=lightValue(option)-p.level;
  const cost=60*error**2+Math.log2(shutter/p.shutter)**2+.1*Math.log2(iso/64)**2;
  if(cost<score){best=option;score=cost}
 }
 return {...best,ev:0,level:p.level};
}
const sceneBases=Object.fromEntries(Object.entries(sceneProfiles).map(([id,p])=>[id,exposureBase(p)]));
const photoDefaults=sceneBases[14];

const stopValue=v=>Math.log2(v.iso/v.shutter/(v.depth*v.depth));
function solvePhoto(base,light,locks){
 const reference=base.level==null?stopValue(base):Math.log2(100)-base.level;
 const target=reference+light+(locks.ev??0);
 let best=Infinity,choice;
 const options=k=>locks[k]!=null?[locks[k]]:photoControls[k].values;
 const times=options('shutter'),apertures=options('depth');
 for(const iso of options('iso'))for(const depth of apertures){
  const di=Math.log2(iso/base.iso),da=Math.log2(depth/base.depth);
  const priority=di*di+da*da*7;
  if(priority>=best)continue;
  for(const shutter of times){
   const delta=Math.log2(iso/shutter/(depth*depth))-target;
   const ds=Math.log2(shutter/base.shutter);
   const score=priority+.18*ds*ds+Math.max(0,Math.log2(60/shutter))**2*5+Math.max(0,Math.abs(delta)-.13)**2*160;
   if(score<best){best=score;choice={iso,depth,shutter,ev:locks.ev??0,delta,stops:delta+target-reference}}
  }
 }
 return choice;
}
// Sample only the unprocessed viewfinder, never the overlaid guides or preview filters.
let meterContext;
function meterPhoto(src,id,rect,flip){
 const ctx=meterContext??=surface(24,24),b=sourceBounds(src,id);
 const left=flip?1-rect.left-rect.w:rect.left;
 ctx.drawImage(src,b.x+b.w*left,b.y+b.h*rect.top,b.w*rect.w,b.h*rect.h,0,0,24,24);
 const d=ctx.getImageData(0,0,24,24).data;
 let sum=0;
 for(let i=0;i<d.length;i+=4)sum+=.21*d[i]+.72*d[i+1]+.07*d[i+2];
 return limitPhoto(Math.round(Math.log2(132/Math.max(12,sum/576))*10)/10,-1,2);
}

const samplePics=[4,8,9,14],cafeIndex=3;
const limitPhoto=(n,lo,hi)=>Math.max(lo,Math.min(n,hi));
const newFrame=()=>({zoom:1,x:.5,y:.5,focusX:.5,focusY:.5,touched:false});
function frameRect(frame,ratio,sourceRatio){
 const w=Math.min(1,ratio/sourceRatio)/frame.zoom,h=w*sourceRatio/ratio;
 const left=limitPhoto(frame.x-w/2,0,1-w),top=limitPhoto(frame.y-h/2,0,1-h);
 return {left,top,w,h};
}
function placeFrame(frame,rect,x,y){
 frame.x=limitPhoto(x,rect.w/2,1-rect.w/2);
 frame.y=limitPhoto(y,rect.h/2,1-rect.h/2);
}
function pinchFrame(frame,start,point,distance,ratio,sourceRatio){
 frame.zoom=limitPhoto(start.zoom*distance/start.distance,1,5);
 const box=frameRect(frame,ratio,sourceRatio);
 placeFrame(frame,box,start.x+(.5-point.x)*box.w,start.y+(.5-point.y)*box.h);
}
function frameSettings(frame,values,ratio,sourceRatio){
 const rect=frameRect(frame,ratio,sourceRatio);
 const fx=(frame.focusX-rect.left)/rect.w,fy=(frame.focusY-rect.top)/rect.h;
 const visible=fx>=0&&fx<=1&&fy>=0&&fy<=1;
 return {version:13,...rect,...values,fx:visible?fx:.5,fy:visible?fy:.5,aspect:ratio,zoom:frame.zoom};
}
function exposureModel({iso,ev,depth,shutter,stops:metered}){
 // Legacy photos use the radial blur coefficient. New frames use paintDepth().
 const stops=metered??(ev+.65*Math.log2(iso/100));
 return {motion:shutter?Math.max(0,Math.log2(60/shutter)):0,gain:2**(1.85*Math.tanh(stops/2.9)),noise:Math.max(0,Math.log2(iso/100))*5.2,
  blur:Math.max(0,Math.log2(16/depth)/Math.log2(16/1.4))};
}
const sampleCache=new Map();
function photoSource(id){
 const path=id===14?'assets/cafe.png':'assets/now.webp';
 if(!sampleCache.has(path)){
  const image=new Image();image.src=path;
  sampleCache.set(path,image.decode().then(()=>image));
 }
 return sampleCache.get(path);
}
function sourceBounds(src,id){
 const w=src.videoWidth||src.naturalWidth,h=src.videoHeight||src.naturalHeight;
 if(id===14||id==null)return {x:0,y:0,w,h};
 return {x:(id-1)%3*w/3+1,y:Math.floor((id-1)/3)*h/3+1,w:w/3-2,h:h/3-2};
}
function surface(w,h){
 const canvas=document.createElement('canvas');canvas.width=w;canvas.height=h;
 return canvas.getContext('2d',{willReadFrequently:true});
}
// Thin-lens circle of confusion, in mm. The ideal disk has per-axis variance diameter²/16.
function cocDiameter(n,focus,plane){
 return 35**2*Math.abs(1-focus/plane)/(n*(focus-35));
}
function planeDistance(id,x,y,crop){
 const p=sceneProfiles[id];
 if(id===14){
  // Approximate tabletop depth in inverse metres. Keep the two subjects on distinct planes.
  const z=1/(1/3500+limitPhoto((y-.23)/.77,0,1)*(1/470-1/3500));
  function patch(cx,cy,rx,ry,mm,base){
   const r=Math.hypot((x-cx)/rx,(y-cy)/ry);
   return mm+(base-mm)*limitPhoto((r-.82)/.26,0,1);
  }
  return patch(.614,.586,.16,.125,750,patch(.331,.43,.14,.10,960,z));
 }
 // No depth map for the other assets. Use a coarse foreground/background approximation.
 if(!p)return 1/(1/1100+limitPhoto(Math.hypot(x-crop.left-crop.fx*crop.w,y-crop.top-crop.fy*crop.h)*2.7,0,1)*(1/3000-1/1100));
 return 1/(1/p.near+limitPhoto((.51-y)/.35,0,1)*(1/p.far-1/p.near));
}
function defocusSigma(crop,id,w,h){
 const focus=planeDistance(id,crop.left+crop.fx*crop.w,crop.top+crop.fy*crop.h,crop);
 const scale=Math.max(Math.min(w,h)/23.9,Math.max(w,h)/35.9)*crop.zoom;
 // Keep original baked-in focus. Only add variance beyond our assumed f/16 baseline.
 const extra=Math.sqrt(Math.max(0,1/crop.depth**2-1/16**2));
 return (u,v)=>scale*extra*cocDiameter(1,focus,planeDistance(id,crop.left+crop.w*u,crop.top+crop.h*v,crop))/4;
}
function paintDepth(ctx,buf,crop,id){
 if(crop.depth>=16)return;
 const {width:w,height:h}=ctx.canvas,{layer,small}=buf;
 const sigma=defocusSigma(crop,id,w,h);
 const mask=buf.mask??=surface(96,128),mw=mask.canvas.width,mh=mask.canvas.height;
 const alpha=mask.createImageData(mw,mh),radii=new Float32Array(mw*mh);
 let peak=0;
 for(let i=0;i<radii.length;i++){
  const s=sigma((i%mw+.5)/mw,(Math.floor(i/mw)+.5)/mh);
  radii[i]=s;peak=Math.max(peak,s);
 }
 if(peak<.35)return;
 // Blend increasingly blurred copies of the same unfiltered frame, never a recursive blur.
 small.drawImage(ctx.canvas,0,0);
 for(let level=1;level<=3;level++){
  const r=peak*level/3;
  for(let i=0;i<radii.length;i++)alpha.data[4*i+3]=255*limitPhoto(3*radii[i]/peak-level+1,0,1);
  mask.putImageData(alpha,0,0);
  layer.clearRect(0,0,w,h);
  layer.save();
  if('filter' in layer){
   layer.filter='blur('+r+'px)';layer.drawImage(small.canvas,0,0);
  }else{
   const a=Math.max(1,Math.round(w/(1+2*r))),b=Math.max(1,Math.round(h/(1+2*r)));
   const low=buf.low??=surface(w,h);
   low.drawImage(small.canvas,0,0,a,b);
   layer.drawImage(low.canvas,0,0,a,b,0,0,w,h);
  }
  layer.restore();layer.save();layer.globalCompositeOperation='destination-in';
  layer.drawImage(mask.canvas,0,0,w,h);layer.restore();
  ctx.drawImage(layer.canvas,0,0);
 }
}

const buffers=new WeakMap();
function drawPhoto(canvas,source,id,crop,compare=false,mirror=false){
 const w=canvas.width,h=canvas.height;
 const ctx=canvas.getContext('2d',{willReadFrequently:true});
 const b=sourceBounds(source,id);
 const {gain,noise,blur,motion}=exposureModel(crop);
 ctx.save();
 if(mirror){ctx.translate(w,0);ctx.scale(-1,1)}
 const left=mirror?1-crop.left-crop.w:crop.left;
 ctx.drawImage(source,b.x+left*b.w,b.y+crop.top*b.h,b.w*crop.w,b.h*crop.h,0,0,w,h);
 ctx.restore();
 if(compare)return;
 const modern=crop.version>=13;
 if((modern?crop.depth<16:blur>.01)||motion>0){
  let buf=buffers.get(canvas);
  if(!buf||buf.layer.canvas.width!==w||buf.layer.canvas.height!==h){
   buf={layer:surface(w,h),small:surface(w,h)};buffers.set(canvas,buf);
  }
  const {layer,small}=buf;
  if(motion>0){
   small.drawImage(canvas,0,0);
   ctx.save();
   for(let i=1;i<=8;i++){
    ctx.globalAlpha=1/(i+1);
    const dx=(i-4.5)*motion*w*.0016;
    ctx.drawImage(small.canvas,dx,dx*.36);
   }
   ctx.restore();
  }
  if(modern)paintDepth(ctx,buf,crop,id);
  else if(blur>.01){
   // Preserve the appearance of previously saved demo shots.
   const radius=blur*blur*Math.min(w,h)*.023;
   layer.clearRect(0,0,w,h);
   if('filter' in layer){
    layer.save();layer.filter='blur('+radius+'px)';layer.drawImage(canvas,0,0);layer.restore();
   }else{
    const a=Math.max(1,Math.round(w/(1+radius*2))),b=Math.max(1,Math.round(h/(1+radius*2)));
    small.drawImage(canvas,0,0,a,b);layer.imageSmoothingQuality='high';
    layer.drawImage(small.canvas,0,0,a,b,0,0,w,h);
   }
   layer.save();
   const x=crop.fx*w,y=crop.fy*h,r=Math.min(w,h)*(.4-.29*blur);
   const mask=layer.createRadialGradient(x,y,r*.75,x,y,r+Math.min(w,h)*.23);
   mask.addColorStop(0,'#000');mask.addColorStop(1,'#0000');
   layer.globalCompositeOperation='destination-out';layer.fillStyle=mask;layer.fillRect(0,0,w,h);layer.restore();
   ctx.drawImage(layer.canvas,0,0);
  }
 }
 if(gain===1&&!noise)return;
 const pixels=ctx.getImageData(0,0,w,h),d=pixels.data;
 const curve=new Uint8ClampedArray(256);
 for(let i=0;i<256;i++)curve[i]=gain>1?255*(1-(1-i/255)**gain):i*gain;
 let seed=137;
 for(let i=0;i<d.length;i+=4){
  seed=(Math.imul(seed,1664525)+1013904223)>>>0;
  const grain=noise*(seed/4294967296-.5);
  d[i]=curve[d[i]]+grain;d[i+1]=curve[d[i+1]]+grain;d[i+2]=curve[d[i+2]]+grain;
 }
 ctx.putImageData(pixels,0,0);
}
function shotLabel(c){
 if(c.version>=12)return Object.entries(photoControls).map(([k,o])=>(k==='iso'?'ISO ':'')+o.format(c[k])+(k==='ev'?' EV':k==='shutter'?'초':'')+(c.manual.includes(k)?' ᴹ':' ᴬ')).join('　');
 return 'ISO '+c.iso+'　'+photoControls.ev.format(c.ev)+' EV　'+photoControls.depth.format(c.depth);
}
function printPhoto(p){
 return `<span class="visual manualPhoto" style="--ar:${Number(p.crop.aspect)}" role="img" aria-label="${descriptions[p.pic]}"><now-print data-id="${Number(p.id)}"></now-print></span>`;
}
// Persist only a small recipe for each mock post. Never save device frames to web storage.
customElements.define('now-print',class extends HTMLElement{
 async connectedCallback(){
  const p=post(Number(this.dataset.id));
  if(!p?.crop)return;
  try{
   const src=await photoSource(p.pic);
   if(!this.isConnected)return;
   const width=this.closest('.zoom')?900:this.closest('.thumb,.cell,.mini,.stillThumb')?160:540;
   const canvas=document.createElement('canvas');
   canvas.width=width;canvas.height=Math.round(width/limitPhoto(p.crop.aspect,.3,3));
   drawPhoto(canvas,src,p.pic,p.crop);this.replaceChildren(canvas);
  }catch{this.textContent='사진을 불러오지 못했어요.'}
 }
});
// Retain already saved café shots from the earlier mock.
function cafePhoto(c={w:1,h:1,left:0,top:0,ev:0}){
 const ar=.75*c.w/c.h;
 const look=['','saturate(1.45) contrast(1.08)','sepia(.28)','grayscale(1)'][c.style]||'';
 const style=`width:${100/c.w}%;height:${100/c.h}%;left:${-100*c.left/c.w}%;top:${-100*c.top/c.h}%;filter:brightness(${2**(c.ev-.17)}) ${look}`;
 const blur=c.blur?`<img src="assets/cafe.png" alt="" style="${style} blur(${Number(c.blur)}px);mask-image:radial-gradient(ellipse at ${100*(c.left+c.fx*c.w)}% ${100*(c.top+c.fy*c.h)}%,transparent 12%,black 38%)">`:'';
 return `<span class="visual cafePhoto" style="--ar:${ar}" role="img" aria-label="${descriptions[14]}"><i><img alt="" src="assets/cafe.png" style="${style}">${blur}</i></span>`;
}
