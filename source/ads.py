"""Barq, five shorts in the spirit of the cola wars. One rival, one joke, one checkable fact each."""
import film as F
from film import *
P_=lambda a,e:e if EN else a
_n=[1]                                   # exposures in the frame being drawn
def sh(): return SH/_n[0]
def tx(ar,en,w=600): return Line(en if EN else ar,AR(w))
def sway(hits,t):
    x=y=0.
    for i,(h,a) in enumerate(hits):
        u=t-h
        if 0<=u<1.1: e=a*math.exp(-u*7); x+=e*math.sin(2*math.pi*15*u+i*2.1+.6); y+=e*math.sin(2*math.pi*19*u+i*1.3+1.5)
    return x,y
def line(f,L,cx,y,size,t,a,b=99,col=WH,d=.30):
    if not a<=t<b+.2: return
    x=f.x; dy=(1-out5(part(t,a,a+d)))*size*1.5+in3(part(t,b,b+.18))*size*1.6; x.save(); x.rectangle(-60,y-size*1.12,1200,size*1.68); x.clip(); L.draw(x,cx,y+dy,size,col); x.restore()
def fade(f,L,cx,y,size,t,a,b=99,g=.60):
    k=smooth(part(t,a,a+.2))*(1-smooth(part(t,b,b+.15)))
    if k>0: L.draw(f.x,cx,y,size,(g,)*3,k)
# ---------- the picture ----------
class Pic:
    def __init__(s,cx,cy,w): s.cx,s.cy,s.w,s.h=cx,cy,w,w*1.25; s.cell=w/36
    def home(s,ox=0,oy=0): return s.cx+ox+(px-.5)*s.w,s.cy+oy+(py-.5)*s.h
    def rad(s,on_black=True): return np.maximum(.75,np.sqrt(LI if on_black else 1-LI)*s.cell*.60)
    def color(s,x,ox=0,oy=0,rot=0,a=1.,sx=1,sy=1):
        x.save(); x.translate(s.cx+ox,s.cy+oy); x.rotate(rot); x.scale(sx,sy); x.translate(-s.w/2,-s.h/2); rr(x,0,0,s.w,s.h,s.w*.088); x.clip(); x.scale(s.w/960,s.h/1200); x.set_source_surface(KITE,0,0); x.get_source().set_filter(cairo.FILTER_GOOD); x.paint_with_alpha(a); x.restore()
    def bloom(s,f,t,T,dev=(0,0),on_black=True):
        """The app's own arrival: a wave of colour from the middle, then the dots touch and become the photo."""
        fd_=part(t,T+.6,T+.95); X,Y=s.home(*dev); k=ez((t-T)/.8*2-MID*1.35)[:,None]; r=s.rad(on_black)[:,None]; r=(r+(s.cell*.8-r)*k)[:,0]; c0=1. if on_black else 0.; c=c0+(COL-c0)*np.clip(k*4,0,1)
        if fd_>0: s.color(f.x)
        if fd_<1: f.x.new_path(); f.dots_rgb(X,Y,r,c,1-smooth(fd_))
bolt_=bolt
W_TRY=tx('جرّب الكل. ثم جرّب برق.','Try them all. Then try Barq.'); BW=barq
def endcard(f,t,T,popped=False,L=None):
    L=L or W_TRY
    x=f.x; e=t-T; s=285*(1+.45*math.exp(-e*11)*math.cos(e*26)) if (e>0 and not popped) else 285
    bolt_(x,540,620,s,WH); rise(f,BW,540,P_(1030,1000),P_(265,225),t,T+.12,WH,.34); line(f,L,540,P_(1260,1195),min(P_(84,64),L.fit(P_(800,850))),t,T+.45)
    u=out5(part(t,T+.85,T+1.2))
    if u>0:
        finder(x,P_(1330,1275),u)

