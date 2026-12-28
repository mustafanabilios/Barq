#include <math.h>
#include <stdint.h>
// Discs dragged from (x0,y0) to (x1,y1) while the shutter is open. Coverage goes into an 8 bit mask.
static inline float clampf(float v,float a,float b){return v<a?a:v>b?b:v;}
#define LOOP \
  for(int i=0;i<n;i++){ float r=R[i],a=A[i]; if(r<=0.05f||a<=0.002f) continue; \
    float ax=X0[i],ay=Y0[i],bx=X1[i]-ax,by=Y1[i]-ay; float L2=bx*bx+by*by,L=sqrtf(L2); \
    float gain=a*(L<0.5f?1.f:(1.5708f*r)/(L*0.75f+1.5708f*r)); if(r<0.7f){gain*=r/0.7f;r=0.7f;} \
    float R1=r+1.f; int x_0=(int)floorf(fminf(ax,ax+bx)-R1),x_1=(int)ceilf(fmaxf(ax,ax+bx)+R1); \
    int y_0=(int)floorf(fminf(ay,ay+by)-R1),y_1=(int)ceilf(fmaxf(ay,ay+by)+R1); \
    if(x_0<0)x_0=0; if(y_0<0)y_0=0; if(x_1>w-1)x_1=w-1; if(y_1>h-1)y_1=h-1; \
    float inv=L2>1e-6f?1.f/L2:0.f; \
    for(int y=y_0;y<=y_1;y++) for(int x=x_0;x<=x_1;x++){ float px=x+.5f-ax,py=y+.5f-ay; \
      float t=clampf((px*bx+py*by)*inv,0.f,1.f); float dx=px-t*bx,dy=py-t*by; \
      float c=clampf(r-sqrtf(dx*dx+dy*dy)+.5f,0.f,1.f)*gain; if(c<=0.f) continue; 
void caps(uint8_t*m,int w,int h,int n,const float*X0,const float*Y0,const float*X1,const float*Y1,const float*R,const float*A){
  LOOP uint8_t*p=m+(long)y*w+x; *p=(uint8_t)(*p+(255-*p)*c+.5f); } }
}
void caps_rgb(uint8_t*m,int w,int h,int n,const float*X0,const float*Y0,const float*X1,const float*Y1,const float*R,const float*A,const float*C){
  LOOP uint8_t*p=m+((long)y*w+x)*4; for(int k=0;k<3;k++) p[k]=(uint8_t)(p[k]+(C[i*3+2-k]*255.f-p[k])*c+.5f); } }
}
// frame = |frame - mask|: white dots on black, black dots on white.
void diff(uint8_t*f,const uint8_t*m,long n){ for(long i=0;i<n;i++){int a=m[i]; if(!a) continue; uint8_t*p=f+i*4; for(int k=0;k<3;k++){int v=p[k]; p[k]=(uint8_t)((v*(255-a)+(255-v)*a+127)/255);} } }
