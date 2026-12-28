"""Posters, carousels and cards of the thirty days. AD_LANG=ar|en python3 camp_stills.py OUTDIR [names]"""
import os,sys
from camp import *
SHOT='/home/claude/barq/store/screenshots/%s/6.9/'%('en-US' if EN else 'ar-SA'); SHOT13='/tmp/r13/%s/'%('en' if EN else 'ar')
class Page:
    def __init__(s,bg=0,h=1350,k=2):
        s.k,s.h,s.top=k,h,(h-1350)/2; s.buf=np.zeros((h*k,1080*k,4),np.uint8); s.su=cairo.ImageSurface(cairo.FORMAT_RGB24,1080*k,h*k,data=s.buf,stride=1080*k*4); s.x=x=cairo.Context(s.su); x.scale(k,k); g=bg/255; x.set_source_rgb(g,g,g); x.paint(); x.translate(0,s.top); s.ink=BK if bg>127 else WH
    def save(s,p): s.su.flush(); cv2.imwrite(p,s.buf[:,:,:3],[cv2.IMWRITE_JPEG_QUALITY,93,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,0x111111] if p.endswith('jpg') else [cv2.IMWRITE_PNG_COMPRESSION,9])
    def t(s,ar,en,y,big,wide=920,w=600,col=None,cx=540,a=1.): L=tt(ar,en,w); z=fz(L,big,wide); L.draw(s.x,cx,y,z,col or s.ink,a); return L.w*z
    def dots(s,X,Y,R,col=None):
        x=s.x; x.set_source_rgb(*(col or s.ink)); x.new_path()
        for i,(a,b,r) in enumerate(zip(X.tolist(),Y.tolist(),R.tolist())):
            if r>.2: x.new_sub_path(); x.arc(a,b,r,0,6.2832)
            if i%400==399: x.fill()
        x.fill()
    def foot(s,col=None,y=1278):
        """The name, and the exact words that find the app."""
        x=s.x; c=col or s.ink; o=WH if c==BK else BK; z=38; A=find; w=A.w*z+110; b=54; tot=w+b+8; d=1 if EN else -1; l=540-d*tot/2; bolt_(x,l+d*b/2,y-14,b,c); cx=l+d*(b+8+w/2); rr(x,cx-w/2,y-48,w,68,34); x.set_source_rgb(*c); x.fill()
        a=cx-d*(w/2-40); e=y-17; x.set_source_rgb(*o); x.new_path(); x.arc(a,e,11,0,7); x.set_line_width(5); x.stroke(); stroke(x,[(a+8,e+8),(a+17,e+17)],5,o); A.draw(x,cx+d*20,y-(1 if EN else 6),z,o)
def pic(x,cx,cy,w,r=.06): h=w*1.25; x.save(); rr(x,cx-w/2,cy-h/2,w,h,w*r); x.clip(); x.translate(cx-w/2,cy-h/2); x.scale(w/960,w/960); x.set_source_surface(KITE,0,0); x.paint(); x.restore()
def shot(pg,name,y=345,w=518,v13=False):
    """A real screen, cut out of the App Store picture of the same version."""
    im=cv2.imread((SHOT13 if v13 else SHOT)+name+'.jpg'); a=im[724:,108:1212]; q=np.zeros((a.shape[0],a.shape[1],4),np.uint8); q[:,:,:3]=a; q=np.ascontiguousarray(q); su=cairo.ImageSurface(cairo.FORMAT_RGB24,q.shape[1],q.shape[0],data=q,stride=q.shape[1]*4); x=pg.x; k=w/1104; x.save(); x.translate(540-w/2,y); x.scale(k,k); x.set_source_surface(su,0,0); x.get_source().set_filter(cairo.FILTER_BEST); x.paint(); x.restore()
def m_of(draw,h=1350):
    """Halftone points of a drawing."""
    m=np.zeros((H,W),np.uint8); s=cairo.ImageSurface(cairo.FORMAT_A8,W,H,data=m,stride=W); draw(cairo.Context(s)); s.flush(); return m