# ==================== 1. the wall of ads ====================
ROW=[(1180,640),(1004,400),(828,700),(652,450),(476,640)]; BH,GP=150,26
SLAB=[(0,1,.40),(0,-1,.90),(1,1,1.40),(1,-1,1.55),(2,1,1.75),(2,-1,1.875),(3,1,2.0),(3,-1,2.125),(4,1,2.25),(4,-1,2.375)]
AD=tx('إعلان','AD',700); SKIP=[Line([(str(n),AR(650)),(' ',AR(650)),('تخطٍّ بعد',AR(650))]) if not EN else Line(f'Skip in {n}',AR(650)) for n in range(6)]
L1a=Line([('فيه إعلانات',AR()),(' ',AR()),('SHAREit',AR())]) if not EN else Line('SHAREit comes with ads'); L1b=tx('برق فيه صورتك','Barq comes with your photo')
N1=Line([('يعرض إعلانات',AR(500)),(' ',AR(500)),('SHAREit',AR(500)),(' ',AR(500)),('مشهد ساخر. تطبيق',AR(500))]) if not EN else Line('A parody. The SHAREit app does show ads.',AR(500))
H1=[(.40,16),(.90,16),(1.40,14),(1.55,14)]+[(q[2],15) for q in SLAB[4:]]+[(4.5,34),(6.5,6),(9.0,26)]
small=Pic(540,1420,262); big1=Pic(540,-160,480)
KEY=[(0,760,1660,.05),(.40,760,1420,.0),(.64,720,1540,.12),(.90,300,1420,0),(1.14,360,1550,-.12),(1.40,560,1420,0),(1.72,540,1560,.05),(2.0,540,1545,0),(2.45,540,1560,-.13),(3.55,540,1560,-.13),(3.85,540,1520,0),(4.5,540,1520,0)]
def ph1(t):
    for a,b in zip(KEY,KEY[1:]):
        if a[0]<=t<b[0]:
            u=(t-a[0])/(b[0]-a[0]); up=b[2]<a[2]; e=(u*u if up and b[0]<1.5 else 1-(1-u)**2 if b[0]<2.1 else smooth(u)); return mix(a[1],b[1],smooth(u)),mix(a[2],b[2],e),mix(a[3],b[3],e)
    return KEY[-1][1:]
def _way():
    p=[]; 
    for i,(y,j) in enumerate(ROW): p+= [(j,y+BH/2+(8 if i else 30)),(j,y-BH/2-GP/2)]
    p[-1]=(ROW[-1][1],ROW[-1][0]-BH/2-20); q=np.array(p,float); d=np.r_[0,np.cumsum(np.hypot(*np.diff(q,axis=0).T))]; return q,d/d[-1]
WQ,WD=_way(); lv=np.argsort(np.argsort(py+o0*.16)); la1=4.5+lv/1620*1.05
def dots1(t):
    src=Pic(540,1520,262); X,Y=src.home(); A,B=big1.home(); u=np.clip((t-la1)/.90,0,1); a=np.clip(u/.20,0,1); m=np.clip((u-.20)/.52,0,1); z=np.clip((u-.72)/.28,0,1); r0,r1=src.rad(),big1.rad()
    wx=np.interp(m,WD,WQ[:,0])+(o0-.5)*13; wy=np.interp(m,WD,WQ[:,1])+(o1-.5)*12; a2=a*a; z2=1-(1-z)**2.4
    x=X+(wx-X)*a2; y=Y+(wy-Y)*a2; x=x+(A-x)*z2; y=y+(B-y)*z2; r=r0+(3.6+2.4*o1-r0)*a2; r=r+(r1-r)*z2; return x,y,r
def ad1(f,t):
    f.clear(0); x=f.x; ox,oy=sway(H1,t)
    if t>=9.5: endcard(f,t,9.5); return
    pan=800*smooth(part(t,4.95,5.95)); x.translate(ox,oy+pan)
    line(f,L1a,540,312,L1a.fit(840),t,2.62,4.55)
    if t<4.0:
        X,Y,R=ph1(t); q=min([abs(t-h)+9*(t<h) for h in (.40,.90,1.40)]); s=1-.16*math.exp(-q*20) if q<.4 else 1; small.color(x,X-540,Y-1420-(1-s)*60,R,1,1+(1-s)*.6,s)
    elif t<4.5: Pic(540,1520,262).color(x,a=1-smooth(part(t,4.0,4.2)))
    for r,sd,T in SLAB:
        if t<T-.16: continue
        y,j=ROW[r]; e=in3(part(t,T-.16,T)); q=t-T; dx=sd*((1-e)*760+(16*math.exp(-q*15)*abs(math.sin(q*30)) if q>0 else 0)); dy=ro=0.
        if t>9.0: v=t-9.0-.02*(4-r); v=max(0,v); dy=.5*5200*v*v; ro=sd*.9*v*(1+.3*r); dx+=sd*160*v
        a,b=(j+GP/2,1130) if sd>0 else (-50,j-GP/2); mx=(max(a,0)+min(b,1080))/2; x.save(); x.translate(mx+dx,y+dy); x.rotate(ro); rr(x,a-mx,-BH/2,b-a,BH,24); x.set_source_rgb(1,1,1); x.fill()
        if (r,sd)==(2,-1): n=5-int(max(0,t-2.5))%5; SKIP[n].draw(x,0,26,74,BK)
        else: AD.draw(x,0,P_(24,30),P_(88,86),BK)
        x.restore()
    if t>=4.0:
        k=ez((t-4.0)/.25); X,Y,R=dots1(t); A,B,_=dots1(t-sh())
        if t<6.5: f.dots(X+ox,Y+oy+pan,R*k,1,A+ox,B+oy+pan)
        else: big1.bloom(f,t,6.5,(ox,oy+pan))
    big_bolt(x,t,4.5,540,1500,2100,WH,.17)
    line(f,L1b,540,288,L1b.fit(P_(760,900)),t,6.7); fade(f,N1,540,366,33,t,7.0,8.95)

