"""Five scores, one per short. Recordings: Versilian Community Sample Library (CC0). The rest is synthesised in snd.py."""
import sys; from snd import *; import snd
O='/home/claude/film/work/'
k_=lambda n: n if n else None
vib=lambda n,t,g,pan=0,d=1.2,st=0: note(f'Vibes_hard_{n}',t,g,st,pan,.45,d)
def V(m,t,g,pan=0,d=1.2):
    """Vibraphone by MIDI number, from the nearest recorded bar."""
    bank={71:'B3_v2_rr1',84:'C5_v3_rr1',88:'E5_v2_rr1',77:'F4_v3_rr1'}; bank={59:'B3_v2_rr1',72:'C5_v3_rr1',76:'E5_v2_rr1',65:'F4_v3_rr1'}
    b=min(bank,key=lambda q:abs(q-m)); note(f'Vibes_hard_{bank[b]}_Main.wav',t,g,m-b,pan,.4,d)
def glide(t0,t1,f0,f1,g,vibr=0,wave='sin',pan=0,power=1.):
    x=T(t1-t0); u=(x/x[-1])**power; f=f0*(f1/f0)**u*(1+vibr*np.sin(2*np.pi*6.5*x)); p=2*np.pi*np.cumsum(f)/SR; a=np.sin(p)+.25*np.sin(2*p) if wave=='sin' else np.tanh(3*np.sin(p)); a*=np.minimum(1,np.minimum(x*60,(x[-1]-x)*40)); put('fx',a.astype(np.float32),t0,g,pan,.2)
def slam(t,g=1.,pan=0.): put('drum',smp('BDrumNew_hit_v7_rr1_Sum.wav'),t,.8*g,pan*.4,.1,.6); sub(t,72,40,.28,.7*g,34); clap(t,.9*g); put('drum',smp('BrakeDrum1_Hammer_v2_rr1_Mid.wav'),t,.18*g,pan,.15,.35)
def beep(t,g=.3): x=T(.09); put('fx',(np.sin(2*np.pi*988*x)*np.minimum(1,x*300)*np.exp(-x*22)).astype(np.float32),t,g,.2,.1)
def buzz(t,g=.34): x=T(.20); a=filt(np.tanh(4*np.sin(2*np.pi*117*x)+3*np.sin(2*np.pi*124*x)),'lowpass',1700); put('fx',(a*np.minimum(1,x*200)*np.minimum(1,(.20-x)*60)).astype(np.float32),t,g,0,.08)
def pad(t,g=1.,d=2.2,ms=((62,-.4,.30),(69,.4,.28),(66,.15,.22),(76,-.15,.15))):
    for m,pan,a in ms:
        p,st={62:('D4',0),69:('A4',0),66:('D4',4),76:('E5',0)}[m]; note(f'Vibes_bowed_{p}_rr1_Main.wav',t,a*g,st,pan,.7,d)
def bloom(t,g=1.):
    pad(t-.02,g,1.9)
    for p,q,a,pan in (('D4',0,.42,.3),('F#4',.02,.30,-.2),('A4',.05,.34,.1),('E5',.12,.30,-.3)): note(f'sus_{p}_r01_main.wav',t+q,a*g,0,pan,.7,2.6)
    sub(t,60,36.7,.9,.5,30)
def flow(t0,t1,n,g=.08,f0=900,f1=3000,p0=-.3,p1=.3):
    for u in np.sort(rg.random(n)): tick(t0+(t1-t0)*u,g*rg.uniform(.5,1.2),p0+(p1-p0)*u+rg.uniform(-.2,.2),f0*(f1/f0)**u*rg.uniform(.92,1.08))
def ending(T0,big=True):
    if big: boom(T0,.85,.2)
    dots3(T0+.12,(T0+.12,T0+.245,T0+.37),1.05); pad(T0+.45,.8,2.0); put('drum',smp('HDrumL_Hit_v3_rr1_Sum.wav'),T0+.45,.4,0,.5); put('drum',smp('HDrumL_HitMuted_v3_rr2_Sum.wav'),T0+.87,.38,0,.4); tick(T0+.87,.3,0,1250)
