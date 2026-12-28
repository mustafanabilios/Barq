"""Barq, the thirty day campaign: twelve more shorts. One joke each."""
import re, ads as A_
from ads import *
_L=re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9 .,×%/:+&’'-]*[A-Za-z0-9%])?")
def bidi(s,w=600):
    o=[];i=0
    for m in _L.finditer(s):
        if m.start()>i: o.append(s[i:m.start()])
        o.append(m.group()); i=m.end()
    if i<len(s): o.append(s[i:])
    return [(p,AR(w)) for p in reversed(o)]
def tt(ar,en,w=600): return Line(en,AR(w)) if EN else Line(bidi(ar,w))
def fz(L,big,wide): return min(big,L.fit(wide))
def say(f,L,t,a,b=99,y=300,col=WH,big=96,wide=880): line(f,L,540,y,fz(L,big,wide),t,a,b,col)
TAGS=tt('كل السرعة. بلا ضجّة.','All the speed. None of the noise.')
def fly(t,A,B,la,fl,ax=0,ay=0,bx=0,by=0,oa=True,ob=True):
    """The picture leaves A as dots and lands on B. ax, ay bend the way, bx, by make it zigzag like the bolt."""
    X,Y=A.home(); P,Q=B.home(); u=np.clip((t-la)/fl,0,1); e=ez(u); ar=np.sin(np.pi*u); z=np.where(u<.44,-u/.44,np.where(u<.5,-1+2.2*(u-.44)/.06,1.2-1.2*(u-.5)/.5))
    return X+(P-X)*e+ar*(ax*(1+.5*(o0-.5))+bx*z+(o0-.5)*50),Y+(Q-Y)*e+ar*(ay*(1+.5*(o0-.5))+by*z+(o1-.5)*50),np.where(u<=0,A.rad(oa),np.where(u>=1,B.rad(ob),2.6+4.4*o1**2)),u
ORD=np.argsort(np.argsort(py+o0*.16))/1620.
def flight(f,t,A,B,t0,dur,fl,dev=(0,0),**k):
    la=t0+ORD*dur; X,Y,R,_=fly(t,A,B,la,fl,**k); P,Q,_,_=fly(t-sh(),A,B,la,fl,**k); f.dots(X+dev[0],Y+dev[1],R,1,P+dev[0],Q+dev[1])
def box(x,a,b,w,h,r,col=BK,lw=0):
    rr(x,a,b,w,h,r); x.set_source_rgb(*col)
    if lw: x.set_line_width(lw); x.stroke()
    else: x.fill()
def disc(x,a,b,r,col=BK,lw=0):
    x.new_path(); x.arc(a,b,r,0,7); x.set_source_rgb(*col)
    if lw: x.set_line_width(lw); x.stroke()
    else: x.fill()
def stroke(x,pts,w,col=BK):
    x.new_path(); [(x.line_to if i else x.move_to)(*p) for i,p in enumerate(pts)]; x.set_line_width(w); x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_line_join(cairo.LINE_JOIN_ROUND); x.set_source_rgb(*col); x.stroke()
def debris(mask,cell,seed,power=1.):
    X,Y,R=grid(mask,cell,.35); n=len(X); a,b,c=rnd(n,seed),rnd(n,seed+1),rnd(n,seed+2); return X,Y,R,(a-.5)*900*power,-(100+650*b)*power,c
def snap(draw):
    """What a drawing covers, as a mask, whatever its colour."""
    m=np.zeros((H,W),np.uint8); s=cairo.ImageSurface(cairo.FORMAT_A8,W,H,data=m,stride=W); x=cairo.Context(s); draw(x); s.flush(); return m
_mem={}
def once(k,fn):
    if k not in _mem: _mem[k]=fn()
    return _mem[k]

# ---------- 6. not this one ----------
C_T=[.45,1.05,1.6,2.1,2.55,3.1]; C_W=[tt('ليس هذا.','Not this one.'),tt('ولا هذا.','Not this one.'),tt('ولا هذا.','Nope.'),tt('ولا هذا.','Nope.'),tt('لا.','No.'),tt('هذه شوكة.','That is a fork.')]; C_0=tt('أين الكابل؟','Where’s the cable?'); C_E=tt('برق لا يحتاج كابلًا.','Barq needs no cable.')
def plug(x,k,col=BK,inv=WH):
    cord=lambda y: stroke(x,[(0,y),(0,y+260),(34,y+520),(-20,y+900),(0,y+1500)],22,col)
    if k==0: cord(320); box(x,-88,124,176,206,26,col); box(x,-62,0,124,132,8,col); box(x,-40,34,28,30,3,inv); box(x,12,34,28,30,3,inv)
    elif k==1:
        cord(230); box(x,-66,62,132,180,24,col); x.move_to(-50,0); x.line_to(50,0); x.line_to(38,70); x.line_to(-38,70); x.close_path(); x.set_source_rgb(*col); x.fill()
    elif k==2: cord(300); box(x,-36,140,72,180,22,col); box(x,-13,0,26,150,13,col); box(x,-13,44,26,7,0,inv); box(x,-13,84,26,7,0,inv)
    elif k==3:
        cord(230); box(x,-46,80,92,170,22,col); box(x,-28,0,56,92,12,col); [box(x,-20+i*10.5,18,5,34,0,inv) for i in range(4)]
    elif k==4: cord(240); box(x,-58,76,116,190,26,col); box(x,-46,0,92,90,30,col); box(x,-30,16,60,16,8,inv)
    else:
        [box(x,-64+i*36,0,20,210,10,col) for i in range(4)]; box(x,-64,170,128,96,44,col); box(x,-16,240,32,760,16,col)