# ==================== 2. the network dropped ====================
C2=(540,1180); AR3=[(390,1.0),(270,2.0),(150,3.0)]; WT=62; LS=Line('LocalSend',AR(700)); LSZ=LS.fit(640)
TOP=[C2[1]-r-WT/2-7 for r,_ in AR3]+[C2[1]-46-7]; G2=5600.
LAND=[T+math.sqrt(2*(TOP[i+1]-TOP[i])/G2) for i,(_,T) in enumerate(AR3)]
L2a=tx('سقطت الشبكة.','The Wi‑Fi dropped.'); L2b=tx('برق لم يلاحظ.','Barq didn’t notice.')
N2=Line([('يحتاج شبكة محلية. برق بين آيفونين لا يحتاجها.',AR(500)),(' ',AR(500)),('LocalSend',AR(500))]) if not EN else Line('LocalSend needs a local network. iPhone to iPhone, Barq doesn’t.',AR(500))
H2=[(h,13) for h in LAND]+[(6.0,34),(8.0,6)]
def _arcdots(r):
    m=np.zeros((H,W),np.uint8); cv2.ellipse(m,(C2[0]*8,C2[1]*8),(r*8,r*8),0,-135,-45,255,WT,cv2.LINE_AA,3); return grid(m,17,.4)
AD2=[_arcdots(r) for r,_ in AR3]
srcL,dstR=Pic(245,1150,236),Pic(835,1150,236); lv2=np.argsort(np.argsort((-px if not EN else -px)+o0*.3)); la2=6.35+lv2/1620*1.0
def dots2(t):
    X,Y=srcL.home(); A,B=dstR.home(); u=np.clip((t-la2)/.62,0,1); e=ez(u); ar=np.sin(np.pi*u); z=np.clip(u,0,1); bz=np.where(z<.44,-z/.44,np.where(z<.5,-1+2.2*(z-.44)/.06,1.2-1.2*(z-.5)/.5))
    x=X+(A-X)*e; y=Y+(B-Y)*e-ar*(190+110*(o0-.5))+bz*ar*85; r0,r1=srcL.rad(False),dstR.rad(False); return x,y,np.where(u<=0,r0,np.where(u>=1,r1,2.4+4.2*o1**2)),u
def handset(x,cx,cy,w,h,scr=WH):
    rr(x,cx-w/2,cy-h/2,w,h,w*.17); x.set_source_rgb(.17,.17,.17); x.fill(); b=w*.03; rr(x,cx-w/2+b,cy-h/2+b,w-2*b,h-2*b,w*.145); x.set_source_rgb(*scr); x.fill(); rr(x,cx-w*.14,cy-h/2+b*2.6,w*.28,w*.075,w*.037); x.set_source_rgb(0,0,0); x.fill()
def word2(t):
    """Where the word stands: it falls to the next arc each time one goes, balances on the dot, and slides off."""
    y=TOP[0]; rot=.035*math.sin(t*4.2)*(1 if t<1 else .6); x=0.; sq=1.
    for i,(_,T) in enumerate(AR3):
        if t>=T:
            u=t-T; y=min(TOP[i+1],TOP[i]+.5*G2*u*u); q=t-LAND[i]
            if q>=0: y=TOP[i+1]-26*math.exp(-q*7)*abs(math.sin(q*17)); rot=(.075+.03*i)*(-1)**i*math.exp(-q*3.2)*math.cos(q*13); sq=1-.20*math.exp(-q*22)
    if t>LAND[2]:
        q=t-LAND[2]; rot+=.05*q*math.sin(q*9.5)*1.7
        if t>4.15: u=t-4.15; rot+=2.1*u*u*1.25; x=300*u*u+110*u; y+=.5*4300*u*u
    return x,y,rot,sq