def end(pg,ar='كل السرعة. بلا ضجّة.',en='All the speed. None of the noise.'):
    x=pg.x; bolt_(x,540,330,270,pg.ink); barq.draw(x,540,P_(735,700),P_(255,215),pg.ink); pg.t(ar,en,P_(925,860),P_(76,60),860); finder(x,P_(1010,950),1.)
def paper(x,pts,fill=None,lw=0,col=BK):
    x.new_path(); [(x.line_to if i else x.move_to)(*p) for i,p in enumerate(pts)]; x.close_path()
    if fill: x.set_source_rgb(*fill); x.fill_preserve()
    x.set_line_width(lw or .01); x.set_source_rgb(*col); x.set_line_join(cairo.LINE_JOIN_ROUND); x.stroke()

# ---------- posters ----------
def p_museum(pg):
    x=pg.x; pg.t('اترك الكابل في 2026.','Leave the cable in 2026.',215,118,900); 
    box(x,300,850,480,1200,6); box(x,270,830,540,34,6); box(x,318,420,444,412,10,BK,7)   # case
    stroke(x,[(350,560),(440,450)],6); stroke(x,[(350,620),(470,475)],6)
    for i in range(5): x.save(); x.translate(520+3*(i%2),770-i*15); x.scale(1,.30); x.new_path(); x.arc(0,0,130-5*i,0,7); x.restore(); x.set_line_width(15); x.set_source_rgb(0,0,0); x.stroke()
    x.new_path(); x.move_to(640,728); x.curve_to(770,712,700,690,625,601); x.set_line_width(13); x.stroke()
    x.save(); x.translate(540,500); x.rotate(-.7); x.scale(.42,.42); x.rectangle(-110,-20,220,330); x.clip(); plug(x,0); x.restore()
    box(x,390,925,300,150,6,WH); pg.t('كابل، نحو عام 2026','Cable, c. 2026',990,34,260,650,BK); pg.t('يُرجى عدم اللمس','Please do not touch',1040,30,240,500,BK)
    for d in (-1,1):
        a=540+d*400; box(x,a-9,900,18,420,6); disc(x,a,895,20); x.new_path(); x.arc(a,1322,46,math.pi,0); x.fill(); x.new_path(); x.move_to(a,925); x.curve_to(a+d*70,1040,a+d*190,1040,a+d*260,925); x.set_line_width(13); x.stroke()
    if pg.h>1350: stroke(x,[(-40,1322),(300,1322)],7); stroke(x,[(780,1322),(1120,1322)],7)
    pg.foot(WH,1215) if False else None
    x.save(); x.translate(540,1205); x.scale(.86,.86); x.translate(-540,-1205); pg.foot(WH,1205); x.restore()
def p_speed(pg):
    x=pg.x; a=Line('42',AR(700)); b=Line('80',AR(700)); z=300; q=z*80/42
    pg.t('SHAREit، كما يقول عن نفسه: حتى','SHAREit, in its own words: up to',150,46,900,500,(.72,)*3); a.draw(x,540,400,z,(.72,)*3)
    pg.t('برق، كما قسناه نحن: حتى','Barq, as we measured it: up to',530,56,900); 
    X,Y,R=grid(m_of(lambda x:b.draw(x,540,985,q,BK)),13,.3); u=rnd(len(X),7); v=rnd(len(X),8); lx=(X-540)/(b.w*q/2); go=np.where(rnd(len(X),9)<.42,np.clip((lx-.15+(u-.5)*.5)/.85,0,1)**1.3,0); X=X+go*(150+520*v); Y=Y+go*(v-.5)*150; pg.dots(X,Y,R*1.08*(1-.6*go))
    pg.t('لا نحب التباهي. هذه مجرد أرقام.','We don’t like to brag. These are just numbers.',1105,62,900)
    pg.t('ميغابايت في الثانية. رقم SHAREit من صفحته على App Store. رقم برق من قياسنا بين جهازي آيفون.','MB per second. SHAREit: its App Store page. Barq: our own test between two iPhones.',1172,30,900,500,(.62,)*3); pg.foot()