def v_cable(f,t):
    T0=8.0
    if t>=T0: f.clear(0); endcard(f,t,T0,L=TAGS); return
    f.clear(255); x=f.x; ox,oy=sway([(q,11) for q in C_T]+[(4.5,34),(5.8,6)],t); x.translate(ox,oy)
    box(x,190,-420,700,1080,96,BK,15); box(x,452,644,176,30,10)
    line(f,C_0,540,400,fz(C_0,96,560),t,-1,.27,BK)
    for i,(T,L) in enumerate(zip(C_T,C_W)):
        e=C_T[i+1]-.17 if i<5 else 4.45; line(f,L,540,400,fz(L,104,560),t,T+.02,e,BK,.16)
        u=t-T
        if -.30<u<(1.4 if i==5 else .60):
            y=mix(1500,692,in3(part(u,-.28,0))) if u<0 else 692+70*math.exp(-u*9)*abs(math.sin(u*22)); ro=0
            if u>0: ro=.05*math.exp(-u*8)*math.sin(u*50)
            if i<5 and u>.20: v=u-.20; y+=.5*11000*v*v; ro+=(-1)**i*1.5*v
            if i==5: y+=18+3*math.sin(t*60)*(u>.1)
            x.save(); x.translate(540,y); x.rotate(ro); plug(x,i); x.restore()
    if t>=4.5:
        v=t-4.5; x.save(); x.translate(540+500*v,710-900*v+.5*4600*v*v); x.rotate(7*v); plug(x,5); x.restore() if v<1.2 else x.restore()
        B=Pic(540,318,400)
        if t<5.8: 
            la=4.62+ORD*.62; S=Pic(540,2200,520); X,Y,R,u=fly(t,S,B,la,.55,bx=130,oa=False,ob=False); P,Q,_,_=fly(t-sh(),S,B,la,.55,bx=130,oa=False,ob=False); f.dots(X+ox,Y+oy,R,1,P+ox,Q+oy)
        else: B.bloom(f,t,5.8,(ox,oy),False)
        big_bolt(x,t,4.5,540,690,1900,BK,.17); say(f,C_E,t,5.3,y=930,col=BK)

# ---------- 7. right here ----------
S_A=tt('جارٍ البحث عن أجهزة…','Searching for devices…'); S_B=tt('لم يُعثر على أحد.','No one found.'); S_C=tt('برق رآك.','Barq saw you.'); S_S=[(1.3,tt('أنا هنا!','I’m here!')),(2.25,tt('هنا!','Right here!')),(3.15,tt('يا جار!','Hello, neighbor!'))]
def face(x,cx,cy,s,look=(0,0),shut=0,mouth=0):
    for d in (-1,1):
        if shut: stroke(x,[(cx+d*44*s-14*s,cy),(cx+d*44*s+14*s,cy)],9*s)
        else: disc(x,cx+d*44*s+look[0]*9*s,cy+look[1]*9*s,17*s)
    x.new_path(); 
    if mouth>0: x.arc(cx,cy+52*s,30*s,.15*math.pi,.85*math.pi)
    elif mouth<0: x.arc(cx,cy+96*s,30*s,1.2*math.pi,1.8*math.pi)
    else: x.move_to(cx-20*s,cy+66*s); x.line_to(cx+20*s,cy+66*s)
    x.set_line_width(9*s); x.set_line_cap(cairo.LINE_CAP_ROUND); x.set_source_rgb(0,0,0); x.stroke()
def v_search(f,t):
    T0=9.
    f.clear(0)
    if t>=T0: endcard(f,t,T0); return
    x=f.x; ox,oy=sway([(4.2,8),(5.2,36),(6.75,6)],t); x.translate(ox,oy); xa,xb=(375,705) if EN else (705,375); y=1130
    if t<4.2:
        for k in range(6):
            u=t-k*.8
            if 0<u<1.7: r=150+1100*u/1.7; x.new_path(); x.arc(xa,y,r,0,7); x.set_line_width(7); g=.62*(1-u/1.7); x.set_source_rgb(g,g,g); x.stroke()
    say(f,S_A,t,.05,4.1); say(f,S_B,t,4.22,5.18); say(f,S_C,t,5.75)
    handset(x,xa,y,290,600); hop=0; ro=0
    for T,a in ((1.3,60),(1.62,60),(2.25,90),(2.5,90),(2.75,90),(3.15,130),(3.42,130),(3.69,130),(3.94,60)):
        u=(t-T)/.25
        if 0<=u<1: hop=-a*math.sin(math.pi*u); ro=.07*math.sin(math.pi*u)*(1 if int(T*100)%2 else -1)
    sad=smooth(part(t,4.3,4.6))*(1-smooth(part(t,5.2,5.4)))
    x.save(); x.translate(xb,y+hop+300); x.rotate(ro+.05*sad*(1 if xb>xa else -1)); x.translate(-xb,-(y+300)); handset(x,xb,y,290,600)
    if t<5.9: face(x,xb,y-40,1.25,((-1 if xb>xa else 1)*(1-sad),sad),0,-1 if sad>.5 else 1)
    x.restore()
    if t<5.2: a=t*2.1; face(x,xa,y-40,1.25,(math.cos(a),-.8),0,0)
    A,B=Pic(xa,y+10,226),Pic(xb,y+10,226)
    if t>=5.2:
        if t<6.75: 
            if t>5.9: flight(f,t,A,B,5.4,.8,.5,(ox,oy),ay=-300,by=90,oa=False,ob=False)
            else:
                la=5.4+ORD*.8; X,Y,R,u=fly(t,A,B,la,.5,ay=-300,by=90,oa=False,ob=False); f.dots(X+ox,Y+oy,R)
        else: B.bloom(f,t,6.75,(ox,oy),False)
        big_bolt(x,t,5.2,xa,y-300,1500,WH,.17)
    for i,(T,L) in enumerate(S_S):
        e=S_S[i+1][0] if i<2 else 4.25
        if T<=t<e:
            s=max(.01,back(part(t,T,T+.14))); sz=fz(L,62,430); w=L.w*sz+80; cx=min(max(xb,w/2+30),1050-w/2); x.save(); x.translate(cx,660); x.scale(s,s); box(x,-w/2,-66,w,120,44,WH); x.move_to(-24,50); x.line_to(26,50); x.line_to(6,92); x.close_path(); x.fill(); L.draw(x,0,16,sz,BK); x.restore()

# ---------- 8. forwarded ----------
W_S=[(0,0),(1.0,34),(1.5,19),(2.0,11),(2.5,7),(3.0,4),(3.5,2)]; W_L=[None]+[tt(f'واتساب: إعادة توجيه ×{i}',f'WhatsApp: forwarded ×{i}') for i in range(1,7)]; W_0=tt('صورة جميلة.','A lovely photo.'); W_X=tt('كان هنا غروب.','This was a sunset.'); W_B=tt('برق يرسلها كما هي.','Barq sends it as it is.'); W_N=tt('مزحة. لكن واتساب يضغط الصور افتراضيًا.','A joke. But WhatsApp does compress photos by default.',500)
def pixel(n):
    def mk():
        a=cv2.resize(np.ascontiguousarray(_kk),(n,max(1,round(n*1.25))),interpolation=cv2.INTER_AREA); a=cv2.resize(a,(960,1200),interpolation=cv2.INTER_NEAREST); q=np.zeros((1200,960,4),np.uint8); q[:,:,:3]=a; s=cairo.ImageSurface(cairo.FORMAT_RGB24,960,1200,data=q,stride=3840); s._k=q; return s
    return once(('px',n),mk)