def ad2(f,t):
    if t>=10: f.clear(0); endcard(f,t,10.0); return
    inv=t>=6.0; f.clear(0 if inv else 255); x=f.x; ox,oy=sway(H2,t); x.translate(ox,oy); ink=WH if inv else BK
    if not inv:
        for (r,T),(X,Y,R) in zip(AR3,AD2):
            if t<T: x.new_path(); x.arc(C2[0],C2[1],r,-3*math.pi/4,-math.pi/4); x.set_line_width(WT); x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_source_rgb(0,0,0); x.stroke()
            else:
                u=t-T; k=rnd(len(X),r); q=lambda u:(X+(X-540)*1.1*u,Y-120*u*(k+.3)+.5*5200*u*u*(.7+.6*k)); a,b=q(u); c,d=q(max(0,u-sh()))
                if u<1.0: f.dots(a+ox,b+oy,R,1,c+ox,d+oy)
        dx,y,ro,sq=word2(t)
        if y<2300: x.save(); x.translate(540+dx,y); x.rotate(ro); x.scale(1+(1-sq)*.5,sq); LS.draw(x,0,0,LSZ,BK); x.restore()
        x.arc(C2[0],C2[1],46*(1+.10*math.exp(-max(0,t-LAND[2])*9)*(t>LAND[2])),0,7); x.set_source_rgb(0,0,0); x.fill(); line(f,L2a,540,640,L2a.fit(700),t,4.95,99,BK)
    else:
        if t<7.8: line(f,L2a,540,640,L2a.fit(700),t,5.0,7.72)
        e=out5(part(t,6.0,6.4)); w,h=300,628; 
        for sd,c in ((-1,245),(1,835)): handset(x,c+sd*(1-e)*420,1150,w,h)
        k=1-smooth(part(t,6.18,6.35)); x.arc(540,1180,46*k,0,7) if k>0 else None; x.set_source_rgb(1,1,1); x.fill()
        if e>.98 or t>6.3:
            X,Y,R,u=dots2(t); A,B,_,_=dots2(t-sh())
            if t<8.0: f.dots(X+ox,Y+oy,R,1,A+ox,B+oy)
            else: dstR.bloom(f,t,8.0,(ox,oy),False)
        else: X,Y=srcL.home(-(1-e)*420+ox,oy); f.dots(X,Y,srcL.rad(False))
        big_bolt(x,t,6.0,540,1160,2000,WH,.16)
        line(f,L2b,540,640,L2b.fit(P_(700,820)),t,7.92); fade(f,N2,540,1585,N2.fit(P_(760,860)),t,8.3,9.9)

# ==================== 3. the guest list ====================
WY=820; DA,DB=395,685; Q=[(.75,1),(1.25,0),(1.75,0),(2.25,1),(2.75,0),(3.10,0),(3.45,0),(3.80,0),(9,0),(9,0),(9,0)]
L3a=Line([('عنده قائمة.',AR()),(' ',AR()),('Quick Share',AR())]) if not EN else Line('Quick Share has a guest list.'); L3b=tx('برق بابه مفتوح.','Barq has an open door.')
N3a=tx('المشاركة المباشرة مع الآيفون: نحو 70 جهاز أندرويد','Direct sharing with iPhone: about 70 Android devices',500) if EN else Line([('جهاز أندرويد',AR(500)),(' ',AR(500)),('70',AR(500)),(' ',AR(500)),('المشاركة المباشرة مع الآيفون: نحو',AR(500))])
N3b=Line('Any phone with Android 10 or later',AR(500)) if EN else Line([('وأحدث',AR(500)),(' ',AR(500)),('10',AR(500)),(' ',AR(500)),('أي هاتف أندرويد',AR(500))]); IPH=Line('iPhone',AR(650))
H3=[(q[0],9 if q[1]==0 else 5) for q in Q if q[0]<5]+[(4.5,42),(5.6,14),(8.9,10)]
def droid(x,cx,cy,w,rot=0,style=0,fill=None,lw=8,s=1.):
    h=w*1.85; x.save(); x.translate(cx,cy); x.rotate(rot); x.scale(s,s); rr(x,-w/2,-h/2,w,h,w*.2)
    if fill is not None: x.set_source_rgb(*fill); x.fill()
    else: x.set_source_rgb(1,1,1); x.set_line_width(lw); x.stroke()
    c=(1,1,1) if fill is None else (0,0,0); x.set_source_rgb(*c)
    if style%3==0: x.arc(0,-h/2+w*.2,w*.06,0,7); x.fill()
    elif style%3==1:
        for k in range(3): x.arc(-w*.26,-h/2+w*(.24+.24*k),w*.075,0,7); x.fill()
    else: rr(x,-w*.34,-h/2+w*.16,w*.68,w*.2,w*.1); x.fill()
    x.restore()
