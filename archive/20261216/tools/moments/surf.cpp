// Render a five-second seaside loop, with the supplied photograph as radiance and hair reference.
#include <cmath>
#include <algorithm>
#include <cstdio>
#include <thread>
#include <vector>
#include <random>
using namespace std;
const int W=1448,H=1086,w=1280,h=960,N=150;
const float tau=6.2831853f;
struct V{float r,g,b;
 V operator+(V p)const{return {r+p.r,g+p.g,b+p.b};}
 V operator-(V p)const{return {r-p.r,g-p.g,b-p.b};}
 V operator*(float f)const{return {r*f,g*f,b*f};}
};
V image[H][W],ocean[H][W];
float alpha[H][W],rnd[512][512],edge[H][W];
unsigned char bytes[h][w][3];
template<class T>T mix(T a,T b,float f){return a+(b-a)*f;}
float clip(float x){return clamp(x,0.f,1.f);}
float ramp(float a,float b,float x){float f=clip((x-a)/(b-a));return f*f*(3-2*f);}
float noise(float x,float y){
 x+=1024;y+=1024;int i=int(x),j=int(y);
 float a=ramp(0,1,x-i),b=ramp(0,1,y-j);
 return mix(mix(rnd[j&511][i&511],rnd[j&511][(i+1)&511],a),mix(rnd[(j+1)&511][i&511],rnd[(j+1)&511][(i+1)&511],a),b);
}
template<class T>T at(T (*im)[W],float x,float y){
 x=clamp(x,0.f,W-1.01f);y=clamp(y,0.f,H-1.01f);
 int i=int(x),j=int(y);
 return mix(mix(im[j][i],im[j][i+1],x-i),mix(im[j+1][i],im[j+1][i+1],x-i),y-j);
}
float line(float y,initializer_list<pair<float,float>> pts){
 auto p=*pts.begin();
 for(auto q:pts){if(y<=q.first)return q.first==p.first?p.second:mix(p.second,q.second,(y-p.first)/(q.first-p.first));p=q;}
 return p.second;
}
void prepare(){
 mt19937 gen(437);
 for(auto &r:rnd)for(float &v:r)v=gen()/4294967296.f;
 for(auto &row:image)for(auto &c:row)c={(float)getchar(),(float)getchar(),(float)getchar()};
 for(int y=0;y<H;y++){
  float l=line(y,{{356,682},{397,631},{452,599},{517,568},{613,565},{661,552},{745,523},{766,514},{825,491},{883,566},{998,565},{1086,569}});
  float r=line(y,{{360,936},{390,958},{410,970},{444,1001},{518,1044},{561,1058},{566,1090},{581,1125},{605,1128},{659,1080},{701,1053},{735,1046},{755,974},{761,951},{828,958},{918,970},{996,987},{1086,1005}});
  float arm=line(y,{{350,928},{392,950},{410,963},{450,1002},{500,1030},{544,1049},{565,1058}});
  float head=line(y,{{355,900},{385,894},{437,870},{465,844},{516,841},{530,873},{537,951},{554,1004},{566,1024}});
  float outer=line(y,{{360,1012},{395,1019},{430,1044},{480,1079},{534,1114},{579,1142},{602,1142},{643,1108},{701,1055},{740,1051},{758,969},{764,956},{831,958},{919,971},{996,988},{1086,1007}});
  for(int x=0;x<W;x++){
   V c=image[y][x]; ocean[y][x]=c;
   float mask=ramp(380,405,y);
   if(x<384)mask*=ramp(397,407,y);
   if(x<775){
    float a=ramp(l+7,l-8,x);
    float dark=ramp(149,66,c.b)*ramp(165,77,c.g);
    if(y>680) a*=ramp(l+1,l-5,x);
    if(y>759)a*=ramp(l-2,l-7,x);
    mask*=a;
    if(x>314&&x<705&&y>=337&&y<800){
     float hair=dark*ramp(330,360,y)*ramp(799,735,y)*ramp(312,350,x)*ramp(l+45,l-11,x);
     if(y>681&&x>l-8)hair=0;
     alpha[y][x]=hair;
     if(hair>.02){float u=275-(x%187);ocean[y][x]=mix(c,image[y][int(u)],ramp(.02,.34,hair));}
    }
   }else{
    float outside=ramp(outer+1,outer+8,x);
    if(y<566)outside=max(outside,ramp(head+3,head+10,x)*ramp(arm-2,arm-10,x)*ramp(566,551,y));
    mask*=outside;
   }
   edge[y][x]=mask;
  }
 }
}
V render(float x,float y,float t){
 V original=at(image,x,y);
 if(y<332)return original;
 float mask=at(edge,x,y);
 V base=original;
 if(mask>0.0001f){
  // Inverse perspective intersection with the water plane. Units are metres.
  float z=1420/max(y-386,8.f),X=(x-724)*z/980;
  float T=t*5/tau;
  float aa=0,bb=0,dh=0,slope=0;
  struct Wave {float k,dir,amplitude;int cycles;};
  const Wave waves[]={{4.0f,.16f,.044f,5},{7.4f,-.27f,.023f,7},{14.3f,.44f,.009f,9},{26.1f,-.51f,.005f,13},{38.f,.21f,.003f,15}};
  for(auto a:waves){
   float phase=(z*sqrtf(1-a.dir*a.dir)+X*a.dir)*a.k+t*a.cycles;
   float rise=sinf(phase)*a.amplitude,push=cosf(phase)*a.amplitude;
   aa+=push*a.dir;bb+=push;dh+=rise;slope+=push*a.k;
  }
  float fade=.37f*ramp(398,530,y)*ramp(1060,781,y);
  float dx=980/z*(aa-X*bb/z)*fade;
  float dy=(980*dh+(y-386)*bb)/z*fade;
  float tide=.5f-.5f*cosf(t+.0015f*x-.5f);
  float foam=5*(noise(x/65,y/45+cosf(t))-0.5f)+3*noise(x/13+sinf(t),y/11);
  float retreat=84*tide-14+foam;
  float beach=ramp(655,980,y);
  float flow=ramp(390,530,y)*(1-ramp(618,840,y))*ramp(10,44,min(x,W-x));
  float broken=noise(x*.011,y*.066+1.4f*sinf(t));
  float phase=fmodf(2.f*T/5+.26f*noise(x/171,y/95),1.f);
  float phase2=fmodf(phase+.5f,1.f);
  float speed=flow*(12+20*ramp(450,600,y));
  float Y=y-dy-retreat*beach;
  float Xp=x-dx+beach*4*sinf(t*2+x*.035f);
  float strength=mask*ramp(0,18,min(x,W-x));
  auto sample=[&](float a){
   float q=(a-.5f)*speed;
   float u=Xp+.23f*q,v=Y-q;
   float k=at(edge,u,v);
   return mix(at(ocean,x,y),at(ocean,u,v),k);
  };
  V col=mix(sample(phase),sample(phase2),fabsf(phase*2-1));
  float bright=1+(.12f*slope+.045f*(broken-.5f))*fade;
  float glitter=powf(clip((slope+.14f)*1.7f),4)*ramp(.42,.94,noise(x/7,y/2))*fade;
  col=col*bright+V{88,73,53}*glitter;
  // Small breaking wavelets travel toward shore.
  float ridge=y-488-62*(1-cosf(t)) - 14*sinf(x*.012f+t)-15*(noise(x/53,Y/38)-.5f);
  float bubbles=ramp(32,0,abs(ridge))*ramp(.42,.80,broken*.51f+noise(x/7,Y/5+2*cosf(t))*.49f);
  col=mix(col,V{243,252,255},bubbles*.68f);
  float wash=ramp(729,934,Y)*ramp(1002,961,Y);
  float froth=noise((x+7*sinf(t))/9,(Y+13*sinf(t))/4);
  col=mix(col,V{248,251,255},wash*ramp(.41,.89,froth)*.39f);
  base=mix(original,col,strength);
 }
 if(x>299&&x<700&&y>330&&y<805){
  // Flexible anchored strands, with wind lag increasing toward each free end.
  float reach=ramp(681,350,x)*ramp(332,419,y)*ramp(805,716,y);
  float lag=(657-x)*.009f+y*.011f;
  float f=2*t-lag;
  float gust=.84f*sinf(f)+.26f*sinf(4*t-lag*1.65f)+.13f*sinf(7*t-lag*1.9f+y*.034f);
  float u=x+reach*(8*gust+6*sinf(t*3-lag));
  float v=y+reach*(29*gust+7*sinf(3*t-lag*1.25f));
  float a=at(alpha,u,v);
  if(a>.001f)base=mix(base,at(image,u,v),min(1.f,a*1.3f));
 }
 return base;
}
int main(){
 prepare();
 for(int frame=0;frame<N;frame++){
  vector<thread> workers;
  for(int k=0;k<6;k++)workers.emplace_back([&,k]{
   for(int j=k;j<h;j+=6)for(int i=0;i<w;i++){
    V c=render(7+i*(W-14.f)/w,5+j*(H-10.f)/h,tau*frame/N);
    for(int m=0;m<3;m++)bytes[j][i][m]=clamp((&c.r)[m]+.5f,0.f,255.f);
   }
  });
  for(auto &a:workers)a.join();
  fwrite(bytes,1,sizeof(bytes),stdout);
 }
}
