"""Pictures of the App Store event: a photo leaves the iPhone as dots and lands on a computer. No words, so one picture for all languages.
event.py <folder>: card.png 3840x2160, details.png 2160x3840"""
import asyncio, sys, pathlib
from playwright.async_api import async_playwright
OUT=pathlib.Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True)
JS=r'''
const seed=(()=>{let s=20261231;return()=>{s=Math.imul(s^s>>>15,s|1);s^=s+Math.imul(s^s>>>7,s|61);return((s^s>>>14)>>>0)/4294967296}})();
// The app's own sample picture, wider: a child with a kite at sunset. 1152 x 720.
function photo(w,h,ox){const c=new OffscreenCanvas(w,h),g=c.getContext('2d');g.fillStyle='#000';g.fillRect(0,0,w,h);const k=h/720;g.scale(k,k);g.translate(ox,0);const W=1400,L=-140;
 const gr=(cs,st,a,b)=>{const q=g.createLinearGradient(0,a,0,b);cs.forEach((x,i)=>q.addColorStop(st[i],x));g.fillStyle=q;g.fillRect(L,a,W,b-a)};
 const poly=(f,p)=>{g.fillStyle=f;g.beginPath();p.forEach((q,i)=>i?g.lineTo(...q):g.moveTo(...q));g.fill()},disc=(f,x,y,r)=>{g.fillStyle=f;g.beginPath();g.arc(x,y,r,0,7);g.fill()};
 gr(['#1b3a78','#d9647a','#ffb35c','#ffe2a0'],[0,.45,.85,1],0,462);disc('#fff6d8',760,402,70);gr(['#e58a5e','#3f6f97','#12325c'],[0,.3,1],462,720);
 g.fillStyle='#ffeebd';for(let i=0;i<9;i++){const w=110-i*8;g.fillRect(760-w/2+(i%2?14:-10),476+i*17,w,6)}
 const n='#0d1a30';g.fillStyle=n;g.beginPath();g.moveTo(L,650);g.bezierCurveTo(140,590,420,650,640,668);g.lineTo(L+W,690);g.lineTo(L+W,720);g.lineTo(L,720);g.fill();
 g.save();g.translate(130,0);disc(n,128,520,19);poly(n,[[108,545],[150,545],[154,600],[146,662],[131,662],[129,606],[120,662],[104,662],[103,600]]);
 g.strokeStyle=n;g.lineCap='round';g.lineWidth=11;g.beginPath();g.moveTo(143,552);g.lineTo(184,512);g.stroke();g.lineWidth=5;g.beginPath();g.moveTo(184,512);g.quadraticCurveTo(340,410,428,250);g.stroke();
 g.strokeStyle='#fff';g.lineWidth=8;g.beginPath();g.moveTo(402,262);g.bezierCurveTo(360,300,410,330,372,372);g.stroke();
 g.translate(430,170);g.rotate(.3);g.scale(1.15,1.15);poly('#fff',[[0,-18],[78,-18],[0,96]]);poly('#ff5a36',[[0,-118],[78,-18],[0,-18]]);poly('#ffd23f',[[0,-118],[-78,-18],[0,-18]]);poly('#2f7de1',[[0,96],[-78,-18],[0,-18]]);g.restore();
 return g.getImageData(0,0,w,h)}
const rr=(g,x,y,w,h,r)=>{g.beginPath();g.roundRect(x,y,w,h,r)};
function draw(W,H,L,P,bend,step){
 const c=document.querySelector('canvas');c.width=W;c.height=H;const g=c.getContext('2d');g.fillStyle='#000';g.fillRect(0,0,W,H);
 // rings behind the computer, as in the header of the store page
 g.lineWidth=5;for(let i=0;i<7;i++){g.strokeStyle=`rgba(255,255,255,${.2*(1-i/7)})`;g.beginPath();g.arc(L.x+L.w/2,L.y+L.h/2,L.w*.66+i*L.w*.12,0,7);g.stroke()}
 // laptop
 const b=L.w*.017;g.fillStyle='#fff';rr(g,L.x-b,L.y-b,L.w+2*b,L.h+2*b,L.w*.032);g.fill();g.fillStyle='#000';rr(g,L.x,L.y,L.w,L.h,L.w*.02);g.fill();
 g.fillStyle='#fff';rr(g,L.x-L.w*.1,L.y+L.h+b+L.w*.008,L.w*1.2,L.w*.034,[4,4,L.w*.03,L.w*.03]);g.fill();g.fillStyle='#000';rr(g,L.x+L.w*.41,L.y+L.h+b+L.w*.008,L.w*.18,L.w*.011,[0,0,L.w*.012,L.w*.012]);g.fill();
 // phone
 const pb=P.w*.034;g.fillStyle='#000';rr(g,P.x-P.w*.075,P.y-P.w*.075,P.w*1.15,P.h+P.w*.15,P.w*.235);g.fill();g.fillStyle='#fff';rr(g,P.x,P.y,P.w,P.h,P.w*.17);g.fill();g.fillStyle='#000';rr(g,P.x+pb,P.y+pb,P.w-2*pb,P.h-2*pb,P.w*.138);g.fill();
 g.fillStyle='#fff';rr(g,P.x+P.w*.34,P.y+P.w*.085,P.w*.32,P.w*.09,P.w*.05);g.fill();
 // the photo as dots
 const im=photo(Math.round(L.w),Math.round(L.h),0),D=step,rows=Math.floor(L.h/(D*.88)),col=(x,y)=>{const i=(Math.min(im.height-1,Math.max(0,y|0))*im.width+Math.min(im.width-1,Math.max(0,x|0)))*4;return[im.data[i],im.data[i+1],im.data[i+2]]};
 const dot=(x,y,r,c,a=1)=>{g.fillStyle=`rgba(${c[0]},${c[1]},${c[2]},${a})`;g.beginPath();g.arc(x,y,r,0,7);g.fill()};
 const flying=[];
 g.save();rr(g,L.x,L.y,L.w,L.h,L.w*.02);g.clip();
 for(let j=0;j<=rows;j++)for(let i=0;i*D<L.w+D;i++){const x=i*D+(j%2?D/2:0),y=j*D*.88+D*.45,k=col(x,y);
  // it fills from the bottom, and the top edge of what has landed is loose
  const wave=Math.sin(x/L.w*7+1)*L.h*.045,t=(bend.flip?(L.h*.80+wave-y)/(L.h*.22):(y-L.h*.12-wave)/(L.h*.22))+(seed()-.5)*.75;
  if(t>.12)dot(L.x+x,L.y+y,D*.56,k);else{dot(L.x+x,L.y+y,D*.13,[255,255,255],.3);if(seed()<bend.n)flying.push([x,y,bend.flip?col(seed()*L.w,L.h*(.12+seed()*.5)):k])}}
 g.restore();
 // what is still in the phone: the same photo, its top already gone
 const pw=P.w-2*pb-P.w*.1,ph=P.h*.60,px=P.x+pb+P.w*.05,py=P.y+P.h-pb-P.w*.06-ph,d=D*.62;
 g.save();rr(g,px,py,pw,ph,P.w*.1);g.clip();
 const im2=photo(Math.round(ph*1.35),Math.round(ph),-60);const col2=(x,y)=>{const i=(Math.min(im2.height-1,Math.max(0,y|0))*im2.width+Math.min(im2.width-1,Math.max(0,x|0)))*4;return[im2.data[i],im2.data[i+1],im2.data[i+2]]};
 for(let j=0;j*d*.88<ph+d;j++)for(let i=0;i*d<pw+d;i++){const x=i*d+(j%2?d/2:0),y=j*d*.88,k=col2(x+ph*.12,y),t=y/ph+(seed()-.5)*.5;if(t>.42)dot(px+x,py+y,d*.56,k);else if(seed()<.6)dot(px+x,py+y,d*.13,[255,255,255],.3)}
 g.restore();
 // the way between them
 const from=[P.x+P.w/2,P.y+P.h*.42];
 flying.forEach(([x,y,k])=>{const u=Math.pow(seed(),.85),to=[L.x+x,L.y+y],sp=(seed()-.5)+(seed()-.5),q=[from[0]+(to[0]-from[0])*bend.a+bend.x+sp*bend.s,(bend.flip?(from[1]+to[1])/2:Math.min(from[1],to[1]))+bend.y+sp*bend.s*.8];
  const s=[from[0]+(seed()-.5)*P.w*.62,from[1]+(seed()-.5)*P.h*.10];
  const X=(1-u)**2*s[0]+2*u*(1-u)*q[0]+u*u*to[0],Y=(1-u)**2*s[1]+2*u*(1-u)*q[1]+u*u*to[1];dot(X,Y,D*(.2+.34*u)*(.7+seed()*.5),k,.95)});
 document.title='ok'}
'''
SIZES={'card':(3840,2160,"{x:1700,y:300,w:1560,h:975},{x:640,y:590,w:470,h:980},{a:.42,x:0,y:-300,s:320,n:.95},26"),
       'details':(2160,3840,"{x:300,y:430,w:1560,h:975},{x:820,y:1700,w:520,h:1080},{a:.5,x:0,y:60,s:520,n:.85,flip:1},25")}
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        for n,(w,h,a) in SIZES.items():
            pg=await b.new_page(viewport={'width':w,'height':h}); pg.on('pageerror',lambda e:print(e))
            await pg.set_content('<style>*{margin:0}canvas{display:block}</style><canvas></canvas>'); await pg.add_script_tag(content=JS); await pg.evaluate(f"draw({w},{h},{a})")
            await pg.screenshot(path=str(OUT/f'{n}.png')); await pg.close()
        await b.close()
asyncio.run(main())