def _boltgrid(side,cy,sx_,sy_):
    m=np.zeros((H,W),np.uint8); s=cairo.ImageSurface(cairo.FORMAT_A8,W,H,data=m,stride=W); x=cairo.Context(s); bolt_(x,540,cy,side,BK); s.flush(); e=cv2.erode(m,np.ones((int(sy_*.42),int(sx_*.42)),np.uint8)); o=[]
    for j,y in enumerate(np.arange(cy-side*.42,cy+side*.45,sy_)):
        for q in np.arange(540-side*.4+(sx_/2 if j%2 else 0),540+side*.4,sx_):
            if 0<=int(y)<H and 0<=int(q)<W and e[int(y),int(q)]>127: o.append((q,y))
    return np.array(o)
BG=_boltgrid(1600,1000,43,75); NB=len(BG); b1,b2,b3=rnd(NB,31),rnd(NB,32),rnd(NB,33); BT=4.58+.62*(1-(BG[:,1]-BG[:,1].min())/np.ptp(BG[:,1]))[::1]*.8+.18*b1
_wm=np.zeros((H,W),np.uint8); _wm[WY-13:WY+13,0:DA]=255; _wm[WY-13:WY+13,DB:]=255; WX=grid(_wm,13,.3); wv=rnd(len(WX[0]),35),rnd(len(WX[0]),36)
def slot(k): return 1035+k*262
def ad3(f,t):
    f.clear(0); x=f.x; ox,oy=sway(H3,t)
    if t>=8.9: endcard(f,t,8.9,False); return
    x.translate(ox,oy)
    line(f,L3a,540,290,L3a.fit(P_(800,880)),t,.10,4.42); fade(f,N3a,540,356,N3a.fit(P_(720,760)),t,1.0,4.4)
    if t<4.5:
        x.set_source_rgb(1,1,1); rr(x,-40,WY-13,DA+40,26,13); x.fill(); rr(x,DB,WY-13,1130-DB,26,13); x.fill()
        op=sum(smooth(part(t,T-.10,T+.02))*(1-smooth(part(t,T+.30,T+.42))) for T,v in Q if v); knock=sum(math.exp(-(t-T)*16)*math.sin((t-T)*60) for T,v in Q if not v and 0<=t-T<.4)
        x.save(); x.translate(DA-6,WY); x.rotate(-op*1.35+knock*.05); x.set_source_rgb(1,1,1); x.arc(0,0,24,0,7); x.fill(); rr(x,0,-9,DB-DA+6,18,9); x.fill(); x.restore()
        pul=sum(.13*math.exp(-(t-T-.36)*10) for T,v in Q if v and t>T+.36); x.save(); x.translate(540,560); x.scale(1+pul,1+pul); rr(x,-86,-158,172,316,38); x.set_source_rgb(1,1,1); x.fill(); rr(x,-27,-140,54,17,8); x.set_source_rgb(0,0,0); x.fill(); IPH.draw(x,0,14,38,BK); x.restore()
        for i,(T,v) in enumerate(Q):
            if t<T+.02 or T>8:
                k=i-sum(smooth(part(t,q+.10,q+.30)) for q,_ in Q[:i]); y=slot(k); hop=-18*sum(math.sin(math.pi*part(t,q+.10,q+.30)) for q,_ in Q[:i])
                if y<2100: droid(x,540,y+hop,118,0,i)
            elif v:
                e=in3(part(t,T+.02,T+.38)); s=1-.75*part(t,T+.22,T+.38)
                if e<1: droid(x,540,mix(slot(0),560,e),118,0,i,None,8,s)
            else:
                u=t-T; d=1 if i%2 else -1
                if u<.12: droid(x,540+13*math.sin(u*120),slot(0),118,0,i)
                elif u<.9: u-=.12; droid(x,540+d*(420*u+4200*u*u),slot(0)+260*u,118,d*7*u,i)
            if v or T<8:
                u=t-T
                if 0<=u<.42:
                    s=back(part(u,0,.10))*(1-in3(part(u,.32,.42))); x.save(); x.translate(P_(215,865),1035); x.scale(s,s) if s>.01 else x.scale(.01,.01); x.set_line_width(26); x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_line_join(cairo.LINE_JOIN_ROUND); x.set_source_rgb(1,1,1); x.new_path()
                    if v: x.move_to(-52,4); x.line_to(-14,44); x.line_to(56,-42)
                    else: x.move_to(-44,-44); x.line_to(44,44); x.move_to(44,-44); x.line_to(-44,44)
                    x.stroke(); x.restore()
    else:
        u=t-4.5; X,Y,R=WX; p=lambda u:(X+np.sign(X-540)*(200+900*wv[0])*u,Y-(300+900*wv[1])*u+.5*5200*u*u); a,b=p(u); c,d=p(max(0,u-sh())); 
        if u<1.1: f.dots(a+ox,b+oy,R,1,c+ox,d+oy); x.save(); x.translate(DA+150+900*u,WY-900*u+.5*3800*u*u); x.rotate(9*u); x.set_source_rgb(1,1,1); rr(x,-145,-9,290,18,9); x.fill(); x.restore()
        g=inout(part(t,8.38,8.88)); 
        for i in range(NB):
            e=(t-BT[i])/.42
            if e<=0: continue
            e=back(min(1,e),1.1); X0,Y0=540+(b2[i]-.5)*900,2080+b3[i]*300; tx_,ty=BG[i]; w=math.sin(t*5.2-ty*.006+tx_*.003)*7*part(t,5.6,6.1); q=mix(1,285/1600,g); a,b=mix(X0,540+(tx_-540)*q,e),mix(Y0,mix(1000,620,g)+(ty-1000)*q+w*(1-g),e); droid(x,a,b,36*q,(1-min(1,e))*(b1[i]-.5)*2,i,WH)
        if g>.55: bolt_(x,540,mix(1000,620,g),mix(1600,285,g),WH,smooth(part(g,.55,1)))
        big_bolt(x,t,4.5,540,WY,1500,WH,.17); line(f,L3b,540,290,L3b.fit(P_(720,820)),t,5.1,8.3); fade(f,N3b,540,376,N3b.fit(P_(520,640)),t,5.5,8.3)