def bird(x,a,b,s,d=1,col=WH):
    x.save(); x.translate(a,b); x.scale(s*d,s); x.new_path(); x.arc(0,-34,24,0,7); x.set_source_rgb(*col); x.fill(); x.arc(24,-60,14,0,7); x.fill(); x.move_to(36,-64); x.line_to(54,-58); x.line_to(36,-54); x.close_path(); x.fill(); x.move_to(-18,-44); x.line_to(-62,-30); x.line_to(-14,-20); x.close_path(); x.fill(); x.restore(); stroke(x,[(a-4*d*s,b-14*s),(a-4*d*s,b)],3,col); stroke(x,[(a+6*d*s,b-14*s),(a+6*d*s,b)],3,col)
def p_billboard(pg):
    x=pg.x; box(x,250,700,26,420,0,WH); box(x,804,700,26,420,0,WH); stroke(x,[(-40,1120),(1120,1120)],8,WH); box(x,90,190,900,560,14,WH); box(x,112,212,856,516,6,BK,5)
    pg.t('مساحة إعلانية.','Ad space.',P_(430,440),P_(150,150),760,700,BK); pg.t('ستبقى فارغة.','It’s staying empty.',P_(600,590),P_(104,84),760,600,BK)
    bird(x,215,190,1.1); bird(x,300,190,.9,-1); bird(x,850,190,1.2,-1)
    pg.t('داخل برق: صفر إعلانات.','Inside Barq: zero ads.',955,72,480) if False else pg.t('داخل برق: صفر إعلانات.','Inside Barq: zero ads.',900,60,480); pg.t('نعم، هذا إعلان.','Yes, this is an ad.',975,40,480,500,(.75,)*3); pg.t('لكنه ليس داخل التطبيق.','It’s just not in the app.',1030,40,480,500,(.75,)*3); pg.foot(y=1245)
def p_manual(pg):
    x=pg.x; pg.t('دليل استخدام برق، كاملًا:','The complete Barq manual:',210,96,900); L,R_,T_,B_,M=95,985,385,930,540; dy=46
    def leaf(d,o,fill,lw):
        e=L-o if d<0 else R_+o; x.new_path(); x.move_to(M,T_+dy+o*.3); x.curve_to(M+d*110,T_-10,M+d*300,T_-14,e,T_+20); x.line_to(e,B_+20+o); x.curve_to(M+d*300,B_-14+o,M+d*110,B_-10+o,M,B_+dy+o); x.close_path(); x.set_source_rgb(*fill); x.fill_preserve(); x.set_source_rgb(0,0,0); x.set_line_width(lw); x.set_line_join(cairo.LINE_JOIN_ROUND); x.stroke()
    for d in (-1,1): leaf(d,30,BK,8); leaf(d,14,WH,5); leaf(d,0,WH,8)
    s=1 if EN else -1
    for d,L_,up in ((-s,G_S,1),(s,G_R,-1)):
        a=M+d*222; b=630; stroke(x,[(a,b-80),(a,b+80)],34); stroke(x,[(a-68,b-14*up),(a,b-82*up),(a+68,b-14*up)],34); L_.draw(x,a,860,fz(L_,104,330),BK)
    pg.t('انتهى.','The end.',1148,96,900); pg.foot(y=1268)