if 1:   # ---- 1. slabs, a waiting room, then the way through
    init(11)
    for i,(t,pan) in enumerate(((.40,.6),(.90,-.6),(1.40,.5),(1.55,-.5),(1.75,.5),(1.875,-.5),(2.0,.5),(2.125,-.5),(2.25,.5),(2.375,-.5))): slam(t,.85+.02*i,pan)
    for t in (0.0,.2,.64,1.0,1.14): put('drum',smp('HDrumL_HitMuted_v3_rr1_Sum.wav'),t,.28,0,.2,.3)
    for t in (.40,.90,1.40): glide(t,t+.16,520,240,.12)
    for i in range(12): tek(.125+i*.1875,.35+.03*i,True)
    # lift music while the ad counts
    for i,(m,t) in enumerate(((66,2.75),(69,3.0),(74,3.25),(69,3.5),(67,3.75),(71,4.0),(74,4.125),(71,4.25))): V(m,t,.24,.2*(-1)**i,.8)
    for i in range(14): put('drum',smp(hats[2+i%2]),2.75+i*.125,.05,.3,0,.1)
    for t in (2.5,3.5): beep(t)
    crack(4.5,1.05); boom(4.5,1.,.28); flow(4.55,6.3,130,.09,800,3400,-.1,.1); sweep(4.5,6.3,300,3200,.22,True,-.2,.2,1.2); groove(5.0,9.0,.95)
    for t in (4.5,5.5,6.5,7.5,8.5): beep(t,.16)
    bloom(6.5,.95); 
    boom(9.0,.85); crack(9.0,.4)
    for i in range(12): put('drum',smp('BrakeDrum1_Hammer_v1_rr1_Mid.wav'),9.02+.36*(i/12)**.8,.22,rg.uniform(-.7,.7),.15,.2)
    ending(9.5); master(O+'ad1.wav',12.0,((0,1),(2.5,1),(2.7,.7),(4.45,.7),(4.5,1.2),(6.4,.9),(8.9,.95),(9.0,1.1),(9.6,1),(12,1)),(4.5,))
if 1:   # ---- 2. tiptoe, three drops, a wobble, a long way down
    init(12)
    for i,m in enumerate((62,66,69,66,62,66,69,71)): 
        t=.0+i*.25
        if t<1: V(m,t,.30,.15*(-1)**i,.45); put('drum',smp('HDrumL_HitMuted_v3_rr1_Sum.wav'),t,.14,0,.2,.2)
    for b,(T0,L,ms) in enumerate(((1.0,1.207,(61,65,68)),(2.0,2.207,(60,64,67)),(3.0,3.222,()))):
        glide(T0,T0+.18,900-150*b,240-40*b,.20); patter(T0,T0+.55,34,.12); slam(L,.62+.08*b)
        for i,m in enumerate(ms): V(m,T0+.42+i*.18,.28,.15*(-1)**i,.4)
    x=T(.92); u=x+0; w=np.sin(9.5*u); f=300+150*w*(.4+u); a=np.sin(2*np.pi*np.cumsum(f)/SR)*(.25+.75*np.abs(np.cos(9.5*u)))*np.minimum(1,x*20); put('fx',(a*np.minimum(1,(.92-x)*30)).astype(np.float32),3.26,.13,0,.25)
    glide(4.15,4.85,1700,210,.15,.03,power=1.1); put('drum',smp('BrakeDrum1_Hammer_v3_rr1_Mid.wav'),4.98,.16,.5,.7,.8); put('drum',smp('Tamb1_Hit_v2_rr1_Mid.wav'),5.03,.14,.5,.7,.5); sub(4.98,60,38,.3,.4)
    crack(6.0,1.1); boom(6.0,1.05,.3); flow(6.35,7.9,120,.09,1000,3000,-.6,.6); sweep(6.2,7.9,400,2800,.22,True,-.8,.8,.8); groove(6.0,10.0,1.0,1,False); bloom(8.0)
    for t in (9.5,9.625,9.75,9.875): tek(t,.8)
    ending(10.0); master(O+'ad2.wav',12.5,((0,.8),(4.1,.8),(5.0,.75),(5.95,.6),(6.0,1.2),(7.9,.95),(9.9,.95),(10,1.05),(12.5,1)),(6.0,))