_kk=np.frombuffer(KITE.get_data(),np.uint8).reshape(1200,960,4)[:,:,:3].copy()
def v_whats(f,t):
    T0=9.
    f.clear(0)
    if t>=T0: endcard(f,t,T0,L=TAGS); return
    x=f.x; ox,oy=sway([(a,9+2*i) for i,(a,_) in enumerate(W_S) if i]+[(5.6,38),(6.45,6)],t); x.translate(ox,oy); P=Pic(540,880,640); i=max(k for k,(a,_) in enumerate(W_S) if t>=a)
    say(f,W_0,t,-1,.80)
    if t<4.0 and i: L=W_L[i]; L.draw(x,540,300,fz(L,70,880),WH)
    say(f,W_X,t,4.1,5.55); say(f,W_B,t,6.1)
    if t<5.6:
        q=t-W_S[i][0]; s=1+.05*math.exp(-q*18)*(i>0); img=KITE if not W_S[i][1] else pixel(W_S[i][1]); x.save(); x.translate(P.cx,P.cy); x.scale(s,s); rr(x,-P.w/2,-P.h/2,P.w,P.h,56 if i<5 else 10); x.clip(); x.translate(-P.w/2,-P.h/2); x.scale(P.w/960,P.h/1200); x.set_source_surface(img,0,0); x.paint(); x.restore()
    elif t<6.45:
        def pos(t):
            u=np.clip((t-5.6-.22*o0)/.55,0,1); e=1-(1-u)**3; X,Y=P.home(); a=o0*6.283; return X+np.cos(a)*(1-e)*(300+700*o1),Y+np.sin(a)*(1-e)*(300+900*o1),P.rad()*(.3+.7*e)
        X,Y,R=pos(t); a,b,_=pos(t-sh()); f.dots(X+ox,Y+oy,R,1,a+ox,b+oy)
    else: P.bloom(f,t,6.45,(ox,oy))
    big_bolt(x,t,5.6,540,900,2000,WH,.17); fade(f,W_N,540,1400,fz(W_N,40,860),t,6.8,8.9)

# ---------- 9. versus ----------
X_A,X_B=tt('آيفون','iPhone',700),tt('أندرويد','Android',700); X_V=tt('ضد','vs',700); X_W=tt('و','&',700); X_L=tt('برق لا ينحاز.','Barq takes no sides.')
def seam(t):
    y=960.; 
    for i in range(8):
        u=t-(.4+i*.45)
        if u>0: y+=(-1)**i*(130+34*i)*math.exp(-u*3.2)*math.sin(min(u*9,math.pi)) if u<.35 else 0
    return y+5*math.sin(t*37)*part(t,2.4,4)
def v_vs(f,t):
    T0=7.8
    if t>=T0: f.clear(0); endcard(f,t,T0,L=TAGS); return
    f.clear(0); x=f.x; ox,oy=sway([(.4+i*.45,8+2*i) for i in range(8)]+[(4.05,42),(4.4,14)],t); x.translate(ox,oy); y=seam(t) if t<4.05 else 960; k=out5(part(t,4.05,4.3))
    x.new_path(); x.move_to(-90,y+230*k); x.line_to(640,y-70*k); x.line_to(440,y+70*k); x.line_to(1170,y-230*k); x.line_to(1170,2100); x.line_to(-90,2100); x.close_path(); x.set_source_rgb(1,1,1); x.fill()
    for L,cy,col,sg in ((X_A,540,WH,1),(X_B,1500,BK,-1)):
        d=(y-960); q=1+sg*d/900; x.save(); x.translate(540,cy+d*.55); x.scale(1/q**.4,q); L.draw(x,0,55,P_(210,190),col); x.restore()
    def diffd(L,size,s=1.,yy=960):
        x.save(); x.set_operator(cairo.OPERATOR_DIFFERENCE); x.translate(540,yy); x.scale(s,s); m=(L.lo[1]+L.hi[1])/2*size; L.draw(x,0,-m,size,WH); x.restore()
    if t<4.05: diffd(X_V,P_(200,230),1+.05*math.sin(t*14),y)
    else:
        D=once('vsd',lambda:debris(snap(lambda x:X_V.draw(x,540,960-(X_V.lo[1]+X_V.hi[1])/2*P_(200,230),P_(200,230),BK)),11,90,1.2)); fall(f,D,t-4.05,g=5200,sx=ox,sy=oy)
        if t>=4.28: q=t-4.4; diffd(X_W,P_(330,300),mix(2.6,1,in3(part(t,4.28,4.4)))+(.10*math.exp(-q*12)*math.sin(q*40) if q>0 else 0))
        n=420; e=4.55+np.arange(n)/n*3.; r=2.5+6*rnd(n,93)**2; s=np.where(np.arange(n)%2==0,1,-1); v=1900.
        def p(t): d=(t-e)*v; yy=np.where(s>0,2000-d,-80+d); return 540+s*(455+(rnd(n,94)-.5)*70)+26*np.sin(yy/170),yy
        X,Y=p(t); a,b=p(t-sh()); m=t>e; f.dots(X[m]+ox,Y[m]+oy,r[m],1,a[m]+ox,b[m]+oy); say(f,X_L,t,5.0,y=255,wide=740)
    big_bolt(x,t,4.05,540,960,2300,WH,.15)

# ---------- 10. grow a tree ----------
B_A=tt('بدأ النقل بالبلوتوث.','Bluetooth transfer started.'); B_B=tt('والآن عندك شجرة.','Now you have a tree.'); B_C=tt('برق: 13 ثانية.','Barq: 13 seconds.'); B_N=tt('1 غيغابايت بالبلوتوث: 44 دقيقة على الأقل','1 GB over Bluetooth: 44 minutes at best',500); B_M=tt('1 غيغابايت ببرق، من آيفون إلى آيفون: 13 ثانية','1 GB with Barq, iPhone to iPhone: 13 seconds',500); B_1=tt('بلوتوث','Bluetooth'); B_2=tt('برق','Barq')
GY=1230
def _tree():
    r=np.random.default_rng(5); seg=[]; lf=[]
    def br(x,y,a,l,d,t0):
        x1,y1=x+math.sin(a)*l,y-math.cos(a)*l; t1=t0+.17*(.8**d)+.03; seg.append((x,y,x1,y1,34*.66**d,t0,t1))
        if d>=4: 
            for _ in range(3 if d<6 else 4): lf.append((x1+r.normal(0,26),y1+r.normal(0,26),r.uniform(9,24),min(.97,t1+r.uniform(0,.2))))
        if d<6:
            for s in ((-1,1) if d else (-1,1,0)): br(x1,y1,a+s*r.uniform(.28,.55)+r.uniform(-.08,.08),l*r.uniform(.70,.84),d+1,t1-.02)
    br(540,GY,0,190,0,0.); return seg,np.array(lf)
