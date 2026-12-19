'use strict';
const {sets}=require('./exposures.json');
const ev100=([n,s,iso])=>Math.log2(n*n*s*100/iso);
function quantile(rows,q){
 const list=rows.map(ev100).sort((a,b)=>a-b),p=q*(list.length-1),i=Math.floor(p);
 return list[i]+(p-i)*((list[i+1]??list[i])-list[i]);
}
const rows=sets.flatMap(s=>s[2]);
const targets=[.25,.5,.75,.95].map(q=>Number(quantile(rows,q).toFixed(3)));
if(require.main===module){
 for(const [id,samples] of [...sets.map(([id,url,s])=>[id,s]),['Combined',rows]]){
  console.log(id,samples.length,'f/1.8:',samples.filter(([n])=>n===1.8).length,'EV100 (min, P25, P50, P75, P95, max)',[0,.25,.5,.75,.95,1].map(q=>quantile(samples,q).toFixed(3)).join(' '));
 }
}
module.exports={targets,ev100,rows};