# ==================== 4. need a hand? ====================
XS,XB=(290,790) if EN else (790,290); T4a,D4=.5,3.2; RT=80/42
sS,sB,tS,tB=Pic(XS,1090,370),Pic(XB,1090,370),Pic(XS,560,370),Pic(XB,560,370)
lv4=np.argsort(np.argsort(py+o0*.16))/1620.; HELP=5.0
laB=T4a+lv4*D4; laS=T4a+lv4*D4*RT; late=laS>HELP; laH=HELP+.02+(lv4-lv4[late].min())/max(1e-6,np.ptp(lv4[late]))*.42
L4a=tx('انتهينا. نساعدك؟','We’re done. Need a hand?'); L4b=tx('على الرحب والسعة.','You’re welcome.'); NS=Line('SHAREit',AR(650)); M42=Line('42 MB/s',AR(500)); M80=Line('80 MB/s',AR(500))
N4=Line('Top speeds: SHAREit as advertised, Barq as we measured on two iPhones',AR(500)) if EN else Line([('كما يعلنها، وبرق كما قسناها بين آيفونين',AR(500)),(' ',AR(500)),('SHAREit',AR(500)),(' ',AR(500)),('السرعة القصوى:',AR(500))])
H4=[(.5,12),(4.25,7),(5.0,30),(5.95,6)]
def dots4(t,S,D,la,fl=.45,wide=26):
    X,Y=S.home(); A,B=D.home(); u=np.clip((t-la)/fl,0,1); e=ez(u); ar=np.sin(np.pi*u); z=u; bz=np.where(z<.44,-z/.44,np.where(z<.5,-1+2.2*(z-.44)/.06,1.2-1.2*(z-.5)/.5)); lane=S.cx+(o0-.5)*wide*2
    x=X+(A-X)*e; x=x+(lane+bz*34-x)*ar*.92; y=Y+(B-Y)*e; r0,r1=S.rad(),D.rad(); return x,y,np.where(u<=0,r0,np.where(u>=1,r1,2.6+4.2*o1**2))
def helped(t):
    X,Y=sS.home(); A,B=tS.home(); u=np.clip((t-laH)/.42,0,1); e=ez(u); ar=np.sin(np.pi*u); sg=1 if XB>XS else -1; x=X+(A-X)*e+sg*ar*(330+120*o0); y=Y+(B-Y)*e+ar*np.where(u<.5,60,-60)*(o1-.2); return x,y,np.where(u<=0,sS.rad(),np.where(u>=1,tS.rad(),3+5*o1**2))
