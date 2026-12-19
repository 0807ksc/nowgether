'use strict';
const layoutChoice={
  key:'nowgether.layout.v1',
  ids:['drawer','pair','time','film'],
  names:['팟 펼치기','두 시선','시간 모자이크','한 장씩'],
  read(){
    try{
      const id=localStorage.getItem(this.key);
      return this.ids.includes(id)?id:null;
    }catch{return null}
  }
};