if 1:   # ---- 3. the lounge by the door, then the street comes in
    init(13)
    for i in range(18): put('drum',smp(hats[2+i%2]),i*.25+(.0 if i%2==0 else .03),.10,.3,0,.12)
    for t in np.arange(0,4.4,1.0): put('drum',smp('HDrumL_HitMuted_v3_rr1_Sum.wav'),t,.30,0,.2,.4); sub(t,56,40,.25,.4); put('drum',smp('HDrumL_HitMuted_v3_rr2_Sum.wav'),t+.625,.2,0,.2,.3)
    bassline(0,4.25,.42)
    for t,v in ((.75,1),(1.25,0),(1.75,0),(2.25,1),(2.75,0),(3.10,0),(3.45,0),(3.80,0)):
        if v: V(74,t,.42,0,.8); V(78,t+.09,.42,.1,.9); sweep(t+.02,t+.38,500,2600,.10)
        else: buzz(t); put('drum',smp('Darbuka_3_hit_vl2_rr1.wav'),t,.5,0,.1); sweep(t+.12,t+.42,2400,500,.12,False,0,.7,.8)
    crack(4.5,1.1); boom(4.5,1.05,.32); patter(4.5,5.0,40,.13)
    for i in range(46): u=(i/46)**.85; tek(4.62+.92*u,.35+.5*u,i%3!=0)
    sweep(4.6,5.6,300,3000,.24,True); slam(5.6,1.); groove(5.5,8.5,1.05,1.2,True); pad(5.6,.75,2.6)
    sweep(8.36,8.9,500,4200,.28,True); flow(8.4,8.88,40,.10,1500,4200); ending(8.9)
    master(O+'ad3.wav',11.5,((0,.8),(4.4,.8),(4.5,1.2),(5.5,1.),(8.8,1.),(8.9,1.1),(11.5,1)),(4.5,))
if 1:   # ---- 4. a race, a polite silence, a favour
    init(14); L,R=-.7,.7     # Arabic and English swap sides, so the lanes are told apart by pitch, not place
    for t in (0.0,.25): beep(t,.26)
    put('drum',smp('slapstick_rr1_Main.wav') if 'slapstick_rr1_Main.wav' in open('/tmp/get.txt').read() else smp('Clap_rr1.wav'),.5,.6,0,.2); slam(.5,.8); groove(.5,4.0,1.0,1.2,False,False); 
    for i in range(130): u=i/130; tick(.55+3.45*u,.075,.15,1500*(2.4**u)*rg.uniform(.96,1.04))
    for i in range(24): tick(.6+.185*i,.16,-.15,520)
    sweep(2.6,4.2,400,3200,.20,True); bassline(.5,4.0,.5); bloom(4.25)
    for i in range(3): tick(4.42+.19*i,.17,-.15,520)
    crack(5.0,.95); boom(5.0,.9); sweep(5.0,5.9,600,3400,.24,True,.5,-.5,.8); flow(5.02,5.85,70,.10,900,3200); bloom(5.95,.9); groove(6.0,8.5,.95,1,True)
    for t in (8.125,8.25,8.375): tek(t,.8)
    ending(8.5); master(O+'ad4.wav',11.0,((0,.9),(4.1,.95),(4.25,.85),(4.95,.6),(5.0,1.15),(6,.95),(8.4,1),(8.5,1.05),(11,1)),(5.0,))
if 1:   # ---- 5. pop, pop, pop, and a chase
    init(15); TD=(3.10,3.60,4.00,4.33,4.60,4.83,5.03,5.21,5.38)
    for i in range(12): put('drum',smp(hats[2+i%2]),i*.25,.20,.3,0,.12)
    for i,m in enumerate((62,None,66,None,69,None,66,None,62,None,66,None)):
        if m: V(m,i*.25,.42,.1,.35)
    for i,t in enumerate((1.0,1.6,2.2)): slam(t,.75); glide(t,t+.07,300,900+200*i,.26); patter(t+.03,t+.6,46,.13)
    for i,t in enumerate(TD):
        pan=.6*(-1)**i; put('drum',smp('Darbuka_1_hit_vl2_rr1.wav'),t,.6,pan*.3,.1); clap(t,.7); sweep(t-.03,t+.13,1200+130*i,5200,.30,True,-pan,pan,.6); tick(t,.5,pan,1300+90*i)
        nx=TD[i+1] if i+1<len(TD) else 5.62; n=max(1,int((nx-t)/.0625)-1)
        for q in range(1,n+1): tek(t+q*(nx-t)/(n+1),.35+.04*i,True)
    glide(5.62,5.86,210,560,.26,.05); silence(5.93,5.99); boom(6.0,1.0,.22); crack(6.0,.5); sweep(6.0,6.5,3000,500,.24,False,-.2,-.9,.8); groove(6.0,8.5,1.0,1.1,True); bloom(6.15,.85)
    sweep(8.3,8.75,300,3600,.26,True); ending(8.75)
    master(O+'ad5.wav',11.25,((0,.8),(3,.8),(5.3,1.0),(5.9,.9),(6.0,1.15),(8.6,1.0),(8.75,1.05),(11.25,1)))