TS,TF=_tree(); _q=max(s[6] for s in TS); TF[:,3]=TF[:,3]/max(1,_q)
def v_tree(f,t):
    T0=10.
    if t>=T0: f.clear(0); endcard(f,t,T0); return
    f.clear(255); x=f.x; ox,oy=sway([(6.8,30)],t); x.translate(ox,oy); g=part(t,.9,5.0)**1.15
    say(f,B_A,t,-1,4.95,y=270,col=BK); say(f,B_B,t,5.1,6.75,y=270,col=BK); say(f,B_C,t,6.95,y=270,col=BK)
    if t<5.4:   # days go by
        for k in range(4):
            u=part(t,.7+k*1.15,.7+k*1.15+1.15)
            if 0<u<1: a=math.pi*(1-u); disc(x,540+560*math.cos(a),900-430*math.sin(a),44,BK,8)
    if t<.95: disc(x,540,mix(-40,GY-14,in3(part(t,.2,.8))),14)
    wind=smooth(part(t,6.8,7.0))*(1-.6*part(t,7.2,8.5)); sw=lambda y:(GY-y)*(.010*math.sin(t*2.2)+.12*wind)
    for a,b,c,d,w,t0,t1 in TS:
        u=part(g*_q,t0,t1)
        if u>0: stroke(x,[(a+sw(b),b),(a+(c-a)*u+sw(b+(d-b)*u),b+(d-b)*u)],w*(.35+.65*part(g*_q,t0,t0+.5)))
    m=TF[:,3]<g; s=np.clip((g-TF[:,3])/.06,0,1)
    def leaves(t):
        v=np.maximum(0,t-6.82-.25*rnd(len(TF),3)); X=TF[:,0]+(GY-TF[:,1])*(.010*math.sin(t*2.2)+.12*wind)+v*v*2600+v*500; return X,TF[:,1]-v*160*(rnd(len(TF),4)-.3)+60*np.sin(v*9+TF[:,0])*np.minimum(1,v*3)
    X,Y=leaves(t); a,b=leaves(t-sh()); f.dots(X[m]+ox,Y[m]+oy,(TF[:,2]*s)[m],1,a[m]+ox,b[m]+oy)
    def bar(y,p,L):
        box(x,110,y,860,40,20,BK,7); w=(860-20)*p
        if w>1: box(x,120 if EN else 960-w,y+10,max(w,20),20,10)
        L.draw(x,(110+L.w*46/2) if EN else (970-L.w*46/2),y+92,46,BK); q=once(('pc',round(p*100)),lambda:Line(f'{round(p*100)}%',AR(650))); q.draw(x,(970-q.w*46/2) if EN else (110+q.w*46/2),y+92,46,BK)
    bar(GY,.01+.02*part(t,1,6),B_1)
    if t>=6.8: bar(GY+130,out3(part(t,6.85,7.25)),B_2)
    fade(f,B_N,540,GY+296,38,t,7.4,9.9,.42); fade(f,B_M,540,GY+350,38,t,7.4,9.9,.42)

# ---------- 11. do not blink ----------
K_A=tt('لا ترمش.','Don’t blink.'); K_B=tt('فاتك 25 ميغابايت.','You missed 25 MB.'); K_C=tt('أكبر مرفق يقبله Gmail. في رمشة.','Gmail’s entire limit. In one blink.'); K_N=tt('25 ميغابايت بسرعة 80 ميغابايت في الثانية: 0.3 ثانية','25 MB at 80 MB/s: 0.3 seconds',500)
def v_blink(f,t):
    T0=7.8
    f.clear(0)
    if t>=T0: endcard(f,t,T0,L=TAGS); return
    x=f.x; ox,oy=sway([(3.56,26),(3.86,10)],t); x.translate(ox,oy); tr=part(t,1.9,3.5)
    o=mix(.02,1,out3(part(t,0,.35)))*(1+.22*tr)+.03*math.sin(t*55)*tr
    if 3.5<=t<3.88: o=mix(1.2,0,part(t,3.5,3.57)) if t<3.72 else mix(0,1.5,out3(part(t,3.72,3.88)))
    elif t>=3.88: o=mix(1.5,1.22,smooth(part(t,4.6,5.2)))
    cy=880; k=255*o; look=(26*math.sin(t*1.9),8*math.sin(t*2.7)) if t<1.9 else (5*math.sin(t*47)*tr,4*math.sin(t*53)*tr) if t<3.5 else (0,0)
    say(f,K_A,t,.2,3.5,y=330,big=130); say(f,K_B,t,3.95,y=330)
    x.save(); x.new_path(); x.move_to(80,cy); x.curve_to(320,cy-1.33*k,760,cy-1.33*k,1000,cy); x.curve_to(760,cy+1.33*k,320,cy+1.33*k,80,cy); x.close_path()
    if o>.02:
        x.set_source_rgb(1,1,1); x.fill_preserve(); x.clip(); cx,c2=540+look[0],cy+look[1]; R=208
        if t<3.6:
            disc(x,cx,c2,R); n=170; i=np.arange(n); a=i*2.39996; r=108+90*rnd(n,77)
            for q in range(n): disc(x,cx+r[q]*math.cos(a[q]),c2+r[q]*math.sin(a[q]),3+4*((q*.37)%1),WH)
            disc(x,cx,c2,96*(1-.18*tr))
        else: x.save(); x.arc(cx,c2,R,0,7); x.clip(); x.translate(cx-R*1.02,c2-R*1.22); x.scale(R*2.04/960,R*2.04/960); x.set_source_surface(KITE,0,0); x.paint(); x.restore(); disc(x,cx,c2,R,BK,12)
        disc(x,cx+78,c2-84,30,WH)
    x.restore()
    if o<=.1:
        x.new_path(); x.move_to(80,cy); x.curve_to(320,cy+90,760,cy+90,1000,cy); x.set_line_width(16); x.set_source_rgb(1,1,1); x.set_line_cap(cairo.LINE_CAP_ROUND); x.stroke()
        for i in range(7): a=-.75+i*.25; stroke(x,[(540+a*480,cy+66*(1-a*a*1.2)),(540+a*560,cy+66*(1-a*a*1.2)+70)],14,WH)
    big_bolt(x,t,3.58,540,1500,2600,WH,.13); say(f,K_C,t,4.7,y=1340,big=64); fade(f,K_N,540,1420,fz(K_N,36,820),t,5.0,7.7)