def p_two(pg):
    x=pg.x; n=9000; g=np.random.default_rng(12); X=g.uniform(-20,1100,n); Y=-300+960*g.uniform(0,1,n)**.92; keep=np.ones(n,bool)
    P=[];cell={}
    for a,b in zip(X,Y):      # a crowd that keeps a little distance
        k=(int(a//11),int(b//11))
        if any((a-c)**2+(b-d)**2<104 for i in (-1,0,1) for j in (-1,0,1) for c,d in cell.get((k[0]+i,k[1]+j),())): continue
        cell.setdefault(k,[]).append((a,b)); P.append((a,b))
    P=np.array(P); r=4.6*np.clip((675-P[:,1])/110,0,1); pg.dots(P[:,0],P[:,1],r)
    pg.t('عندهم ملياران.','They have two billion.',780,112,920); y=905
    for d in (-1,1): disc(x,540+d*150,y,44,WH)
    x.save(); x.translate(540,y); x.rotate(1.02); bolt_(x,0,0,190,WH); x.restore()
    pg.t('يكفينا اثنان.','We only need two.',1085,112,920); pg.t('SHAREit يقول على صفحته في App Store: أكثر من 2 مليار مستخدم.','SHAREit’s App Store page claims more than 2 billion users.',1172,29,900,500,(.6,)*3); pg.foot(y=1268)
def p_tally(pg):
    x=pg.x; g=np.random.default_rng(4); pg.t('29 إعلانًا.','29 ads.',212,126,900,700); pg.t('وما زلت تبحث عن الكابل؟','Still looking for the cable?',325,82,900)
    for k in range(6):
        c=k%3; c=c if EN else 2-c; ox_=130+c*310; oy_=430+(k//3)*330
        for i in range(4): a=ox_+i*58; j=g.uniform(-9,9,4); stroke(x,[(a+j[0],oy_+j[1]),(a+j[2]*.6,oy_+120),(a+j[3],oy_+240+j[1])],20)
        if k<5: j=g.uniform(-10,10,4); stroke(x,[(ox_-38+j[0],oy_+190+j[1]),(ox_+90,oy_+120+j[2]),(ox_+212+j[3],oy_+44)],20)
        else: x.save(); x.translate(ox_+88,oy_+120); x.rotate(.22); x.new_path(); bolt_(x,0,0,330,BK,1.,True); x.set_source_rgb(1,1,1); x.set_line_width(44); x.set_line_join(cairo.LINE_JOIN_ROUND); x.stroke_preserve(); x.set_source_rgb(0,0,0); x.fill(); x.restore()
    pg.t('غدًا الأخير.','Tomorrow is the last one.',1160,60,800,500); pg.foot(y=1275)
def p_confess(pg):
    x=pg.x; pg.t('اعترف.','Confess.',330,220,900,700); 
    for i,l in enumerate((('كم مرة أرسلت ملفًا','How many times have you'),('إلى نفسك؟','emailed yourself a file?'))): pg.t(*l,520+i*105,P_(92,76),900)
    for i,(l,p) in enumerate(((('مرة أو مرتين','Once or twice'),.24),(('كل أسبوع','Every week'),.52),(('عندي محادثة مع نفسي','I’m in a group chat with me'),.86))):
        y=720+i*140; box(x,120,y,840,112,34,WH,5); pg.t(*l,y+P_(72,74),48,740,600)
    pg.foot(y=1255)
POST={'03-poster':(255,p_museum),'08-poster':(0,p_speed),'14-poster':(0,p_billboard),'21-poster':(255,p_manual),'26-poster':(0,p_two),'29-poster':(255,p_tally),'16-post':(0,p_confess)}

# ---------- carousels ----------
def title(pg,rows,y,big,gap,**k):
    for i,(a,e) in enumerate(rows): pg.t(a,e,y+i*gap,big,**k)
def num(pg,n,y=150,cx=540):
    x=pg.x; disc(x,cx,y,46,pg.ink); L=Line(str(n),AR(700)); L.draw(x,cx,y+19,56,BK if pg.ink==WH else WH)
def cup(x,cx,cy,s,col=WH):
    x.save(); x.translate(cx,cy); x.scale(s,s); x.set_source_rgb(*col); x.new_path(); x.move_to(-150,-90); x.line_to(150,-90); x.curve_to(150,40,90,110,0,110); x.curve_to(-90,110,-150,40,-150,-90); x.close_path(); x.fill(); x.new_path(); x.arc(158,-20,52,0,7); x.set_line_width(26); x.stroke(); rr(x,-190,128,380,22,11); x.fill(); x.restore()
    for i in (-1,0,1):
        n=26; k=np.arange(n)/n; X=cx+i*78*s+18*s*np.sin(k*7+i); Y=cy-120*s-k*200*s
        yield X,Y,(9-7*k)*s
def c1_0(pg): 
    for q in cup(pg.x,540,850,1.2): pg.dots(*q)
    title(pg,[('12 صورة وفيديو. 2.4 غيغابايت.','12 photos and videos. 2.4 GB.'),('قبل أن يبرد الشاي.','Before your tea gets cold.')],180,96,125); pg.foot()
def step(n,ar,en,s,v13=False): return lambda pg:(num(pg,n,105),pg.t(ar,en,250,84,960),shot(pg,s,345,518,v13))
C1=[(0,c1_0),(255,step(1,'افتح برق على الهاتفين.','Open Barq on both phones.','1-home')),(255,step(2,'المستلم يضغط «استقبال».','The other one taps Receive.','7-receive')),(255,step(3,'أنت: «إرسال»، ثم اسمه.','You tap Send, then the person.','3-who')),(0,lambda pg:(pg.t('وصلت.','It’s here.',P_(140,145),P_(104,120),900,700),pg.t('الشاي ما زال ساخنًا.','The tea is still hot.',275,66,900),shot(pg,'6-done',345,518))),(0,lambda pg:end(pg))]
def c2_0(pg):
    x=pg.x; paper(x,[(-90,880),(1170,470),(1170,1800),(-90,1800)],WH); X_A.draw(x,540,430,P_(230,200),WH); X_B.draw(x,540,1040,P_(210,185),BK); pg.t('«لن ينجح هذا أبدًا.»','“This will never work.”',1185,56,800,500,BK); 
    x.save(); x.set_operator(cairo.OPERATOR_DIFFERENCE); X_W.draw(x,540,740,P_(200,190),WH); x.restore(); pg.foot(BK)
def code(x,cx,cy,w,col=BK):
    """Looks like a code, is not one."""
    n=13; c=w/n; g=np.random.default_rng(3).random((n,n))<.5
    for i in range(n):
        for j in range(n):
            if (i<4 and j<4) or (i<4 and j>8) or (i>8 and j<4): continue
            if g[i,j]: disc(x,cx-w/2+(j+.5)*c,cy-w/2+(i+.5)*c,c*.42,col)
    for a,b in ((0,0),(0,1),(1,0)): X=cx-w/2+b*(w-3*c); Y=cy-w/2+a*(w-3*c); box(x,X+c*.3,Y+c*.3,c*2.4,c*2.4,c*.6,col,c*.6); disc(x,X+1.5*c,Y+1.5*c,c*.55,col)
def c2_1(pg):
    num(pg,1,105); title(pg,[('على الأندرويد: ثبّت برق','On the Android, get Barq'),('من هذا العنوان.','from this address.')],240,80,100); x=pg.x; box(x,70,480,940,150,75,BK); Line('mustafanabilios.github.io/Barq',AR(600)).draw(x,540,574,52,WH); pg.t('ثم اضغط «برق للأندرويد».','Then tap Barq for Android.',760,62,900); pg.t('أندرويد 10 أو أحدث. مجاني.','Android 10 or newer. Free.',850,50,900,500,(.4,)*3); droid(x,540,1330,430,0,0,BK); disc(x,540,985,13,WH); bolt_(x,540,1160,210,WH)
def c2_2(pg):
    num(pg,2,105); pg.t('افتحه. سيظهر رمز.','Open it. A code appears.',250,84,960); x=pg.x; droid(x,540,900,620,0,0,WH); disc(x,540,380,15,BK); box(x,270,600,540,540,40,WH); code(x,540,870,430); 
def c2_3(pg): num(pg,3,85); pg.t('على الآيفون: «هاتفه أندرويد».','On the iPhone: “It’s an Android phone”.',215,74,960); pg.t('ثم امسح الرمز.','Then scan the code.',300,54,900,500); shot(pg,'3-who',345,518)
def c2_4(pg): pg.t('والآن، في الاتجاهين.','Now it works both ways.',165,92,940); pg.t('نعم، نجح.','Yes, it worked.',265,62,900,500); shot(pg,'4-linked',345,518)
C2=[(0,c2_0),(255,c2_1),(0,c2_2),(255,c2_3),(0,c2_4),(0,lambda pg:end(pg,'برق لا ينحاز.','Barq takes no sides.'))]
def snail(x,cx,cy,s,col=WH):
    x.save(); x.translate(cx,cy); x.scale(s,s); x.set_source_rgb(*col); x.set_line_width(20); x.new_path(); [(x.line_to if i else x.move_to)((14+a*13)*math.cos(a),-(14+a*13)*math.sin(a)) for i,a in enumerate(np.arange(0,13.2,.15))]; x.stroke(); rr(x,-230,176,480,44,22); x.fill(); x.new_path(); x.move_to(215,200); x.curve_to(260,150,240,60,290,20); x.set_line_width(46); x.set_line_cap(cairo.LINE_CAP_ROUND); x.stroke(); stroke(x,[(290,10),(270,-60)],9,col); stroke(x,[(300,10),(330,-55)],9,col); disc(x,270,-66,11,col); disc(x,332,-60,11,col); x.restore()
def wifi(x,cx,cy,s,col):
    x.set_source_rgb(*col); x.set_line_cap(cairo.LINE_CAP_BUTT); disc(x,cx,cy+44*s,13*s,col)
    for r in (48,86,124): x.new_path(); x.arc(cx,cy+48*s,r*s,-math.pi*.75,-math.pi*.25); x.set_line_width(21*s); x.stroke()
def c3_0(pg): 
    x=pg.x; x.save(); x.translate(540,0); x.scale(1 if EN else -1,1); x.translate(-540,0); snail(x,520,760,1.25); x.restore(); stroke(x,[(-40,1035),(1120,1035)],8,WH); pg.t('النقل بطيء؟','Slow transfer?',210,150,900,700); pg.t('ثلاث حركات، وتودّع الحلزون.','Three moves. Goodbye, snail.',340,74,900); pg.foot()
def c3_1(pg):
    x=pg.x; num(pg,1,105); pg.t('بين جهازي آيفون:','Between two iPhones:',235,70,900,500); title(pg,[('أخرج الآيفون من الشبكة.','Take the iPhone off the network.')],345,84,0); X,Y=np.meshgrid(np.arange(-9,9),np.arange(-9,9)); disc(x,540,690,215); wifi(x,540,690,1.45,WH); title(pg,[('اسحب من زاوية الشاشة العلوية إلى الأسفل،','Swipe down from the top corner'),('واضغط زر الواي فاي الأزرق.','and tap the blue Wi‑Fi button.')],1010,56,78,w=600); pg.t('يبقى الواي فاي يعمل، لكن بلا شبكة.','Wi‑Fi stays on. It just stops babysitting a network.',1175,44,900,500,(.4,)*3)
def c3_2(pg):
    x=pg.x; num(pg,2,105); pg.t('مع الأندرويد:','With an Android:',235,70,900,500); pg.t('اقطع اتصاله بالشبكة.','Disconnect it from its network.',345,84,940); droid(x,540,745,330,0,0,WH); disc(x,540,475,11,BK); wifi(x,540,740,1.15,BK); pg.t('وأبقِ الواي فاي نفسه مفعّلًا.','But leave Wi‑Fi itself on.',1175,60,900)
def c3_3(pg):
    x=pg.x; num(pg,3,105); pg.t('قرّب الهاتفين.','Bring the phones closer.',260,100,940); handset(x,395,750,250,520); handset(x,685,750,250,520); face(x,395,730,1.05,(1,0),0,1); face(x,685,730,1.05,(-1,0),0,1); pg.t('لا بأس، لن يحكم عليك أحد.','It’s fine. No one is judging.',1165,60,900)
def c3_4(pg):
    x=pg.x; b=Line('80',AR(700)); X,Y,R=grid(m_of(lambda x:b.draw(x,540,760,560,BK)),13,.3); pg.dots(X,Y,R*1.08); pg.t('بين جهازي آيفون، وصلنا إلى','Between two iPhones, we reached',250,64,900,500); pg.t('ميغابايت في الثانية.','MB per second.',900,80,900); pg.t('قياسنا على أجهزتنا. جرّبه على جهازك، وأخبرنا كم وصلت.','Measured on our own phones. Try yours, and tell us what you get.',1000,40,900,500,(.7,)*3); pg.foot()
C3=[(0,c3_0),(255,c3_1),(0,c3_2),(255,c3_3),(0,c3_4)]
def c4_0(pg): title(pg,[('كل ما يعرفه','Everything'),('برق عنك:','Barq knows about you:')],590,P_(150,140),P_(180,170),w=700); pg.t('اسحب ←' if not EN else '','Swipe →',1190,56,400,500) if EN else arrow(pg)
def arrow(pg): pg.t('اسحب','Swipe',1190,56,400,500); stroke(pg.x,[(640,1172),(730,1172)],8,WH); stroke(pg.x,[(702,1146),(730,1172),(702,1198)],8,WH)
def c4_3(pg): pg.t('نعم. انتهت القائمة.','Yes. That was the whole list.',700,96,900)
def c4_4(pg):
    title(pg,[('بلا حساب.','No account.'),('بلا إعلانات.','No ads.'),('بلا تتبّع.','No tracking.'),('بلا خادم.','No server.')],290,150,185,w=700); title(pg,[('الاسم الذي تكتبه يظهر فقط للأجهزة التي تتصل بها،','The name you type is shown to the phones you connect to.'),('وسجلّ النقل يبقى على هاتفك.','Your transfer history stays on your phone.')],985,42,62,w=500); pg.foot()
C4=[(0,c4_0),(255,lambda pg:None),(0,lambda pg:pg.t('لا، هاتفك ليس معطّلًا.','No, your phone isn’t broken.',690,44,600,500,(.62,)*3)),(255,c4_3),(0,c4_4),(0,lambda pg:end(pg,'هذا كل ما في الأمر.','That is all there is.'))]
def c5_0(pg):
    x=pg.x; title(pg,[('هاتف جديد؟','New phone?'),('لا تترك صورك رهينة.','Don’t leave your photos hostage.')],190,130,130,w=700); py_=1010; handset(x,540,py_,520,1120)
    for i in range(35): thumb(x,i,540+((i%5)-2)*90,py_-390+(i//5)*98,80)
    for i in range(7): bx=540+(i-3)*75; box(x,bx-12,py_-540,24,1500,12,(.10,)*3); box(x,bx-12,py_-540,7,1500,3,(.45,)*3)
def c5_2(pg):
    num(pg,2,105); pg.t('التواريخ تأتي معها.','The dates come too.',265,96,900); x=pg.x
    for i in range(20): thumb(x,i,204+(i%4)*224,470+(i//4)*224,206)
def c5_3(pg):
    x=pg.x; num(pg,3,105); pg.t('توقفت في المنتصف؟','Stopped halfway?',265,100,900); g=[(216+(i%5)*162,500+(i//5)*162) for i in range(20)]
    for i,(a,b) in enumerate(g):
        if i<12: thumb(x,i,a,b,144)
        else: box(x,a-70,b-70,140,140,17,WH,4)
    title(pg,[('في المرة القادمة ينتقل الناقص فقط.','Next time, only what is missing goes.'),('لا شيء يتكرر.','Nothing twice.')],1160,60,86)
C5=[(0,c5_0),(255,step(1,'اضغط «كل صوري».','Tap All my photos.','3-move',True)),(0,c5_2),(0,c5_3),(0,lambda pg:end(pg,'وهاتفك القديم؟ حرّ أخيرًا.','And your old phone? Free at last.'))]
CAR={'05-carousel':C1,'11-carousel':C2,'19-carousel':C3,'24-carousel':C4,'28-carousel':C5}
if __name__=='__main__':
    out=sys.argv[1]; only=sys.argv[2:]; lg='en' if EN else 'ar'; os.makedirs(out,exist_ok=True)
    for n,(bg,fn) in POST.items():
        if only and n not in only: continue
        for h,tag in ((1350,''),(1920,'-story')): pg=Page(bg,h); fn(pg); pg.save(f'{out}/{n}-{lg}{tag}.png')
    for n,C in CAR.items():
        if only and n not in only: continue
        for i,(bg,fn) in enumerate(C): pg=Page(bg); fn(pg); pg.save(f'{out}/{n}-{lg}-{i+1}.jpg')