def ad4(f,t):
    f.clear(0); x=f.x; ox,oy=sway(H4,t)
    if t>=8.5: endcard(f,t,8.5); return
    x.translate(ox,oy)
    for p in (tS,tB): rr(x,p.cx-p.w/2-14,p.cy-p.h/2-14,p.w+28,p.h+28,44); x.set_source_rgb(.30,.30,.30); x.set_line_width(4); x.stroke()
    NS.draw(x,XS,1415,60,WH); BW.draw(x,XB,P_(1410,1415),P_(80,66),WH); M42.draw(x,XS,P_(1504,1500),58,(.80,)*3); M80.draw(x,XB,P_(1504,1500),58,(.80,)*3); fade(f,N4,540,1580,N4.fit(P_(780,900)),t,.8,8.3,.52)
    if t<4.25: X,Y,R=dots4(t,sB,tB,laB); A,B,_=dots4(t-sh(),sB,tB,laB); f.dots(X+ox,Y+oy,R,1,A+ox,B+oy)
    else: tB.bloom(f,t,4.25,(ox,oy))
    def left(t):
        X,Y,R=dots4(t,sS,tS,laS)
        if t>HELP: a,b,c=helped(t); X,Y,R=np.where(late,a,X),np.where(late,b,Y),np.where(late,c,R)
        return X,Y,R
    if t<5.95: X,Y,R=left(t); A,B,_=left(t-sh()); f.dots(X+ox,Y+oy,R,1,A+ox,B+oy)
    else: tS.bloom(f,t,5.95,(ox,oy))
    big_bolt(x,t,HELP,XS,1130,2200,WH,.17); line(f,L4a,540,236,L4a.fit(P_(740,860)),t,4.3,6.1); line(f,L4b,540,236,L4b.fit(P_(700,640)),t,6.36)

# ==================== 5. too quick to catch ====================
TL=[(300,780,'SHAREit'),(780,780,'Quick Share'),(300,1250,'LocalSend')]; TW=440; TAP=[1.0,1.6,2.2]
if not EN: TL=[(1080-a,b,c) for a,b,c in TL]
TLN=[Line(c,AR(650)) for *_,c in TL]; HOME5=(780,1250) if EN else (300,1250)
L5a=tx('جرّبنا الكل.','We tried them all.'); L5b=tx('واحد لم نلحق به.','One, we couldn’t catch.')
def _tile(cx,cy): m=np.zeros((H,W),np.uint8); s=cairo.ImageSurface(cairo.FORMAT_A8,W,H,data=m,stride=W); x=cairo.Context(s); rr(x,cx-TW/2,cy-TW/2,TW,TW,80); x.fill(); s.flush(); return grid(m,22,.4)
TD=[_tile(a,b) for a,b,_ in TL]
TDg=[3.10,3.60,4.00,4.33,4.60,4.83,5.03,5.21,5.38]; PO=[HOME5,(300,760),(800,1050),(330,1330),(760,700),(260,1010),(820,1360),(420,690),(790,980),(540,980)]
if not EN: PO=[HOME5]+[(1080-a,b) for a,b in PO[1:]]
H5=[(q,10) for q in TAP]+[(6.0,22),(8.5,12)]
def tile5(t):
    p=PO[0]; k=-1
    for i,T in enumerate(TDg):
        if t>=T-.03: k=i
    if k<0: return p[0],p[1],None
    u=inout(part(t,TDg[k]-.03,TDg[k]+.08)); a,b=PO[k],PO[k+1]; return mix(a[0],b[0],u),mix(a[1],b[1],u),k
def finger(t):
    pts=[(0,540,2100),(.55,540,1700)]+[(T,*TL[i][:2]) for i,T in enumerate(TAP)]+[(T,*PO[i]) for i,T in enumerate(TDg)]+[(5.75,*(P_((300,1300),(780,1300))))]
    for a,b in zip(pts,pts[1:]):
        if a[0]<=t<b[0]: u=smooth(part(t,a[0]+(.10 if b[0]<3.2 else .03),b[0])); return mix(a[1],b[1],u),mix(a[2],b[2],u)
    return pts[-1][1:]