# ---------- 12. ninety nine ----------
N_0=tt('جارٍ إرسال الفيديو…','Sending the video…'); N_A=tt('بعض التطبيقات تبدأ من الصفر.','Some apps start over.'); N_B=tt('برق يكمل من حيث توقف.','Barq picks up where it stopped.'); NNs=lambda n:once(('n',n),lambda:Line(f'{n}%',AR(700)))
P0,P1=(40,1600),(850,820)
def hill(t):
    if t<2.35: u=part(t,.2,2.2); return .93*(u+.018*math.sin(u*38)*(1-u))
    if t<3.35: return .93*(1-in3(part(t,2.5,3.2)))
    if t<4.75: u=part(t,3.5,4.55); return .93*(u+.02*math.sin(u*25)*(1-u))
    if t<6.0: return .93*(1-in3(part(t,4.85,5.45)))
    if t<7.35: return .70*out3(part(t,6.1,6.6))
    return mix(.70,1,inout(part(t,7.35,7.75)))
def v_99(f,t):
    T0=9.6; inv=t>=6.0
    if t>=T0: f.clear(0); endcard(f,t,T0); return
    f.clear(0 if inv else 255); x=f.x; ink,pa=(WH,BK) if inv else (BK,WH); ox,oy=sway([(3.2,26),(5.45,26),(6.0,34),(7.8,12)],t); x.translate(ox,oy)
    stroke(x,[(-80,P0[1]+118),P0,P1,(1200,P1[1])],16,ink); stroke(x,[(1015,P1[1]),(1015,P1[1]-430)],12,ink); x.new_path(); x.move_to(1015,P1[1]-430); x.line_to(880,P1[1]-385); x.line_to(1015,P1[1]-340); x.close_path(); x.set_source_rgb(*ink); x.fill()
    s=hill(t); nx,ny=-(P1[1]-P0[1]),(P1[0]-P0[0]); l=math.hypot(nx,ny); r=128; k=mix(.19,1,s); bx,by=P0[0]+(P1[0]-P0[0])*k-nx/l*r,P0[1]+(P1[1]-P0[1])*k-ny/l*r
    if s>.93: q=part(s,.93,1); bx,by=mix(bx,835,q),mix(by,P1[1]-r-8,q)
    hold=6.62<t<7.35; 
    if hold: bx+=2.5*math.sin(t*70)
    disc(x,bx,by,r,ink); a=s*9; disc(x,bx+(r-20)*math.cos(a),by+(r-20)*math.sin(a),9,pa); n=round(s/.93*99) if not inv else round(s*100); L=NNs(n); L.draw(x,bx,by+28,P_(78,78),pa)
    if not inv and 2.2<t<2.6 or 4.55<t<4.95 and not inv or hold:   # the link drops
        for i in range(3): e=1 if (t*7+i)%3<1.6 else 0; stroke(x,[(bx-60+i*60-14,by-r-62-14),(bx-60+i*60+14,by-r-62+14)],10,ink) if e else None; stroke(x,[(bx-60+i*60+14,by-r-62-14),(bx-60+i*60-14,by-r-62+14)],10,ink) if e else None
    say(f,N_0,t,-1,2.5,y=300,col=BK); say(f,N_A,t,2.7,5.9,y=300,col=BK); say(f,N_B,t,6.5,y=300); big_bolt(x,t,6.0,P0[0]+120,P0[1]-200,2100,WH,.16)

# ---------- 13. before you send ----------
G_T=tt('قبل أن ترسل صورة واحدة:','Before you send one photo:'); G_F=[tt(*q,500) for q in (('الاسم الكامل','Full name'),('البريد الإلكتروني','Email'),('كلمة المرور','Password'),('أعد كلمة المرور','Password again'),('رقم الهاتف','Phone number'),('رمز التحقق','Verification code'),('تاريخ الميلاد','Date of birth'),('أوافق على 47 صفحة','I agree to 47 pages'),('كيف سمعت عنا؟','How did you hear about us?'),('هل أنت روبوت؟','Are you a robot?'),('اسم قطتك','Your cat’s name'),('اسم قطة جارك','Your neighbor’s cat’s name'),('لماذا هذا الاسم؟','Why that name?'),('هل أنت متأكد؟','Are you sure?'))]
G_A=tt('برق: زرّان. بلا حساب.','Barq: two buttons. No account.'); G_B=tt('ولن نسأل عن القطة.','And we won’t ask about the cat.'); G_S,G_R=tt('إرسال','Send',650),tt('استقبال','Receive',650)
G_I=[.5]; 
for i in range(13): G_I.append(G_I[-1]+max(.17,.52-.045*i))
def fields(x,t):
    n=sum(1 for q in G_I if t>=q-.02); sc=0.
    for i,q in enumerate(G_I): sc+=max(0,1)*smooth(part(t,q-.06,q+.10))*(150 if i>=7 else 0)
    for i,(T,L) in enumerate(zip(G_I,G_F)):
        y=420+i*150-sc
        if t<T-.02 or y<180: continue
        e=back(part(t,T-.02,T+.14),1.6); x.save(); x.translate(540,y+56); x.scale(mix(.86,1,e),mix(.86,1,e)); box(x,-420,-56,840,112,34,BK,6); s=50; w=L.w*s; L.draw(x,(-380+w/2) if EN else (380-w/2),17,s,BK); x.restore()
def v_sign(f,t):
    T0=9.
    if t>=T0: f.clear(0); endcard(f,t,T0,L=TAGS); return
    f.clear(255); x=f.x; ox,oy=sway([(q,4) for q in G_I]+[(5.6,36),(5.85,20),(6.1,20)],t); x.translate(ox,oy)
    if t<5.6: 
        fields(x,t); x.rectangle(-60,-60,1200,420); x.set_source_rgb(1,1,1); x.fill(); say(f,G_T,t,-1,y=270,col=BK)
    else:
        D=once('sgn',lambda:debris(snap(lambda x:fields(x,5.59)),12,120)); fall(f,D,t-5.6,g=6200,sx=ox,sy=oy)
        for T,y,L,up in ((5.85,480,G_S,1),(6.1,900,G_R,-1)):
            if t>=T-.12:
                e=in3(part(t,T-.12,T)); q=t-T; b=(12*math.exp(-q*14)*abs(math.sin(q*30)) if q>0 else 0); yy=y-(1-e)*900-b; box(x,120,yy,840,380,96); a=yy+120; stroke(x,[(540,a-46),(540,a+46)],20,WH); stroke(x,[(500,a-6*up*1),(540,a-46*up),(580,a-6*up)],20,WH); L.draw(x,540,yy+300,104,WH)
        say(f,G_A,t,5.95,y=340,col=BK); say(f,G_B,t,6.9,y=1440,col=BK,big=70)
    big_bolt(x,t,5.6,540,900,2200,BK,.16)

