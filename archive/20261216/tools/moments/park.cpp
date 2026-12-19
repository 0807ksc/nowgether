#include <cstdio>
#include <cmath>
#include <algorithm>
using namespace std;
const int W=1116,H=1083,S=259,D=960;
unsigned char pic[H][W][3],depth[S][S],out[D][D][3];
float dis[D][D],zbuf[D][D];
float lerp(float a,float b,float t){return a+(b-a)*t;}
float smoothDepth(float u,float v){
 float x=u*258,y=v*258;
 int i=x,j=y;
 return lerp(lerp(depth[j][i],depth[j][i+1],x-i),lerp(depth[j+1][i],depth[j+1][i+1],x-i),y-j)/255;
}
void draw(int f){
 const float a=f*2*M_PI/180.;
 const float cx=.018f*sin(a),cy=.009f*sin(2*a),cz=.032f*(1-cos(a));
 // Intersect the textured surface with each output ray. Restrict travel at discontinuities.
 for(int y=0;y<D;y++)for(int x=0;x<D;x++){
  const float du=(x+.5f-D/2)/D/1.11f,dv=(y+.5f-D/2)/D/1.08f;
  float u=.5+du,v=.5+dv;
  for(int j=0;j<6;j++){
    const float inv=smoothDepth(u,v);
    u=lerp(u,.5f+du*(1-cz*(.11f+inv))+cx*(inv-.22f),.64f);
    v=lerp(v,.5f+dv*(1-cz*(.11f+inv))+cy*(inv-.22f),.64f);
  }
  float ix=u*(W-1),iy=v*(H-1);
  int i=ix,j=iy;
  for(int k=0;k<3;k++)
   out[y][x][k]=lerp(lerp(pic[j][i][k],pic[j][i+1][k],ix-i),lerp(pic[j+1][i][k],pic[j+1][i+1][k],ix-i),iy-j)+.5f;
 }
 fwrite(out,1,sizeof(out),stdout);
}
int main(){
 auto file=fopen("poc/assets/moments/ballpark.depth","rb");
 fread(depth,1,sizeof(depth),file);fclose(file);
 fread(pic,1,sizeof(pic),stdin);
 for(int i=0;i<180;i++)draw(i);
}
