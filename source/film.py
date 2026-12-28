import sys; from kit import *
EN=os.environ.get('AD_LANG','ar')=='en'
FPS=60; END=29.0; SH=.5/FPS
WH=(1,1,1); BK=(0,0,0)
names=[Line('SHAREit',AR(700)),Line('Quick Share',AR(700)),Line('LocalSend',AR(700))]
band=Line('أسماء يعرفها الجميع'); barq=Line('برق',AR(650)); heard=Line('لم تسمع به بعد')
S1=Line('الشهرة لا تنقل الملفات'); S2=Line('برق ينقل الملفات')
two=Line('زرّان. لا أكثر.'); fast=Line('المشهد مُسرَّع',AR(500))
unit=Line('ميغابايت في الثانية، كحدّ أقصى',AR(500)); src1=Line([('App Store',AR(500)),(' ',AR(500)),('المصدر: صفحة التطبيق على',AR(500))]); src2=Line('قياسنا بين آيفونين، والسرعة تختلف حسب الجهاز',AR(500))
n42=Line('42',AR(700)); n80=Line('80',AR(700))
bila=[Line('بلا '+w) for w in ('كابل','إنترنت','حساب','إعلانات')]; illa=Line('إلا هذا.')
tag=Line('كل السرعة. بلا ضجّة.'); cta=Line([('App Store',AR(600)),(' ',AR(600)),('مجانًا على',AR(600))])
if EN:
    band=Line('Names everybody knows'); barq=Line('Barq',AR(650)); barqp=Line('Barq.',AR(650)); heard=Line("You haven’t heard of it yet")
    S1=Line("Fame doesn’t move files"); S2=Line('Barq moves files'); two=Line("Two buttons. That’s it."); fast=Line('Sped up',AR(500))
    unit=Line('megabytes per second, max',AR(500)); src1=Line('Source: its App Store page',AR(500)); src2=Line('Our test on two iPhones. Speed varies by device.',AR(500))
    bila=[Line('No '+w) for w in ('cable','internet','account','ads')]; illa=Line('Except this one.')
    tag=Line('All the speed. None of the noise.'); cta=Line('Free on the App Store',AR(600))

# ---------- earthquake ----------
HITS=[(0,7),(.5,7),(1,9),(1.5,9),(2,11),(2.25,11),(2.5,13),(2.75,15),(8.0,40),(9.0,26),(14.0,26),(14.5,28),(15.0,30),(15.5,46),(17.5,40),(18.0,16),(20.0,7),(21.5,9),(22.0,9),(22.5,9),(23.0,11)]
def shake(t):
    x=y=0.
    for i,(h,a) in enumerate(HITS):
        u=t-h
        if 0<=u<1.1:
            e=a*math.exp(-u*6.5); x+=e*math.sin(2*math.pi*15*u+i*2.1+.6); y+=e*math.sin(2*math.pi*19*u+i*1.3+1.5)
    return x,y