# ---------- 14. the fame awards ----------
O_A=tt('جائزة الشهرة','The Fame Awards'); O_B=tt('وبرق؟','And Barq?'); O_C=tt('برق لم يحضر.','Barq couldn’t make it.'); O_D=tt('كان ينقل ملفاتك.','It was moving your files.')
def v_award(f,t):
    T0=9.2
    f.clear(0)
    if t>=T0: endcard(f,t,T0); return
    x=f.x; ox,oy=sway([(.3,8),(.6,8),(.9,14),(5.2,38),(6.65,6)],t); x.translate(ox,oy); dn=in3(part(t,5.25,5.7))*1300
    if t<2.8 or t>=2.8:
        n=230; r=rnd(n,140); q=rnd(n,141); v=300+420*rnd(n,142); st=.9+2.0*r
        if t<5.4:
            y=lambda t:-60+(t-st)*v+(np.maximum(0,t-2.8)**2)*1500; X=q*1080+30*np.sin(t*3+r*20); Y=y(t); m=(t>st)&(Y<1500); f.dots(X[m]+ox,Y[m]+oy,(5+9*rnd(n,143))[m],1,X[m]+ox,y(t-sh())[m]+oy)
    if dn<1290:
        for i,(cx,top,L,num,T) in enumerate(((240,1050,names[1],2,.6),(840,1130,names[2],3,.3),(540,930,names[0],1,.9))):
            e=out5(part(t,T-.25,T)); y=top+(1-e)*900+dn; box(x,cx-150+3,y,294,1500-top+60,14,WH); once(('p',num),lambda:Line(str(num),AR(700))).draw(x,cx,y+150,130,BK)
            if t>=T: q=t-T; j=-abs(math.sin(t*7+i))*26*(t<2.7)-60*math.exp(-q*6)*abs(math.sin(q*12)); L.draw(x,cx,y-24+j,fz(L,70,280),WH)
        if t>=1.0:   # the cup
            q=t-1.0; y=930+dn-150-40*math.exp(-q*6)*abs(math.sin(q*12)); x.save(); x.translate(540,y); x.scale(1.25,1.25); x.new_path(); x.move_to(-52,-120); x.line_to(52,-120); x.curve_to(52,-40,26,-20,10,-14); x.line_to(10,14); x.line_to(38,30); x.line_to(-38,30); x.line_to(-10,14); x.line_to(-10,-14); x.curve_to(-26,-20,-52,-40,-52,-120); x.close_path(); x.set_source_rgb(1,1,1); x.fill()
            for d in (-1,1): x.new_path(); x.arc(d*54,-84,24,0,7); x.set_line_width(10); x.stroke()
            x.restore()
    if 2.8<=t<5.2:   # a light on an empty floor
        e=out5(part(t,2.8,3.15)); cx=mix(-400,540,e); w=230; x.new_path(); x.move_to(cx-40,-40); x.line_to(cx+40,-40); x.line_to(cx+w,1700); x.line_to(cx-w,1700); x.close_path(); x.set_operator(cairo.OPERATOR_DIFFERENCE); x.set_source_rgb(.20,.20,.20); x.fill(); x.save(); x.translate(cx,1700); x.scale(1,.18); disc(x,0,0,w,(.55,.55,.55)); x.restore(); x.set_operator(cairo.OPERATOR_OVER)
    say(f,O_A,t,-1,2.7,big=110); say(f,O_B,t,2.95,3.75,big=110); say(f,O_C,t,3.85,5.15); say(f,O_D,t,5.5)
    B=Pic(540,900,560)
    if t>=5.2:
        if t<6.65: 
            S=Pic(P_(1500,-420),900,560); la=5.25+(1-px if not EN else 1-px)*.0+ORD*.7; X,Y,R,u=fly(t,S,B,la,.6,by=230); a,b,_,_=fly(t-sh(),S,B,la,.6,by=230); f.dots(X+ox,Y+oy,R,1,a+ox,b+oy)
        else: B.bloom(f,t,6.65,(ox,oy))
        big_bolt(x,t,5.2,540,1200,2300,WH,.17)