def ad5(f,t):
    if t>=8.75: f.clear(0); endcard(f,t,8.75); return
    f.clear(255); x=f.x; ox,oy=sway(H5,t); x.translate(ox,oy); line(f,L5a,540,380,L5a.fit(P_(560,760)),t,-1,5.85,BK); line(f,L5b,540,380,L5b.fit(P_(760,860)),t,6.15,8.5,BK)
    for i,((cx,cy,_),L,T) in enumerate(zip(TL,TLN,TAP)):
        wob=.012*math.sin(t*17+i*2.1)*(t>.3); pr=1-.07*part(t,T-.07,T)
        if t<T: x.save(); x.translate(cx,cy); x.rotate(wob); x.scale(pr,pr); rr(x,-TW/2,-TW/2,TW,TW,80); x.set_source_rgb(0,0,0); x.fill(); L.draw(x,0,18,min(72,L.fit(360)),WH); x.restore()
        elif t<T+1.1:
            X,Y,R=TD[i]; u=t-T; n=len(X); a,b=rnd(n,60+i),rnd(n,70+i); q=lambda u:(X+(X-cx)*(1.2+1.6*a)*u*(1-.3*u),Y+(Y-cy)*1.1*u-(260+700*b)*u+.5*5400*u*u); c,d=q(u); e,g=q(max(0,u-sh())); f.dots(c+ox,d+oy,R,1,e+ox,g+oy)
    X,Y,k=tile5(t); wob=.012*math.sin(t*17+5)*(t>.3)*(t<3); s=mix(1,.70,smooth(part(t,2.75,3.0))); s=mix(s,1.25,back(part(t,5.62,5.95),2.)); grow=in3(part(t,8.45,8.75))
    if k is not None:   # it leaves a stroke of lightning where it was
        for i in range(max(0,k-1),k+1):
            u=t-TDg[i]; a,b=PO[i],PO[i+1]
            if 0<=u<.17:
                dx,dy=b[0]-a[0],b[1]-a[1]; L_=math.hypot(dx,dy); nx,ny=-dy/L_,dx/L_; w=30*(1-u/.17); x.new_path(); x.move_to(*a); x.line_to(a[0]+dx*.56+nx*46,a[1]+dy*.56+ny*46); x.line_to(a[0]+dx*.46-nx*46,a[1]+dy*.46-ny*46); x.line_to(*b); x.set_line_width(w); x.set_line_join(cairo.LINE_JOIN_MITER); x.set_source_rgb(0,0,0); x.stroke()
    x.save(); x.translate(X,Y); x.rotate(wob); q=s+grow*8; x.scale(q,q); rr(x,-TW/2,-TW/2,TW,TW,80); x.set_source_rgb(0,0,0); x.fill(); a=1-grow*3
    if a>0: bolt_(x,0,-60,190,WH,a); BW.draw(x,0,P_(120,126),P_(96,80),WH,a)
    x.restore()
    fx,fy=finger(t); q=t-6.0
    if t>5.75: fx+=5*math.sin(t*70)*(t<6); 
    if q>0: d=P_(-1,1); fx+=d*2600*q; fy-=700*q-1800*q*q
    if t<6.8 and t>.05:
        tap=max([math.exp(-abs(t-T)*22) for T in TAP+TDg]); x.arc(fx,fy,62-16*tap,0,7); x.set_source_rgba(.52,.52,.52,.78); x.fill(); x.new_path()
        for T,p in zip(TDg,PO):
            u=t-T
            if 0<=u<.3: x.new_path(); x.arc(p[0],p[1],50+330*u,0,7); x.set_line_width(7*(1-u/.3)); x.set_source_rgba(.45,.45,.45,1-u/.3); x.stroke()

ADS={'1-ads':(12.0,ad1),'2-network':(12.5,ad2),'3-guest-list':(11.5,ad3),'4-need-a-hand':(11.0,ad4),'5-too-quick':(11.25,ad5)}
def frame(name,i,f,n=4):
    dur,fn=ADS[name]; t=i/FPS; _n[0]=n; acc=np.zeros((H,W,4),np.float32)
    for q in range(n):
        fn(f,min(t+q/n*SH,dur-1e-4)); f.x.identity_matrix(); f.x.new_path(); f.surf.flush(); cv2.accumulate(f.buf,acc)
    f.buf[:]=(acc/n+.5).astype(np.uint8); f.surf.mark_dirty(); return f.buf
if __name__=='__main__':
    name=[k for k in ADS if k[0]==sys.argv[2]][0]; ts=[float(a) for a in sys.argv[3:]]; f=Frame(); ims=[]
    for t in ts: im=cv2.resize(frame(name,round(t*FPS),f)[:,:,:3],(300,533),interpolation=cv2.INTER_AREA); cv2.putText(im,f'{t:.2f}',(6,526),0,.5,(0,140,255),1,cv2.LINE_AA); ims.append(im)
    c=8; r=-(-len(ims)//c); s=np.full((r*539,c*306,3),90,np.uint8)
    for k,im in enumerate(ims): s[(k//c)*539:(k//c)*539+533,(k%c)*306:(k%c)*306+300]=im
    cv2.imwrite(sys.argv[1],s)