# ---------- 0.0 hype ----------
WALL=[(0,0,206),(1,1,190),(2,2,206),(2.25,0,170),(2.5,1,150),(2.625,2,150),(2.75,0,130),(2.875,1,130)]
def wall(x,t,col=WH):
    st,k,rh=[w for w in WALL if w[0]<=t+1e-6][-1]; L=names[k]; size=rh*.98; per=L.w*size+rh*.42
    beat=(t%.5) if t<2 else (t-st); z=1+.07*math.exp(-beat*13)
    x.save(); x.translate(540,960); x.scale(z,z); x.translate(-540,-960)
    n=int(1920/rh)+3; y0=960-(n//2)*rh
    for r in range(n):
        d=1 if r%2 else -1; v=(260+90*((r*7)%5))*d; off=(v*t+r*317)%per
        x.new_path()
        for q in range(-2,int(1080/per)+3):
            x.save(); x.translate(q*per+off,y0+r*rh+rh*.36); x.scale(size,size); L.path(x); x.restore()
        x.set_source_rgb(*col)
        if r%2 and t<2.25: x.set_line_width(6); x.stroke_preserve(); x.set_source_rgb(0,0,0); x.fill()
        else: x.fill()
    x.restore()
def bandbox(x,t,inv=False):
    a,b=(WH,BK) if not inv else (BK,WH)
    x.rectangle(-80,846,1240,212); x.set_source_rgb(*a); x.fill(); band.draw(x,540,984,band.fit(900),b)
def wallmask(t,with_band):
    f=Frame(0); wall(f.x,t); 
    if with_band: bandbox(f.x,t)
    f.surf.flush(); return f.buf[:,:,0].copy()
_wc={}
def scene_hype(f,t):
    f.clear(0); ox,oy=shake(t); f.x.translate(ox,oy)
    if t<2.25: wall(f.x,t); bandbox(f.x,t)
    else:
        cell=mix(13,30,part(t,2.25,2.95)); X,Y,R=grid(wallmask(t,t>=2.75),cell); f.dots(X+ox,Y+oy,R)
        if t<2.75: bandbox(f.x,t)

# ---------- 3.0 silence ----------
FX,FY,FR=grid(wallmask(2.99,True),30); NF=len(FX); fd=.02+.2*rnd(NF,1)+.1*(1-FY/H); fvx=(rnd(NF,2)-.5)*260
BS,BY=330,985
def dotspots(L,cx,y,size): return [(cx+a*size,y+b*size,r*size) for g in L.g for a,b,r in g.dots]
def order(L):  # ba first, then the two of qaf, right one first
    return sorted(range(len(L)),key=lambda i:-L[i][0])
T3=dotspots(barq,540,BY,BS); T3=[T3[i] for i in order(T3)]
keep=[int(np.argmin((FX-a)**2+(FY-b)**2)) for a,b in ((760,1330),(330,470),(200,760))]
keep_en=[int(np.argmin((FX-a)**2+(FY-b)**2)) for a,b in ((330,470),(700,330),(800,760))]
def three(f,t,targets,starts,lands,t0,col=None,sx=0,sy=0):
    X=[];Y=[];R=[];PX=[];PY=[]
    def pos(i,t):
        (x0,y0,r0),(x1,y1,r1)=starts[i],targets[i]; T=lands[i]; u=part(t,T-.34,T); e=in3(u)*.55+smooth(u)*.45
        x=mix(x0,x1,e)+math.sin(math.pi*u)*(60 if i%2 else -60); y=mix(y0,y1,e); q=t-T; r=mix(r0,r1,smooth(u))
        if q>0: r*=1+.35*math.exp(-q*14)*math.cos(q*38)
        return x,y,r
    for i in range(3):
        a=pos(i,t); b=pos(i,t-SH); X.append(a[0]+sx);Y.append(a[1]+sy);R.append(a[2]);PX.append(b[0]+sx);PY.append(b[1]+sy)
    f.dots(X,Y,R,1,PX,PY)
def body_in(f,L,cx,y,size,t,when,col):
    """Each letter is written from right to left at the moment its dot lands."""
    for g,T in zip(sorted(L.g,key=lambda g:-g.hi[0]),when):
        u=out3(part(t,T-.03,T+.2))
        if u<=0: continue
        x=f.x; x.save(); l=cx+g.lo[0]*size-4; r=cx+g.hi[0]*size+4; x.rectangle(mix(r,l,u),y-size*1.2,(r-l)*u,size*2.4); x.clip()
        L.draw(x,cx,y,size,col,1,[g],False); x.restore()
def rise(f,L,cx,y,size,t,T,col,d=.32,glyphs=None):
    """Comes up from behind its own baseline."""
    u=out5(part(t,T,T+d))
    if t<T: return
    x=f.x; x.save(); x.rectangle(-60,y-size*1.05,1200,size*1.62); x.clip(); L.draw(x,cx,y+(1-u)*size*1.5,size,col,1,glyphs); x.restore()
def ellipsis(f,t,cx,y,gap,r,starts,lands,T,end,sx=0):
    """Three dots land side by side, wait, and run together into one."""
    if t<T: three(f,t,[(cx-gap,y,r),(cx,y,r),(cx+gap,y,r)],starts,lands,0); return
    X=[];Y=[];PX=[];PY=[];u=part(t,T,T+.22)
    for q,(A,B) in ((t,(X,Y)),(t-SH,(PX,PY))):
        e=inout(part(q,T,T+.22))
        for i in range(3): A.append(mix(cx+(i-1)*gap,end[0],e)); B.append(mix(y,end[1],e)-math.sin(math.pi*e)*70*(i-1))
    if u<1: f.dots(X,Y,mix(r,end[2],smooth(u)),1,PX,PY)
    else: q=t-T-.22; f.dots([end[0]],[end[1]],end[2]*(1+.35*math.exp(-q*14)*math.cos(q*38)))
def scene_quiet_en(f,t):
    f.clear(255); u=np.maximum(0,t-3.0-fd); k=np.ones(NF,bool); k[keep]=False
    p=lambda u:(FX+fvx*u,FY+.5*8800*u*u); x,y=p(u); a,b=p(np.maximum(0,u-SH)); k&=(y<H+60); f.dots(x[k],y[k],FR[k],1,a[k],b[k])
    size=250; d=[(540+a*size,BY+b*size,r*size) for g in barqp.g for a,b,r in g.dots][0]; L=(3.5,3.75,4.0)
    ellipsis(f,t,540,BY-95,105,30,[(FX[i],FY[i],FR[i]) for i in keep_en],L,4.24,d)
    if t>=4.26: rise(f,barqp,540,BY,size,t,4.26,BK,.34,[g for g in barqp.g if g.cluster<4])
    rise(f,heard,540,1230,heard.fit(760),t,4.62,BK)
def scene_quiet(f,t):
    if EN: return scene_quiet_en(f,t)
    f.clear(255); u=np.maximum(0,t-3.0-fd); k=np.ones(NF,bool); k[keep]=False
    p=lambda u:(FX+fvx*u,FY+.5*8800*u*u); x,y=p(u); a,b=p(np.maximum(0,u-SH)); k&=(y<H+60)
    f.dots(x[k],y[k],FR[k],1,a[k],b[k])
    st=[(FX[i],FY[i],FR[i]) for i in keep]; L=(3.5,3.75,4.0)
    body_in(f,barq,540,BY,BS,t,L,BK); three(f,t,T3,st,L,3)
    rise(f,heard,540,1270,heard.fit(640),t,4.5,BK)

# ---------- 6.0 the sentence ----------
s1=S1.fit(885 if EN else 920); s2=S2.fit(930); SY=985
def cl_(L,a,b): return [g for g in L.g if a<=g.cluster<=b]
W1,W2,W3,W4=cl_(S1,0,5),cl_(S1,7,8),cl_(S1,10,13),cl_(S1,15,21)
if not EN: TA=[g for g in W3 if g.cluster==10][0]; YA=[g for g in S2.g if g.cluster==4][0]
else: W1,W2,W3,W4=cl_(S1,0,3),cl_(S1,5,11),cl_(S1,13,16),cl_(S1,18,22); ES_=[g for g in W2 if g.cluster==8][0]
RUIN=None
def ruin(L,glyphs,cx,y,size,cell,seed,ox=None,oy=None,power=1.):
    X,Y,R=grid(L.mask(cx,y,size,glyphs),cell,.3); n=len(X); ox=cx if ox is None else ox; oy=y if oy is None else oy
    dx,dy=X-ox,Y-oy; q=np.sqrt(dx*dx+dy*dy)+30; a,b=rnd(n,seed),rnd(n,seed+1)
    vx=dx/q*(120+620*a)*power+(b-.5)*260; vy=dy/q*(80+300*a)*power-(140+620*b)*power; return X,Y,R,vx,vy,rnd(n,seed+2)
def fall(f,P,u,g=4600,sx=0,sy=0,shrink=0.):
    if u<0: return
    X,Y,R,vx,vy,z=P; p=lambda u:(X+vx*u*(1-.25*u),Y+vy*u+.5*g*u*u); x,y=p(u); a,b=p(max(0,u-SH)); k=y<H+50
    f.dots(x[k]+sx,y[k]+sy,R[k]*(1-shrink*u),1,a[k]+sx,b[k]+sy)
def scene_line(f,t):
    f.clear(255); x=f.x; z=1+.045*smooth(part(t,6.2,8)); tr=part(t,6.95,8)**2
    x.save(); x.translate(540,960); x.scale(z,z); x.translate(-540,-960)
    n=0
    for w,T in ((W1,6.0),(W2+W3,6.18),(W4,6.36)):
        for g in w:
            n+=1; j=lambda s,a: a*math.sin(t*2*math.pi*(23+n%5)+s*1.7+n*2.3)
            q=(j(0,2.6*tr),j(1,3.4*tr)); x.save(); x.rectangle(-60,SY-s1*1.15,1200,s1*1.75); x.clip(); up=(1-out5(part(t,T,T+.32)))*s1*1.5
            S1.draw(x,540+q[0],SY+up+q[1],s1,BK,1,[g],False)
            for m,(a,b,r) in enumerate(g.dots):   # the dots feel it first
                e=part(t,6.9,7.9)**1.5*11; x.new_path(); x.arc(540+a*s1+j(m*3+2,e*.6),SY+up+b*s1-abs(j(m*3+5,e)),r*s1,0,7); x.set_source_rgb(0,0,0); x.fill()
            x.restore()
    x.restore()
def big_bolt(x,t,T,tipx,tipy,side,col=WH,life=.2):
    u=t-T
    if not 0<=u<life: return
    q=1-out3(part(u,life*.45,life))
    if q<.004: return
    x.save(); x.translate(tipx,tipy); x.scale(q,1); x.new_path()
    for i,(p,r) in enumerate(BOLT): (x.line_to if i else x.move_to)((p-9.5)/24*side,(r-22)/24*side)
    x.close_path(); x.set_source_rgb(*col); x.fill(); x.restore()
def scene_strike_en(f,t):
    """Fame doesn't move files. The s of "doesn't" survives and carries itself over: Barq moves files."""
    global RUIN
    f.clear(0); ox,oy=shake(t); x=f.x; x.translate(ox,oy); u=t-8.0; zz=1.045; a1=s1*zz; y1=960+(SY-960)*zz
    rest=[g for g in W2 if g is not ES_]; tipx=540+(W2[0].lo[0]+W2[-1].hi[0])/2*a1
    if RUIN is None: RUIN=ruin(S1,W1+rest,540,y1,a1,7.5,11,tipx,y1-20)
    big_bolt(x,t,8.0,tipx,y1-30,2350); fall(f,RUIN,u-.035,g=7600,sx=ox,sy=oy)
    if u<.035: S1.draw(x,540,y1,a1,WH,1,W1+rest)
    m2={g.cluster:g for g in S2.g}; dim=1-.62*smooth(part(t,8.3,8.5))*(1-part(t,8.96,9.02)); m=out5(part(t,8.92,9.30)); size=mix(a1,s2,m); y=mix(y1,SY+8,m)
    e1=W3[-1]; e2=m2[8]; room=inout(part(t,8.60,8.88)); base=540+e1.lo[0]*a1
    for g in W3+W4:
        h=m2[g.cluster-8 if g.cluster<17 else g.cluster-7]; l1=540+g.lo[0]*a1
        if g.cluster>17: l1=mix(l1,base+(h.lo[0]-e2.lo[0])*a1,room)
        X=mix(l1,540+h.lo[0]*s2,m)-g.lo[0]*size; S1.draw(x,X,y,size,(dim,)*3,1,[g])
    v=part(t,8.46,8.90); e=inout(v); s_=m2[9]; l0=540+ES_.lo[0]*a1; l1=base+(s_.lo[0]-e2.lo[0])*a1; X=mix(mix(l0,l1,e),540+s_.lo[0]*s2,m); arc=math.sin(math.pi*e); q=t-8.90; b=9*math.exp(-q*12)*abs(math.sin(q*26)) if q>0 else 0
    k=size*(1+.75*arc); w=(ES_.hi[0]-ES_.lo[0]); cx=X+w*size/2; x.save(); x.translate(cx,y-arc*150-b-.26*size); x.rotate(2*math.pi*e*1.0); x.translate(-w*k/2,.26*k); x.scale(k,k); x.translate(-ES_.lo[0],0); x.new_path(); S1.path(x,[ES_]); x.set_source_rgb(1,1,1); x.fill(); x.restore()
    if t>=8.90:
        e=in3(part(t,8.90,9.0)); q=t-9.0; dy=(1-e)*-620+(7*math.exp(-q*11)*math.sin(q*42) if q>0 else 0); S2.draw(x,540,SY+8+dy,s2,WH,1,cl_(S2,0,3))
def scene_strike(f,t):
    if EN: return scene_strike_en(f,t)
    global RUIN
    f.clear(0); ox,oy=shake(t); x=f.x; x.translate(ox,oy); u=t-8.0; zz=1.045
    # pose of the old line at the end of the push
    a1=s1*zz; y1=960+(SY-960)*zz; tipx=540+(W2[0].lo[0]+W2[-1].hi[0])/2*a1
    if RUIN is None: RUIN=ruin(S1,W1+W2,540,y1,a1,8.5,11,tipx,y1-20)
    big_bolt(x,t,8.0,tipx,y1-30,2350)
    fall(f,RUIN,u-.035,g=7600,sx=ox,sy=oy)
    if u<.035: S1.draw(x,540,y1,a1,WH,1,W1+W2)
    m=out5(part(t,8.92,9.30)); size=mix(a1,s2,m); y=mix(y1,SY+8,m)
    m2={g.cluster:g for g in S2.g}; dim=1-.62*smooth(part(t,8.3,8.5))*(1-part(t,8.96,9.02))
    def at(g,L2g): return mix(540+g.lo[0]*a1,540+L2g.lo[0]*s2,m)
    for g in W3+W4:
        h=m2[g.cluster-6]; X=at(g,h)-g.lo[0]*size if g is not TA else mix(540+g.lo[0]*a1,540+min(c[1] for q in h.body for c in q)*s2-.0,m)-g.lo[0]*size
        S1.draw(x,X,y,size,(dim,)*3,1,[g],g is not TA)
    # the two dots cross from above the tooth to below it: "tanqul" becomes "yanqul"
    hx=[];hy=[];hr=[];qx=[];qy=[]
    A=sorted(TA.dots,key=lambda d:-d[0]); B=sorted(YA.dots,key=lambda d:-d[0])
    def pos(i,t):
        T0=8.48+.07*i; v=part(t,T0,T0+.42); e=inout(v); mm=out5(part(t,8.92,9.30)); xa,ya=540+A[i][0]*a1,y1+A[i][1]*a1; xb,yb=540+B[i][0]*s2,SY+8+B[i][1]*s2
        ax=mix(xa,540+(TA.lo[0]-YA.lo[0]+B[i][0])*a1,e); ay=mix(ya,y1+B[i][1]*a1,e); arc=math.sin(math.pi*e); big=1+1.15*math.sin(math.pi*v); q=t-T0-.42; b=(9*math.exp(-q*12)*abs(math.sin(q*26)) if q>0 else 0)
        return mix(ax+arc*(92+34*i),xb,mm),mix(ay-math.sin(math.pi*min(1,v*2))*30*(v<.5),yb,mm)+b,big
    for i in range(2):
        a=pos(i,t);b=pos(i,t-SH); hx.append(a[0]+ox);hy.append(a[1]+oy);qx.append(b[0]+ox);qy.append(b[1]+oy);hr.append(TA.dots[0][2]*size*a[2])
    f.dots(hx,hy,hr,1,qx,qy)
    if t>=8.90:
        e=in3(part(t,8.90,9.0)); q=t-9.0; dy=(1-e)*-620+(7*math.exp(-q*11)*math.sin(q*42) if q>0 else 0)
        S2.draw(x,540,SY+8+dy,s2,WH,1,cl_(S2,0,2))

# ---------- 10.0 the app ----------
SHOT='/home/claude/barq/store/screenshots/%s/6.9/'%('en-US' if EN else 'ar-SA')
def shot(n): return cv2.imread(SHOT+n+'.jpg')
PW=800; K=PW/1086; PT=1027/440*K     # film pixels per store pixel, and per point of the phone's screen
_a=shot('2-progress'); _gray=_a.max(2)
def rowmask(m):
    o=np.zeros(m.shape,np.uint8)
    for y in range(m.shape[0]):
        q=np.where(m[y])[0]
        if len(q)>2: o[y,q[0]:q[-1]+1]=255
    return o
PHONE=(117,737,1203,2868); SCR=(147,766,1174,2868)
_body=rowmask(_gray>22); _body[:PHONE[1]]=0; _body[1700:,:]=0; _e=np.where(_body[1500])[0]; _body[1700:,_e[0]:_e[-1]+1]=255
_scr=rowmask((_gray>200)&(np.arange(1320)[None]>140)&(np.arange(1320)[None]<1182)); _scr[:SCR[1]]=0; _scr[1200:]=0; _e=np.where(_scr[1150])[0]; _scr[1200:,_e[0]:_e[-1]+1]=255
_scrmask0=cv2.resize(_scr[2000:2010,117:1203],(PW,1),interpolation=cv2.INTER_AREA)[0]
def cut(a,top=0):
    p=np.where(_scr[...,None]>127,a,_a); p[(_body>0)&(_scr==0)]=p[1500,130]; q=np.dstack([p,_body])[737:2868,117:1203]
    h=round(q.shape[0]*K); q=cv2.resize(q,(PW,h),interpolation=cv2.INTER_AREA); q=np.concatenate([q,np.repeat(np.where((_scrmask0>127)[None,:,None],255,q[h-40:h-39]),70,0)]); q[...,:3]=(q[...,:3].astype(np.uint16)*q[...,3:]//255).astype(np.uint8); return np.ascontiguousarray(q)
home,who,done=shot('1-home'),shot('3-who'),shot('6-done')
blank=done.copy(); blank[900:,147:1175]=255
wait=blank.copy(); wait[2560:]=_a[2560:]                      # the Stop button
speed=_a[2428:2512,350:592] if EN else _a[2428:2512,682:930].copy()                          # "74.6 MB/s" exactly as the app writes it
PIC=(313,1164,695,868)
def toimg(q): 
    s=cairo.ImageSurface(cairo.FORMAT_ARGB32,q.shape[1],q.shape[0],data=q,stride=q.shape[1]*4); s._keep=q; return s
P_home,P_who,P_wait,P_done=map(toimg,map(cut,(home,who,wait,done)))
_scrmask=cv2.resize(_scr[737:2868,117:1203],(PW,round(2131*K)),interpolation=cv2.INTER_AREA); _scrmask=np.concatenate([_scrmask,np.repeat(_scrmask[-4:-3],70,0)])
def flat(a):
    q=cv2.resize(np.dstack([a,np.full(a.shape[:2],255,np.uint8)])[737:2868,117:1203],(PW,round(2131*K)),interpolation=cv2.INTER_AREA); q=np.concatenate([q,np.full((70,PW,4),255,np.uint8)]); return toimg(np.ascontiguousarray(q))
F_home,F_who,F_wait=map(flat,(home,who,wait))
_ms=np.zeros((_scrmask.shape[0],(PW+3)//4*4),np.uint8); _ms[:,:PW]=_scrmask; SMASK=cairo.ImageSurface(cairo.FORMAT_A8,PW,_ms.shape[0],data=_ms,stride=_ms.shape[1])
def pt(x,y): return (x-117)*K,(y-737)*K                      # store pixel -> phone pixel
SX,SY0=pt(147,766); SW=1027*K; SHh=P_home.get_height()-SY0
def put(x,img,px,py,dx=0,z=1.,dim=0):
    x.save(); x.translate(px,py); x.scale(z,z)
    if dx: 
        x.rectangle(SX,SY0,SW,SHh); x.clip()
    x.translate(dx,0); x.set_source_surface(img,0,0); x.get_source().set_filter(cairo.FILTER_BILINEAR); x.paint(); x.restore()
# the picture Barq itself ships for its screenshots, redrawn from PosterSample.swift
def kite(w,h):
    s=cairo.ImageSurface(cairo.FORMAT_RGB24,w,h); x=cairo.Context(s); x.scale(w/576,h/720); C=lambda v:((v>>16&255)/255,(v>>8&255)/255,(v&255)/255)
    def grad(cs,st,a,b):
        g=cairo.LinearGradient(0,a,0,b); [g.add_color_stop_rgb(p,*C(c)) for c,p in zip(cs,st)]; x.rectangle(0,a,576,b-a); x.set_source(g); x.fill()
    def poly(c,p): [(x.line_to if i else x.move_to)(*q) for i,q in enumerate(p)]; x.close_path(); x.set_source_rgb(*C(c)); x.fill()
    def disc(c,a,b,r): x.arc(a,b,r,0,7); x.set_source_rgb(*C(c)); x.fill()
    grad([0x1b3a78,0xd9647a,0xffb35c,0xffe2a0],[0,.45,.85,1],0,462); disc(0xfff6d8,395,402,64); grad([0xe58a5e,0x3f6f97,0x12325c],[0,.3,1],462,720)
    x.set_source_rgb(*C(0xffeebd))
    for i in range(9): q=100-i*8; x.rectangle(395-q/2+(14 if i%2 else -10),476+i*17,q,6); x.fill()
    N=0x0d1a30; x.set_source_rgb(*C(N)); x.move_to(0,640); x.curve_to(140,596,250,650,400,664); x.line_to(576,684); x.line_to(576,720); x.line_to(0,720); x.fill(); disc(N,128,520,19)
    poly(N,[(108,545),(150,545),(154,600),(146,662),(131,662),(129,606),(120,662),(104,662),(103,600)])
    x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_source_rgb(*C(N)); x.set_line_width(11); x.move_to(143,552); x.line_to(184,512); x.stroke()
    x.set_line_width(2.5); x.move_to(184,512); x.curve_to(184+2/3*116,512-2/3*102,318-2/3*18,250+2/3*160,318,250); x.stroke()
    x.set_source_rgb(1,1,1); x.set_line_width(7); x.move_to(292,262); x.curve_to(250,300,300,330,262,372); x.stroke()
    x.translate(320,170); x.rotate(.3); poly(0xffffff,[(0,-18),(78,-18),(0,96)]); poly(0xff5a36,[(0,-118),(78,-18),(0,-18)]); poly(0xffd23f,[(0,-118),(-78,-18),(0,-18)]); poly(0x2f7de1,[(0,96),(-78,-18),(0,-18)])
    s.flush(); return s
KITE=kite(960,1200)
_k=np.frombuffer(KITE.get_data(),np.uint8).reshape(1200,960,4)[:,:,2::-1]
# Poster.sample, as in the app: 36 by 45 staggered dots, dark ones big
_s=cv2.resize(_k,(36,45),interpolation=cv2.INTER_AREA).astype(np.float32)/255
_r,_c=np.mgrid[0:45,0:36]; px=((_c+np.where(_r%2==0,.25,.75))/36).ravel(); py=((_r+.5)/45).ravel(); COL=_s.reshape(-1,3)
_l=COL@np.array([.3,.59,.11]); LI=(_l-_l.min())/(_l.max()-_l.min()); MID=np.sqrt((px-.5)**2+(py-.5)**2*1.5625)
_h=lambda n:(lambda v:v-np.floor(v))(np.sin(n*127.1+11.7)*43758.5453)
o0=_h(np.arange(1620.)); o1=_h(np.arange(1620.)+5000)
leave=np.argsort(np.argsort(py+o0*.16)); land=np.argsort(np.argsort(-py-o1*.16))
FLY=.475
def pbolt(y,top):
    v=np.clip(y/top,0,1); return np.where(v<.44,-20*v/.44,np.where(v<.5,-20+44*(v-.44)/.06,24-56*(v-.5)/.5))
def ez(t): t=np.clip(t,0,1); return t*t*(3-2*t)
def crowd(t,launch,sending,wob=0.):
    """dotVertex from the app, in points of a 440 point wide screen."""
    zoom=440/390; pw=PIC[2]/1027*440; ph=PIC[3]/1027*440; ox=(PIC[0]-147)/1027*440; oy=(PIC[1]-766)/1027*440; cell=pw/36
    hx,hy=ox+px*pw,oy+py*ph; size=np.maximum(.7*zoom,np.sqrt(1-LI)*cell*.62); speck=(1.5+o1*2.6)*zoom; k=(t-launch)/FLY; q=np.clip(k,0,1)
    if sending: y=hy+(-14-hy)*q*q; path=220+pbolt(y,oy)*zoom+(o0-.5)*(20+34*np.clip(y/oy,0,1))*zoom; x=hx+(path-hx)*ez(q*1.7); r=size+(speck-size)*ez(q); r=np.where(k>=1,0,r)
    else: y=-14+(hy+14)*(1-(1-q)**3); path=220+pbolt(y,oy)*zoom+(o0-.5)*(20+34*np.clip(y/oy,0,1))*zoom; x=path+(hx-path)*ez((q-.25)/.75); r=speck+(size-speck)*ez(q); r=np.where(k<=0,0,r)
    return x,y,r,(k>0 if sending else k<1),hx,hy,cell
def river(t,rate,v,t0,t1,seed):
    n=int((t1-t0)*rate); e=t0+(np.arange(n)+rnd(n,seed))/rate; return e,v*(t-e),rnd(n,seed+1),rnd(n,seed+2)
RV=3400.; D0,D1=1150.,4650.
def rx(d,j):
    v=1-np.clip((d-D0)/(D1-D0),0,1); b=np.where(v<.44,-20*v/.44,np.where(v<.5,-20+44*(v-.44)/.06,24-56*(v-.5)/.5)); a=ez(d/D0); 
    return b*9.2*a+(j-.5)*(36+205*a)
def stream(f,t,dc,z,ox,oy,holes=None):
    e,d,j,q=river(t,820,RV,11.95,16.2,50); m=(d>0)&(960-(d-dc)*z>-60)&(960-(d-dc)*z<1980)&(np.arange(len(d))%1==0); d,j,q=d[m],j[m],q[m]; r=(2.6+q**2*8.2)*(1+.6*ez(d/D0))*(.35+.65*z)
    dp=d-RV*SH*.62; f.dots(540+rx(d,j)*z+ox,960-(d-dc)*z+oy,r,1,540+rx(dp,j)*z+ox,960-(dp-dc)*z+oy)
def camera(t):
    d=-608.; z=1.
    d=mix(d,1750,smooth(part(t,13.05,14.0))**1.6 if t<14 else 1); d=mix(d,2900,inout(part(t,14.24,14.5))); d=mix(d,4050,inout(part(t,14.74,15.0)))
    u=inout(part(t,15.2,15.5)); return mix(d,2900,u),mix(z,.62,u)
def pct(f,v,cx,y,a=1.):
    L=Line(f'{v}%',UI(800),ar=False) if v not in _pc else _pc[v]; _pc[v]=L; L.draw(f.x,cx,y,92*K*2.334/2.334*1.42,BK,a)
_pc={}
def screen_dots(f,X,Y,R,PX,PY,phx,phy,hole=True):
    f.surf.flush(); f.mask[:]=0
_isl=(499/1,766)
def scene_app(f,t,river_too=True):
    f.clear(0); ox,oy=shake(t); x=f.x; dc,z=camera(t); top=960+dc+oy; left=540-PW/2+ox
    if top<1960:
        a=out3(part(t,10.0,10.35)); zz=1+.05*(1-a) if t<10.5 else 1
        u1=out5(part(t,10.62,10.98)); u2=out5(part(t,11.12,11.40))
        def scr(): 
            if u2>=1: put(x,P_wait,left,top); return
            if u1<=0: put(x,P_home,540-PW/2*zz+ox,top+(1-zz)*400,0,zz); press(P_home,(193,1112,934,777),10.46)
            elif u1<1: slide(F_home,F_who,u1)
            elif u2<=0: put(x,P_who,left,top); press(P_who,(752,1424,302,302) if EN else (268,1424,302,302),10.98)
            else: slide(F_who,F_wait,u2)
        def slide(a,b,u):   # iOS push, right to left script: the new screen comes from the left
            dr=-1 if EN else 1; put(x,P_wait,left,top); x.push_group(); x.set_source_surface(a,left+dr*u*SW*.3,top); x.paint(); x.set_source_rgba(0,0,0,.12*u); x.paint()
            x.rectangle(left+SX-dr*(1-u)*SW,top,SW,1700); x.clip(); x.set_source_surface(b,left-dr*(1-u)*SW,top); x.paint(); x.pop_group_to_source(); x.mask_surface(SMASK,left,top)
        def press(img,rc,T):   # PressStyle: 0.96 and back
            q=part(t,T,T+.07)-part(t,T+.1,T+.2)
            if q>0:
                rx_,ry=pt(rc[0],rc[1]); w,h=rc[2]*K,rc[3]*K; x.save(); x.rectangle(left+rx_,top+ry,w,h); x.clip(); x.set_source_rgb(1,1,1); x.paint(); cx,cy=left+rx_+w/2,top+ry+h/2; s=1-.05*q
                x.translate(cx,cy); x.scale(s,s); x.translate(-cx,-cy); x.set_source_surface(img,left,top); x.paint(); x.restore()
        scr()
        if t<11.12:   # fingertip
            for (fx,fy,T) in ((660,1500,10.46),(903 if EN else 419,1575,10.98)):
                q=smooth(part(t,T-.16,T-.02))*(1-smooth(part(t,T+.12,T+.26)))
                if q>0: a,b=pt(fx,fy); x.arc(left+a,top+b,46*mix(1.5,1,q),0,7); x.set_source_rgba(.55,.55,.55,.62*q); x.fill()
        if u2>0:
            sl=0 if u2>=1 else (1 if EN else -1)*(1-u2)*SW; prog=part(t,11.62,12.95); v=int(prog*100)
            x.save(); x.rectangle(left+SX,top,SW,1700); x.clip(); x.translate(sl,0)
            cx=left+PW/2; pct(f,v,cx,top+pt(0,2413)[1]); a,b=pt(820,2428)
            if t>=11.62: x.set_source_surface(SPEED,cx-SPEED.get_width()/2,top+b); x.paint()
            x.restore()
            launch=np.where(leave<prog*1620,11.62+(leave/1620)*1.33,1e9); X,Y,R,away,hx,hy,cell=crowd(t,launch,True); XP,YP,*_=crowd(t-SH,launch,True)
            gx=lambda q:left+SX+q*PT+sl; gy=lambda q:top+SY0+q*PT
            beat=1+.10*np.sin(6.2832*((t-11)*.55*2+py*1.1)) if t<11.62 else 1
            clipl=left+SX if sl else -9e9; m=(gx(X)>clipl)&(R>0)&(gx(X)<(left+SX+SW if sl else 9e9))
            f.dots(gx(X)[m],gy(Y)[m],(R*PT*beat*1.0)[m],1,gx(XP)[m],gy(YP)[m]); f.dots(gx(hx)[away],gy(hy)[away],.95*PT,.22)
            # keep the camera island black
            a,b=pt(517,797); c,d=pt(805,881); x.new_path(); rr(x,left+a-2,top+b-2,c-a+4,d-b+4,(d-b)/2+2); x.set_source_rgb(0,0,0); x.fill()
            if 11.5<=t<11.60:  # the app's own strike: the screen turns dark and the bolt lands on the picture
                m=_scrmask; y0=int(round(top)); x0=int(round(left)); f.surf.flush(); reg=f.buf[y0:min(H,y0+m.shape[0]),x0:x0+PW,:3]; mm=m[:reg.shape[0]]>127; reg[mm]=255-reg[mm].max(1,keepdims=True); f.surf.mark_dirty()
                a,b=pt(660,1164); big_bolt(x,t,11.5,left+a,top+b,470*1.1,WH,.1)
    if t<11.15: 
        rise(f,two,540,228,two.fit(700 if EN else 520),t,10.12,WH) if t<10.98 else two.draw(x,540+ox,228+oy,two.fit(700 if EN else 520),WH)
    if t>12.0 and top<1900: fast.draw(x,(215 if EN else 250)+ox,top-62,36,(.62,.62,.62),smooth(part(t,12.0,12.2)))
    if t>11.9 and river_too: stream(f,t,dc,z,ox,oy)
def rr(x,a,b,w,h,r):
    x.new_sub_path(); x.arc(a+w-r,b+r,r,-math.pi/2,0); x.arc(a+w-r,b+h-r,r,0,math.pi/2); x.arc(a+r,b+h-r,r,math.pi/2,math.pi); x.arc(a+r,b+r,r,math.pi,1.5*math.pi); x.close_path()
def _speed():
    q=cv2.resize(speed,None,fx=K,fy=K,interpolation=cv2.INTER_AREA); a=255-q.min(2); xs=np.where((a>40).any(0))[0]; q,a=q[:,xs[0]:xs[-1]+1],a[:,xs[0]:xs[-1]+1]; o=np.dstack([(np.full_like(q,0)),a]); g=140
    aa=np.clip(a.astype(np.float32)/ (255-138),0,1); o=np.dstack([(np.stack([aa*138]*3,2)).astype(np.uint8),(aa*255).astype(np.uint8)]); return toimg(np.ascontiguousarray(o))
SPEED=_speed()

# ---------- 14.0 the giants ----------
ND=[1750,2900,4050]; NM=[names[2],names[1],names[0]]; NT=[14.0,14.5,15.0]
def scene_giants(f,t):
    scene_app(f,t,False) if t<13.99 else f.clear(0)
    ox,oy=shake(t); x=f.x; dc,z=camera(t); 
    if t>=13.99: x.identity_matrix()
    for i,(L,d,T) in enumerate(zip(NM,ND,NT)):
        y=960-(d-dc)*z
        if not -300<y<2220: continue
        size=L.fit(930)*z; cap=.35*size
        for n,g in enumerate(L.g):
            a=rnd(8,900+i*40+n)*2-1; dx=dy=ro=0.
            for (h,p) in ((T,1.),(15.5,1.25)):
                u=t-h
                if u>=0:
                    e=math.exp(-u*5.2); w=2*math.pi*(9+3*abs(a[3])); dx+=p*z*(34*a[0]*e*math.cos(w*u)+10*a[4]*(1-e)); dy+=p*z*(46*a[1]*e*math.cos(w*u*.9+a[5])+13*a[6]*(1-e)); ro+=p*(.17*a[2]*e*math.cos(w*u*.8)+.05*a[7]*(1-e))
            if t>=T: dx+=2.2*z*math.sin(t*140+n*2); dy+=2.6*z*math.sin(t*163+n*3.1)
            cx=(g.lo[0]+g.hi[0])/2*size
            x.save(); x.translate(540+cx+dx+ox,y+dy+oy); x.rotate(ro); x.translate(-cx,cap); x.scale(size,size); x.new_path(); L.path(x,[g]); x.set_source_rgb(1,1,1); x.fill(); x.restore()
        # chips knocked off the letters
        X,Y,R,vx,vy,q=CH[i]
        for h,sd in ((T,0),(15.5,1)):
            u=t-h
            if 0<=u<1.2:
                k=slice(sd,None,2); p=lambda u:(X[k]*z+vx[k]*z*u*(1.7 if sd else 1.2),Y[k]*z+vy[k]*z*u*1.3+.5*3600*z*u*u); a,b=p(u); c,e=p(max(0,u-SH)); f.dots(540+a+ox,y+b+oy,R[k]*z*1.15,1,540+c+ox,y+e+oy)
    stream(f,t,dc,z,ox,oy)
def _chips(L,seed):
    s=L.fit(930); X,Y,R=grid(L.mask(540,960+.35*s,s),17,.4); k=rnd(len(X),seed)<.42; X,Y,R=X[k]-540,Y[k]-960,R[k]; n=len(X); a,b=rnd(n,seed+1),rnd(n,seed+2); return X,Y,R,np.sign(X)*(100+520*a),-(200+700*b),a
CH=[_chips(L,300+7*i) for i,L in enumerate(NM)]

# ---------- 16.0 the number ----------
NY=960
def digits(L,size,cell): 
    X,Y,R=grid(L.mask(540,NY+.35*size,size),cell,.45,full=.5); return X,Y,R
A42=digits(n42,470,23); A80=digits(n80,660,23); S80=660
M=max(len(A42[0]),len(A80[0])); ia=np.random.default_rng(4).permutation(M)%len(A42[0]); ib=np.arange(M)%len(A80[0])
_o=np.argsort(A80[0]+A80[1]*.2); ib=_o[ib]; ia=np.sort(ia); ia=np.argsort(A42[0]+A42[1]*.2)[ia]
g1,g2,g3=rnd(M,70),rnd(M,71),rnd(M,72)
def numpos(t):
    x0=540+(g1-.5)*230-90; y0=2050+g2*300; T=16.02+.26*g3; u=np.clip((t-T)/.30,0,1); e=1-(1-u)**3; X,Y=A42[0][ia],A42[1][ia]; bx=np.sin(np.pi*e)*(np.where(e<.5,-1,1))*90*(1-e)
    x=x0+(X-x0)*ez(u*1.1)+bx; y=y0+(Y-y0)*e; r=np.where(u>0,mix(6,1,0)+0*e+(A42[2][ia]-6)*e,0)
    if t>=17.5:
        T=17.5+.10*g2; u=np.clip((t-T)/.40,0,1); e=1-(1-u)**4; X2,Y2=A80[0][ib],A80[1][ib]; dx,dy=X-540,Y-NY; q=np.sqrt(dx*dx+dy*dy)+40; bump=np.sin(np.pi*np.clip(u*1.05,0,1))**1.0*(1-u)
        x=X+(X2-X)*e+dx/q*bump*560*(.4+g1)-dy/q*bump*330; y=Y+(Y2-Y)*e+dy/q*bump*560*(.4+g1)+dx/q*bump*330; r=A42[2][ia]+(A80[2][ib]*(1+.22*ez((t-17.92)/.1))-A42[2][ia])*e
    return x,y,r
NAME_Y,UNIT_Y,SRC_Y=640,1290,1372; RN=None
def scene_number(f,t):
    global RN
    f.clear(0); ox,oy=shake(t); x=f.x; x.translate(ox,oy)
    if RN is None: RN=ruin(names[0],None,540,NAME_Y,96,8.5,411,540,NAME_Y+200)
    big_bolt(x,t,17.5,540,NY-40,2300,WH,.13)
    if t<17.53: rise(f,names[0],540,NAME_Y,96,t,16.1,WH)
    else: fall(f,RN,t-17.53,g=7800,sx=ox,sy=oy)
    if t>=17.66:
        e=in3(part(t,17.66,17.75)); q=t-17.75; barq.draw(x,540,NAME_Y-(28 if EN else 40)-(1-e)*500+(6*math.exp(-q*11)*math.sin(q*42) if q>0 else 0),118 if EN else 150,WH)
    rise(f,unit,540,UNIT_Y,unit.fit(800),t,16.2,WH)
    if t<17.5: rise(f,src1,540,SRC_Y,34,t,16.35,(.58,.58,.58))
    else: rise(f,src2,540,SRC_Y,34,t,17.8,(.58,.58,.58))
    X,Y,R=numpos(t); XP,YP,_=numpos(t-SH) if not 17.5<=t<17.51 else (X,Y,R)
    s=smooth(part(t,17.98,18.05))
    if s<1: f.dots(X+ox,Y+oy,R,1,XP+ox,YP+oy)
    if s>0: 
        if s<1: f.surf.flush()
        n80.draw(x,540,NY+.35*S80,S80,WH,s)

# ---------- 18.98 it arrives ----------
KS=None
def scene_done(f,t):
    f.clear(0); ox,oy=shake(t); x=f.x; z=1+.035*smooth(part(t,19,21.5)); top=352+oy; left=540-PW/2+ox
    x.translate(540,900); x.scale(z,z); x.translate(-540,-900)
    tr=lambda X,Y:((X-540)*z+540,(Y-900)*z+900)
    R0=20.0; rv=t>=R0
    put(x,P_done if rv else P_wait,left,top)
    a,b=pt(PIC[0]-12,PIC[1]-12); x.rectangle(left+a,top+b,(PIC[2]+24)*K,(PIC[3]+24)*K); x.set_source_rgb(1,1,1); x.fill()
    prog=part(t,18.75,19.5); cx=left+PW/2
    launch=np.where(land<=prog*1620,18.75+(land/1620)*.75,1e9)
    if not rv: 
        pct(f,int(round(100*part(t,18.9,19.95))),cx,top+pt(0,2413)[1]); a_,b_=pt(820,2428); x.set_source_surface(SPEED,cx-SPEED.get_width()/2,top+b_); x.paint()
    X,Y,R,away,hx,hy,cell=crowd(t,launch,False); XP,YP,*_=crowd(t-SH,launch,False)
    gx=lambda q:left+SX+q*PT; gy=lambda q:top+SY0+q*PT
    if not rv:
        m=R>0; f.dots(*tr(gx(X)[m],gy(Y)[m]),R[m]*PT*z,1,*tr(gx(XP)[m],gy(YP)[m])); f.dots(*tr(gx(hx)[away],gy(hy)[away]),.95*PT*z,.22)
        a,b=pt(517,797); c,d=pt(805,881); x.new_path(); rr(x,left+a-2,top+b-2,c-a+4,d-b+4,(d-b)/2+2); x.set_source_rgb(0,0,0); x.fill()
        e,d,j,q=river(t,1300,RV,18.0,19.62,90); d=d-560; m=d<0; m&=d>-620
        if m.any(): 
            d,j,q=d[m],j[m],q[m]; P=lambda d:(540+ox+np.sin(d/110.)*0+(j-.5)*(40+110*ez(-d/500))+np.where(d<-170,40-(-170-d)*.14,-26+(-d)*.38),top+d); f.dots(*tr(*P(d)),2.6+q*4,1,*tr(*P(d-RV*SH)))
    else:
        s=ez((t-R0)/.95*2-MID*1.35)[:,None]; r=R*PT; r=(r[:,None]+(cell*.8*PT-r[:,None])*s)[:,0]; fade=part(t,R0+.75,R0+1.15); c=COL*np.clip(s*4,0,1)
        pic=lambda a:(x.save(),x.translate(left+pt(PIC[0],0)[0],top+pt(0,PIC[1])[1]),rr(x,0,0,PIC[2]*K,PIC[3]*K,62*K),x.clip(),x.scale(PIC[2]*K/960,PIC[3]*K/1200),x.set_source_surface(KITE,0,0),x.get_source().set_filter(cairo.FILTER_GOOD),x.paint_with_alpha(a),x.restore())
        if fade>0: pic(1)
        if fade<1: f.dots_rgb(*tr(gx(X),gy(Y)),r*z,c,1-smooth(fade))

# ---------- 21.5 none of it ----------
BZ=150 if EN else 165; IZ=illa.fit(900) if EN else BZ; NW=[21.5,22.0,22.5,23.0]; RB=[None]*4
def scene_none(f,t):
    f.clear(255); ox,oy=shake(t); x=f.x; x.translate(ox,oy); i=max(k for k in range(4) if t>=NW[k]-1e-6); y=1010
    def noun(L): return [g for g in L.g if g.cluster>=(3 if EN else 4)]
    for k in range(4):
        T=NW[k+1] if k<3 else 24.0
        if t>=T-1e-6 and t<T+1.0:
            if RB[k] is None and EN and k==3: L=bila[k]; q=ruin(L,L.g,540,y,BZ,12,527,540,y-60,.5); RB[k]=(*q[:4],np.abs(q[4])*.5,q[5])
            if RB[k] is None: L=bila[k]; q=ruin(L,noun(L),540,y,BZ,13,500+k*9,540,y-60,.5); RB[k]=(*q[:4],np.abs(q[4])*.5+900*(k<3),q[5])
            fall(f,RB[k],t-T,g=8200 if k<3 else 4200,sx=ox,sy=oy)
    if t<24.0:
        L=bila[i]; u=t-NW[i]; g0=[g for g in L.g if g.cluster<=1]; p=1+.16*math.exp(-u*17)
        prev=bila[i-1] if i else L; ed=(lambda L:L.lo[0]) if EN else (lambda L:L.hi[0]); r0,r1=540+ed(prev)*BZ,540+ed(L)*BZ; right=mix(r0,r1,out5(part(u,0,.2))) if i else r1
        L.draw(x,right-ed(L)*BZ,y,BZ,BK,1,g0)
        nn=noun(L); cx=540+(min(g.lo[0] for g in nn)+max(g.hi[0] for g in nn))/2*BZ; x.save(); x.translate(cx,y-50); x.scale(p,p); x.translate(-cx,-(y-50)); L.draw(x,540,y,BZ,BK,1,nn); x.restore()
    elif EN:
        if t>=24.25: illa.draw(x,540,y,IZ,BK)
    else:
        illa.draw(x,540,y,BZ,BK,1,[g for g in illa.g if g.cluster<=1])
        if t>=24.25: illa.draw(x,540,y,BZ,BK,1,[g for g in illa.g if g.cluster>=4])

find=Line('Barq file transfer' if EN else 'برق نقل ملفات',AR(600))
def finder(x,y,u):
    """Other apps are called Barq too, so the card shows the exact words to type, not only the name."""
    s=66; w=find.w*s+190; h=116; x.save(); x.rectangle(0,y-24,1080,240); x.clip(); x.translate(0,(1-u)*230); rr(x,540-w/2,y,w,h,58); x.set_source_rgb(1,1,1); x.fill()
    d=-1 if EN else 1; a,b=540+d*(w/2-68),y+h/2-5; x.set_source_rgb(0,0,0); x.new_path(); x.arc(a,b,19,0,7); x.set_line_width(8); x.stroke(); x.new_path(); x.move_to(a+14,b+14); x.line_to(a+29,b+29); x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_line_width(9); x.stroke()
    find.draw(x,540-d*32,y+h/2+(20 if EN else 14),s,BK); cta.draw(x,540,y+h+66,40,WH,.78); x.restore()

# ---------- 25.0 the name again ----------
ES,EY=290,1040; T4=dotspots(barq,540,EY,ES); T4=[T4[i] for i in order(T4)]; LE=(25.75,26.0,26.25)
def scene_end_en(f,t):
    """The same three dots. This time they run together into the bolt."""
    f.clear(0); x=f.x; T=26.36
    if t<T+.2: ellipsis(f,t,540,590,105,30,[(150,-60,16),(700,-60,16),(960,-60,16)],LE,T,(540,590,46))
    e=t-T-.18
    if e>0: bolt(x,540,590,300*(1+.5*math.exp(-e*11)*math.cos(e*26)),WH)
    rise(f,barq,540,985,230,t,26.5,WH,.36); rise(f,tag,540,1190,tag.fit(900),t,26.78,WH,.4)
    u=out5(part(t,27.0,27.4))
    if t>=27.0:
        finder(x,1290,u)
def scene_end(f,t):
    if EN and t>=25.32: return scene_end_en(f,t)
    f.clear(255 if t<25.32 else 0); x=f.x
    if t<25.32:
        illa.draw(x,540,1010,IZ,BK); u=part(t,25.0,25.32); s=230+(u**3)*17500
        x.save(); x.translate(0,(1-u)*0); bolt(x,540,mix(960,960,u),s if u>0 else 0,BK); x.restore(); return
    e=t-25.36; s=300*(1+.5*math.exp(-e*11)*math.cos(e*26)) if e>0 else 0
    if e>0: bolt(x,540,590,s,WH)
    st=[(860,-60,16),(150,-60,16),(40,-60,16)]
    body_in(f,barq,540,EY,ES,t,LE,WH); three(f,t,T4,st,LE,25)
    rise(f,tag,540,1290,tag.fit(760),t,26.5,WH,.4)
    u=out5(part(t,27.0,27.4))
    if t>=27.0:
        finder(x,1362,u)

SCENES=[(0,scene_hype),(3,scene_quiet),(6,scene_line),(8,scene_strike),(10,scene_app),(13.2,scene_giants),(16,scene_number),(19,scene_done),(21.5,scene_none),(25,scene_end)]
def scene(t): return [s for a,s in SCENES if a<=t+1e-6][-1]
# type that travels fast is exposed several times inside the open shutter
FAST=[(4.24,4.95,4) if EN else (4.5,4.75,4),(6,6.65,4),(8,8.45,3),(8.45,8.9,5 if EN else 2),(8.9,9.35,6),(10,10.3,3),(10.6,11.45,4),(13.05,15.55,6),(15.55,16,3),(16.05,16.7,3),(17.5,18.05,5),(21.5,23.4,3),(25.0,25.32,6),(25.32,25.6,4),(26.36 if EN else 26.5,27.4,4)]
def exposures(t):
    for a,b,n in FAST:
        if a<=t<b: return n
    return 1
def picture(i,f=None):
    f=f or Frame(); t=i/FPS; n=exposures(t); s=scene(t)
    if n==1: s(f,t); f.x.identity_matrix(); f.surf.flush(); return f.buf
    acc=np.zeros((H,W,4),np.float32); nxt=[a for a,_ in SCENES if a>t+1e-6]; hi=min(nxt) if nxt else 99
    for q in range(n):
        tt=min(t+q/n*SH,hi-1e-4); s(f,tt); f.x.identity_matrix(); f.surf.flush(); cv2.accumulate(f.buf,acc)
    f.buf[:]=(acc/n+.5).astype(np.uint8); f.surf.mark_dirty(); return f.buf
if __name__=='__main__':
    import time
    ts=[float(a) for a in sys.argv[2:]]; f=Frame(); ims=[]
    for t in ts:
        a=time.time(); b=picture(round(t*FPS),f); print(t,round(time.time()-a,3)); ims.append(cv2.resize(b[:,:,:3],(432,768),interpolation=cv2.INTER_AREA))
    c=min(5,len(ims)); r=-(-len(ims)//c); s=np.full((r*776,c*440,3),90,np.uint8)
    for k,im in enumerate(ims): s[(k//c)*776:(k//c)*776+768,(k%c)*440:(k%c)*440+432]=im
    cv2.imwrite(sys.argv[1],s)