# ---------- 15. up, wait, down ----------
U_0=tt('صديقك على بُعد 5 سم.','Your friend is 5 cm away.'); U_1=tt('السحابة: صعود…','The cloud: going up…'); U_2=tt('انتظار…','Waiting…'); U_3=tt('نزول…','Coming down…'); U_4=tt('برق: من هنا إلى هنا.','Barq: from here to here.'); U_Q=tt('رقمك في الدور: 4,812','You are number 4,812'); U_C=tt('5 سم','5 cm',500)
CY=-2350
def v_cloud(f,t):
    T0=10.; inv=t>=7.0
    if t>=T0: f.clear(0); endcard(f,t,T0,L=TAGS); return
    f.clear(0 if inv else 255); x=f.x; ink=WH if inv else BK; ox,oy=sway([(3.75,8),(6.7,12),(7.0,34),(8.0,6)],t); cam=(CY-830)*inout(part(t,2.1,3.7))*(1-inout(part(t,5.2,6.6))) if not inv else 0; x.translate(ox,oy-cam); xa,xb=(330,750) if EN else (750,330); y=1130
    for c in (xa,xb): handset(x,c,y,300,620)
    x.set_line_width(5)
    if t<2.4 or inv: stroke(x,[(494,770),(586,770)],7,ink); [stroke(x,[(a+d*16,754),(a,770),(a+d*16,786)],7,ink) for a,d in ((494,1),(586,-1))]; U_C.draw(x,540,735,44,ink)
    if not inv:
        for i in range(9): bx,by=150+(i*397)%800,-200-i*210; b=1+.3*math.sin(t*9+i); x.new_path(); x.arc(bx-24,by,24,1.1*math.pi,1.95*math.pi); x.arc(bx+24,by,24,1.05*math.pi,1.9*math.pi); x.set_line_width(7); x.set_source_rgb(0,0,0); x.stroke() if i<4 else stroke(x,[(bx,by),(bx,by+60)],6)
        px_=300+260*(t-2.4); 
        x.save(); x.translate(px_,-1250); box(x,-110,-17,220,34,17); x.new_path(); [(x.line_to if k else x.move_to)(*p) for k,p in enumerate(((-10,0),(30,0),(-30,80),(-56,80)))]; x.close_path(); x.fill(); x.move_to(-100,0); x.line_to(-126,-52); x.line_to(-86,-10); x.close_path(); x.fill(); x.restore()
        for col,g in ((BK,14),(WH,0)):
            for a,b,r in ((-250,40,150),(-90,-70,200),(130,-60,180),(290,50,140),(0,70,190)): disc(x,540+a,CY+b,r+g,col)
            box(x,540-300,CY+60-g,600,140+2*g,70,col)
        if 3.7<t<5.3: a=t*5; [disc(x,540+44*math.cos(a+k*.785),CY-150+44*math.sin(a+k*.785),4+k,BK) for k in range(8)]; U_Q.draw(x,540,CY+150,fz(U_Q,44,560),BK)
        up=inout(part(t,2.05,3.7)); dw=inout(part(t,5.2,6.7)); c=(mix(mix(xa,540,up),xb,dw),mix(mix(y,CY+10,up),y,dw)); q=1-.25*math.sin(math.pi*up)*(up<1)-.25*math.sin(math.pi*dw)*(dw<1); P=Pic(c[0],c[1],P_(226,226)*(mix(1,.62,up) if dw==0 else mix(.62,1,dw))); X,Y=P.home(); j=(12*math.sin(math.pi*up)+12*math.sin(math.pi*dw)); X=X+(o0-.5)*j*4; Y=Y+(o1-.5)*j*10; f.dots(X+ox,Y+oy-cam,P.rad(False))
        x.identity_matrix(); x.translate(ox,oy)
        if 2.1<t<6.75 : x.rectangle(-60,170,1200,190); x.set_source_rgb(1,1,1); x.fill()
        say(f,U_0,t,-1,2.0,col=BK); say(f,U_1,t,2.15,3.7,col=BK); say(f,U_2,t,3.8,5.15,col=BK); say(f,U_3,t,5.3,6.9,col=BK)
    else:
        A,B=Pic(xa,y,226),Pic(xb,y,226)
        if t<8.0: flight(f,t,A,B,7.15,.42,.36,(ox,oy),ay=-120,by=50,oa=False,ob=False)
        else: B.bloom(f,t,8.0,(ox,oy),False)
        big_bolt(x,t,7.0,540,820,1700,WH,.16); say(f,U_4,t,7.35)

# ---------- 16. the ransom note ----------
def _th():
    o=[]; hsv=cv2.cvtColor(_kk,cv2.COLOR_BGR2HSV)
    for i in range(10):
        a=hsv.copy(); a[:,:,0]=((a[:,:,0].astype(int)+(0,-9,7,-16,12,3,-5,18,-12,9)[i])%180).astype(np.uint8); a[:,:,2]=np.clip(a[:,:,2]*(1,.86,1.08,.72,1,.9,1.1,.8,.95,.66)[i],0,255).astype(np.uint8); b=cv2.cvtColor(a,cv2.COLOR_HSV2BGR); k=(i*37)%200; b=b[k:k+960] if i%2 else cv2.flip(b,1)[k:k+960]; b=cv2.resize(b,(240,240),interpolation=cv2.INTER_AREA); q=np.zeros((240,240,4),np.uint8); q[:,:,:3]=b; s=cairo.ImageSurface(cairo.FORMAT_RGB24,240,240,data=q,stride=960); s._k=q; o.append(s)
    return o
TH=_th(); R_N=[tt(*q) for q in (('كل','I have'),('صورك','all your'),('عندي','photos'),('أنا','signed,'),('هاتفك','your old'),('القديم','phone'))]; R_P=[(875,560,-.07,165,0,.25),(430,590,.04,180,1,.6),(540,890,-.03,230,2,.95),(900,1190,.06,96,1,1.7),(610,1200,-.04,108,0,1.95),(245,1215,.05,98,2,2.2)]
if EN: R_P=[(255,560,-.06,108,0,.25),(742,600,.04,108,1,.6),(540,870,-.03,190,2,.95),(195,1180,.05,68,1,1.7),(525,1190,-.04,70,0,1.95),(860,1205,.05,74,2,2.2)]
R_B=tt('برق ينقلها كلها.','Barq moves every one.'); R_F=tt('«كل صوري»، من الإصدار 1.3','“All my photos”, from version 1.3',500)
def thumb(x,i,cx,cy,w,ro=0):
    x.save(); x.translate(cx,cy); x.rotate(ro); rr(x,-w/2,-w/2,w,w,w*.12); x.clip(); x.translate(-w/2,-w/2); x.scale(w/240,w/240); x.set_source_surface(TH[i%10],0,0); x.paint(); x.restore()
