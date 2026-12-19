const fs=require('fs');
const input=new Float32Array(fs.readFileSync('render/full.raw').buffer);
const out=new Uint8Array(259*259);
for(let y=0;y<259;y++)for(let x=0;x<259;x++){
 let n=0,total=0;
 for(let j=-3;j<=4;j++)for(let i=-3;i<=4;i++){
  const sy=y*2+j,sx=x*2+i;
  if(sx<0||sy<0||sy>517||sx>517)continue;
  const wt=(5-Math.abs(j-.5))*(5-Math.abs(i-.5));
  total+=input[sy*518+sx]*wt;n+=wt;
 }
 out[y*259+x]=Math.round(Math.pow(Math.min(1,total/n/7.17),.73)*255);
}
fs.writeFileSync("poc/assets/moments/ballpark.depth",out);
// Two offset wave breaks, near shore wash and a decorrelated surf tail.
const rate=48000, frames=rate*5;
let seed=739;
function rand(){seed=(Math.imul(1664525,seed)+1013904223)>>>0;return seed/2147483648-1}
const layer=()=>{
 const a=[48,132,420,1400,4800,9600].map(f=>1-Math.exp(-6.283*f/rate)),v=a.map(()=>0);
 return (weight)=>{
  const w=rand();
  for(let k=0;k<a.length;k++)v[k]+=(w-v[k])*a[k];
  let sum=0;
  for(let k=1;k<a.length;k++)sum+=(v[k]-v[k-1])*weight[k-1];
  return sum;
 }
};
let audio=new Float32Array(frames*2);
let bed=layer(),waves=Array.from({length:6},layer);
function crest(t,peak,up,down){return Math.exp(-Math.pow((t-peak)/(t<peak?up:down),2))}
for(let i=0;i<frames;i++){
 const t=i/rate;
 const r=.55*crest(t,.28,.46,.67)+crest(t,1.45,.44,1.15)+.40*crest(t,3.84,.52,.8);
 const wash=.26+crest(t,2.31,.90,1.1);
 const base=bed([1.55+.8*r,.62+.45*r,.2,.04,.011]);
 for(let c=0;c<2;c++){
  let tt=t+c*.14;
  let fb=crest(tt,1.75,.45,.76)+.55*crest(tt,4.25,.4,.52);
  const mod=1+.12*Math.sin(tt*15)+.07*Math.sin(tt*39)+.04*Math.sin(tt*81);
  const far=waves[c]([.68,.43,.18,.08,.025])*(.52+r);
  const breaking=waves[2+c]([1.25,.87,.41,.18,.04])*mod*fb;
  const fizz=waves[4+c]([.25,.38,.23,.13,.055])*wash*mod;
  audio[i*2+c]=(base+far+breaking+fizz)*Math.min(1,t*13,(5-t)*8);
 }
}
const max=audio.reduce((m,n)=>Math.max(m,Math.abs(n)),0);
fs.writeFileSync("render/surf.f32",Buffer.from(audio.map(x=>.76*x/max).buffer));