def v_ransom(f,t):
    T0=9.6
    f.clear(0)
    if t>=T0: endcard(f,t,T0,L=TAGS); return
    x=f.x; ox,oy=sway([(p[5],12) for p in R_P]+[(3.5,10),(5.2,42)],t); x.translate(ox,oy)
    if t<3.6:
        ex=in3(part(t,3.2,3.5))
        for L,(cx,cy,ro,s,st,T) in zip(R_N,R_P):
            if t<T-.07: continue
            q=mix(1.7,1,in3(part(t,T-.07,T))); w=L.w*s+60; a=L.lo[1]*s-26; h=(L.hi[1]-L.lo[1])*s+52; bg,ink=((1,1,1),BK) if st==0 else ((.72,.72,.72),BK) if st==1 else ((1,1,1),BK); x.save(); x.translate(cx,cy-ex*1900*(1+.2*ro)); x.rotate(ro); x.scale(q,q); x.new_path(); x.move_to(-w/2,a+8); x.line_to(w/2-6,a); x.line_to(w/2,a+h-10); x.line_to(-w/2+9,a+h); x.close_path(); x.set_source_rgb(*bg); x.fill()
            if st==2: box(x,-w/2+16,a+16,w-32,h-32,4,BK); ink=WH
            L.draw(x,0,0,s,ink); x.restore()
    cols,rows=5,8; cw=216; gx=lambda i:(cw/2+(i%cols)*cw,(1920-rows*cw)/2+cw/2+(i//cols)*cw)
    if t>=3.3:
        e=out5(part(t,3.3,3.7)); py_=960+(1-e)*1500; go=t>=5.2
        if t<5.9: d=in3(part(t,5.2,5.9))*1500; handset(x,540,py_+d,560,1120)
        n=40
        for i in range(n):
            a,b=540+((i%5)-2)*96,py_+((i//5)-3.5)*106+30; 
            if not go: thumb(x,i,a+3*math.sin(t*41+i),b+3*math.sin(t*37+i*2),86,.03*math.sin(t*23+i))
            else:
                T=5.2+.35*rnd(n,160)[i]; u=part(t,T,T+.55); v=back(u,1.2); P,Q=gx(i); an=rnd(n,161)[i]*6.28; k=math.sin(math.pi*u)*260; thumb(x,i,mix(a,P,v)+k*math.cos(an),mix(b,Q,v)+k*math.sin(an),mix(86,204,smooth(u)),math.sin(math.pi*u)*(rnd(n,162)[i]-.5)*3)
        for i in range(7):
            u=max(0,t-5.2); bx=540+(i-3)*80+(i-3)*900*u*1.; by=py_-900*u+.5*5600*u*u
            if u<.9: x.save(); x.translate(bx,by); x.rotate((i-3)*1.6*u); box(x,-13,-540,26,1080,13,(.10,.10,.10)); box(x,-13,-540,7,1080,3,(.45,.45,.45)); x.restore()
    if t>=5.9:
        e=out5(part(t,5.95,6.25)); x.rectangle(-80,960-150*e,1240,300*e); x.set_source_rgb(0,0,0); x.fill(); say(f,R_B,t,6.05,y=975); fade(f,R_F,540,1062,40,t,6.5,99,.7)
    big_bolt(x,t,5.2,540,960,2400,WH,.17)

# ---------- 17. curtain call ----------
Z_A=tt('شكرًا لكل المشاركين.','Thanks for taking part.'); Z_B=tt('بلا زعل.','No hard feelings.'); Z_C=tt('30 يومًا من الإعلانات.','Thirty days of ads.'); Z_D=tt('وفي التطبيق: صفر.','In the app: zero.'); Z_T=tt('شكرًا على اللعب.','Thanks for playing.')
def v_final(f,t):
    T0=9.6
    if t>=T0: f.clear(0); endcard(f,t,T0,L=Z_T); return
    f.clear(255); x=f.x; ox,oy=sway([(.7,7),(1.2,7),(1.7,7),(2.1,9),(4.1,26),(7.4,18)],t); x.translate(ox,oy); GY_=1330; stroke(x,[(-60,GY_),(1140,GY_)],12); out=in3(part(t,5.4,5.8))
    say(f,Z_A,t,-1,3.7,col=BK); say(f,Z_B,t,3.85,5.3,col=BK,big=120); say(f,Z_C,t,5.6,7.2,y=900,col=BK); say(f,Z_D,t,7.4,y=900,col=BK,big=120)
    bow=lambda t:sum(math.sin(math.pi*part(t,a,a+.55)) for a in (2.5,3.15))
    for i,(L,T,sd,yy) in enumerate(((names[0],.7,1,0),(names[1],1.2,-1,1),(names[2],1.7,1,2))):
        s=fz(L,130,520); e=out5(part(t,T-.35,T)); b=bow(t-.05*i)*.30; y=GY_-30-(2-yy)*170; lift=0
        cx=540+sd*(1-e)*1200; q=part(t,4.0,4.12); lean=.0
        if t>4.0: d=t-4.1; y-=(262+12*(2-yy))*out5(part(t,4.02,4.3)); lean=(-1)**i*.10*math.exp(-max(0,d)*4)*math.cos(max(0,d)*16)
        x.save(); x.translate(cx-L.w*s/2,y+out*1700); x.rotate(b*.35+lean); x.translate(L.w*s/2,0); x.scale(1,1-.35*b); L.draw(x,0,-14,s,BK); x.restore()
    for k,sd,T in ((5,-1,2.1),(4,1,2.25)):   # the fork came too
        if t>T-.3: e=out5(part(t,T-.3,T)); b=bow(t-.1)*.24; x.save(); x.translate(540+sd*445+sd*(1-e)*500,GY_+out*1700); x.rotate(-sd*b); x.scale(.62,.62); x.translate(0,-990 if k==5 else -560); x.rectangle(-300,-20,600,1010 if k==5 else 570); x.clip(); plug(x,k); x.restore()
    if t>=3.95:
        e=in3(part(t,3.95,4.1)); q=t-4.1; y=GY_-120-(1-e)*1500-(22*math.exp(-q*8)*abs(math.sin(q*15)) if q>0 else 0); x.save(); x.translate(540,y+out*1700); box(x,-112,-112,224,224,54); bolt_(x,0,0,170,WH); x.restore()
    c=inout(part(t,9.1,9.55))
    if c>0:
        for sd in (-1,1):
            e=540+sd*600*(1-c); x.new_path(); x.move_to(540+sd*1300,-80); x.line_to(e+70,-80); x.line_to(e-60,1040); x.line_to(e+60,900); x.line_to(e-70,2000); x.line_to(540+sd*1300,2000); x.close_path(); x.set_source_rgb(0,0,0); x.fill()

CAMP={'cable':(10.6,v_cable),'searching':(11.6,v_search),'forwarded':(11.6,v_whats),'versus':(10.4,v_vs),'tree':(12.6,v_tree),'blink':(10.4,v_blink),'ninety-nine':(12.2,v_99),'sign-up':(11.6,v_sign),'awards':(11.8,v_award),'cloud':(12.6,v_cloud),'ransom':(12.2,v_ransom),'finale':(12.4,v_final)}
A_.ADS.update(CAMP)
if __name__=='__main__':
    name=sys.argv[2]; ts=[float(a) for a in sys.argv[3:]]; f=Frame(); ims=[]
    for t in ts: im=cv2.resize(frame(name,round(t*FPS),f)[:,:,:3],(270,480),interpolation=cv2.INTER_AREA); cv2.putText(im,f'{t:.2f}',(6,472),0,.5,(0,140,255),1,cv2.LINE_AA); ims.append(im)
    c=9; r=-(-len(ims)//c); s=np.full((r*486,c*276,3),90,np.uint8)
    for k,im in enumerate(ims): s[(k//c)*486:(k//c)*486+480,(k%c)*276:(k%c)*276+270]=im
    cv2.imwrite(sys.argv[1],s)
