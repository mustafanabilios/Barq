"""Twelve more scores. Recordings: Versilian Community Sample Library (CC0); the rest is synthesised."""
import sys
src=open('ads_score.py').read(); exec(src[:src.index("if 1:   # ---- 1.")])
only=sys.argv[1:]
def want(n): return not only or n in only
def hat(t0,t1,st=.25,g=.18):
    for i,t in enumerate(np.arange(t0,t1-1e-6,st)): put('drum',smp(hats[2+i%2]),t,g*(1 if i%2==0 else .7),.3,0,.12)
def walk(t0,ms,st,g=.38,d=.35):
    for i,m in enumerate(ms):
        if m: V(m,t0+i*st,g,.15*(-1)**i,d)
def thump(t,g=.3): put('drum',smp('HDrumL_HitMuted_v3_rr1_Sum.wav'),t,g,0,.2,.4)
def strike(t,g=1.): crack(t,1.05*g); boom(t,1.02*g,.28)
def arrive(a,b,g=.09): flow(a,b,110,g,900,3200); sweep(a,b,350,3000,.22,True,-.2,.2,1.)
def m_(n,dur,ride,stops=()): master(O+n+'.wav',dur,ride,stops)
if want('cable'):
    init(21); walk(0,(62,None,66,None),.125,.4,.25)
    for i,t in enumerate((.45,1.05,1.6,2.1,2.55,3.1)):
        sweep(t-.28,t,300,1400,.12); slam(t,.62); put('fx',smp('Darbuka_5_hit_vl2_rr1.wav'),t,.5,0,.1); tick(t+.03,.4,0,620)
        if i<5: glide(t+.22,t+.42,700-60*i,240,.12)
    V(61,3.3,.4,0,1.2); V(60,3.7,.4,0,1.6); tick(4.1,.2,0,900)
    strike(4.5); glide(4.5,5.2,1500,260,.10,.04); arrive(4.6,5.8); groove(4.5,8.,.95,1,True); bloom(5.8); ending(8.); m_('cable',10.6,((0,.85),(3.3,.75),(4.45,.6),(4.5,1.2),(5.8,.95),(8,1.05),(10.6,1)),(4.5,))
if want('searching'):
    init(22)
    for k in range(6): t=k*.8; x=T(.7); put('tone',(np.sin(2*np.pi*740*x)*np.exp(-x*7)*np.minimum(1,x*200)).astype(np.float32),t,.62,0,.6)
    hat(0,4.2,.4,.12)
    for t,n in ((1.3,74),(1.62,74),(2.25,76),(2.5,76),(2.75,76),(3.15,78),(3.42,78),(3.69,81),(3.94,81)): V(n,t,.40,.3,.3); thump(t+.25,.34)
    V(65,4.25,.42,0,.9); V(61,4.55,.42,0,1.2); strike(5.2); arrive(5.4,6.75); groove(5.2,9.,.95,1,True); bloom(6.75); V(74,5.8,.4,0,.4); V(81,5.92,.4,0,.8); ending(9.); m_('searching',11.6,((0,.8),(4.2,.7),(5.15,.6),(5.2,1.2),(6.7,.95),(9,1.05),(11.6,1)),(5.2,))
if want('forwarded'):
    init(23); pad(0,.8,1.1)
    for i,t in enumerate((1.0,1.5,2.0,2.5,3.0,3.5)): slam(t,.55+.06*i); buzz(t,.16+.05*i); patter(t,t+.3,20,.12,1,900-110*i); tek(t+.25,.5); tek(t+.375,.4,True)
    V(62,4.1,.35,0,1.5); V(61,4.6,.35,0,1.5); strike(5.6); flow(5.65,6.4,130,.10,3200,900); sweep(5.6,6.45,3000,500,.2,False); groove(5.6,9.,.95); bloom(6.45); ending(9.); m_('forwarded',11.6,((0,.8),(3.9,.95),(4.1,.65),(5.55,.6),(5.6,1.2),(6.5,.95),(9,1.05),(11.6,1)),(5.6,))
if want('versus'):
    init(24)
    for i in range(8): t=.4+i*.45; slam(t,.55+.07*i,.5*(-1)**i); put('drum',smp('BrakeDrum1_Hammer_v3_rr1_Mid.wav'),t,.10+.03*i,-.5*(-1)**i,.1,.3); tek(t+.15,.4+.05*i); tek(t+.3,.5+.05*i)
    for i in range(20): put('drum',smp(f'Snare2_HitSN_v7_rr{1+i%2}_Mid.wav'),3.1+i*.0475,.05+.24*(i/20)**1.5,0,.05,.2)
    strike(4.05,1.1); slam(4.4,1.05); patter(4.1,4.7,40,.13); groove(4.4,7.8,1.02,1.1,True); flow(4.6,7.6,150,.06,1400,1700,-.6,.6); pad(4.42,.9,2.6); V(74,4.42,.4,0,1.); V(78,4.5,.4,0,1.2); ending(7.8); m_('versus',10.4,((0,.85),(4.0,1.0),(4.05,1.25),(5,1),(7.8,1.05),(10.4,1)),(4.05,))
if want('tree'):
    init(25); glide(.2,.8,1100,300,.10); thump(.82,.5)
    for i,m in enumerate((62,64,66,69,71,69,66,64,62,64,66,69,74,71,69,66)): V(m,.95+i*.25,.30+.008*i,.2*(-1)**i,.5)
    hat(.95,5.,.25,.14)
    for k in range(4): thump(.95+k*1.15,.3); sweep(.7+k*1.15,1.85+k*1.15,300,900,.06,True,.7,-.7,1.)
    flow(3.3,5.,110,.07,1500,3600,-.6,.6); V(74,5.1,.42,0,1.6); V(78,5.2,.36,0,1.6); V(81,5.3,.3,0,1.6)
    strike(6.8,.95); sweep(6.8,7.8,500,3200,.42,False,-.7,.8,.9); flow(6.85,7.25,60,.10,1000,3800,.5,-.5); slam(7.25,.9); groove(6.8,10.,.95); bloom(7.27,.8); ending(10.); m_('tree',12.6,((0,.8),(5,.85),(6.75,.6),(6.8,1.2),(7.3,1),(10,1.05),(12.6,1)),(6.8,))
if want('blink'):
    init(26); 
    for t in np.arange(0,1.9,.5): sub(t,46,38,.3,.5,30); thump(t,.22)
    for i,t in enumerate(1.9+1.6*(1-(1-np.linspace(0,1,13)[:-1])**1.7)): sub(t,48,38,.2,.5,30); tick(t,.12+.02*i,0,1000+70*i)
    x=T(1.6); put('fx',(np.sin(2*np.pi*np.cumsum(1500+500*x+18*np.sin(2*np.pi*13*x))/SR)*(x/1.6)**2).astype(np.float32),1.9,.09,0,.3); silence(3.5,3.56)
    strike(3.58,1.05); put('fx',smp('Darbuka_1_hit_vl2_rr1.wav'),3.72,.5); glide(3.74,3.92,300,900,.18); bloom(3.9); groove(4.0,7.8,.95,1,True); V(74,4.7,.35,0,.8); ending(7.8); m_('blink',10.4,((0,.8),(3.45,.95),(3.58,1.2),(4.2,.95),(7.8,1.05),(10.4,1)),(3.57,))
if want('ninety-nine'):
    init(27)
    def climb(a,b,n,g=.4):
        for i in range(n): u=i/(n-1); t=a+(b-a)*u; V(62+round(12*u),t,g,.1,.22); tek(t,.35+.3*u,i%2==1)
    climb(.2,2.2,17); buzz(2.3,.22); buzz(2.45,.22); glide(2.5,3.2,900,130,.20); slam(3.2,.95); put('drum',smp('BrakeDrum1_Hammer_v3_rr1_Mid.wav'),3.26,.16,-.5,.4,.8)
    climb(3.5,4.55,13); buzz(4.65,.22); buzz(4.8,.22); glide(4.85,5.45,900,130,.20); slam(5.45,.95)
    strike(6.0); sweep(6.05,6.6,300,2200,.22); [tick(6.7+.15*i,.28,0,1300) for i in range(4)]; sweep(7.35,7.75,600,4200,.28); slam(7.78,1.05); bloom(7.8); groove(7.75,9.6,1.,1.1,True); hat(6.,7.7,.125,.12); ending(9.6); m_('ninety-nine',12.2,((0,.85),(5.5,.85),(5.95,.6),(6,1.2),(6.7,.75),(7.35,.85),(7.8,1.1),(9.6,1.05),(12.2,1)),(6.0,))
if want('sign-up'):
    init(28); G=[.5]
    for i in range(13): G.append(G[-1]+max(.17,.52-.045*i))
    hat(0,.5,.25,.12)
    for i,t in enumerate(G): put('drum',smp('Darbuka_5_hit_vl2_rr1.wav'),t,.55,.1*(-1)**i,.1); tick(t,.34,0,900+60*i); V((62,66,69,66,64,67,71,67,66,69,74,71,73,76)[i],t,.34,.2*(-1)**i,.3); thump(t,.2)
    V(61,G[-1]+.35,.32,0,1.); tick(5.1,.2,0,800); strike(5.6); patter(5.6,6.3,70,.13); slam(5.85,1.05); slam(6.1,1.05); groove(6.1,9.,.98,1,True); pad(6.1,.95,2.5); V(74,6.9,.36,.2,.3); V(74,7.02,.36,.2,.3); V(78,7.14,.36,.2,.7); ending(9.); m_('sign-up',11.6,((0,.85),(4.8,.9),(5.1,.6),(5.55,.55),(5.6,1.2),(6.3,1),(9,1.05),(11.6,1)),(5.6,))
if want('awards'):
    init(29)
    for i,(t,ms) in enumerate(((.3,(62,)),(.6,(62,66)),(.9,(62,66,69,74)))): slam(t,.7+.1*i); [V(m,t,.42,.2*(-1)**m,1.0) for m in ms]
    for i in range(30): put('drum',smp(f'Clap_rr{1+i%6}.wav'),1.0+i*.057+rg.uniform(0,.03),.20,rg.uniform(-.8,.8),.2,.3)
    put('drum',smp('cymbal_crash1_ff2.wav'),.9,.32,0,.1,2.); patter(1.0,2.8,120,.12); groove(.9,2.7,.8); silence(2.8,2.84)
    for t in (3.0,3.9): V(62,t,.24,0,.7)
    for t in (3.35,3.47,3.59,4.45,4.57,4.69): tick(t,.10,.5,3900)
    strike(5.2,1.1); arrive(5.25,6.6); groove(5.2,9.2,1.,1.1,True); bloom(6.65); ending(9.2); m_('awards',11.8,((0,.9),(2.7,.95),(2.84,.6),(5.15,.55),(5.2,1.25),(6.6,.95),(9.2,1.05),(11.8,1)),(2.82,5.2))
if want('cloud'):
    init(30); walk(0,(62,None,66,None,69,None,66,None),.25,.4,.4); hat(0,2.,.25,.13); glide(2.1,3.7,220,1250,.13,.02); sweep(2.1,3.7,300,2800,.22,True); slam(3.75,.4)
    for i,m in enumerate((66,69,74,69,67,71)): V(m,3.8+i*.25,.30,.2*(-1)**i,.6)
    hat(3.8,5.2,.125,.08); glide(5.2,6.65,1250,220,.13,.02); sweep(5.2,6.6,2800,300,.2,False,0,0,.7); slam(6.7,.6)
    strike(7.0); flow(7.15,7.85,80,.10,1200,3000,.4,-.4); slam(7.9,.6); bloom(8.0); groove(7.,10.,.95,1,True); ending(10.); m_('cloud',12.6,((0,.85),(3.8,.75),(5.2,.8),(6.95,.6),(7,1.2),(8,.95),(10,1.05),(12.6,1)),(7.0,))
if want('ransom'):
    init(31)
    for i,t in enumerate((.25,.6,.95,1.7,1.95,2.2)): slam(t,.72 if i<3 else .5,.3*(-1)**i); sweep(t-.08,t,900,3000,.12); V((50,53,49,50,53,49)[i]+12,t,.34,0,1.3)
    for t in (2.6,2.9): sub(t,48,38,.3,.5,30)
    sweep(3.2,3.5,500,2600,.18); slam(3.52,.5); [put('drum',smp('BrakeDrum1_Hammer_v2_rr1_Mid.wav'),3.7+.21*i,.16,.4*(-1)**i,.3,.4) for i in range(6)]; sub(4.0,48,38,.3,.5,30); sub(4.5,48,38,.3,.5,30)
    strike(5.2,1.1); [put('drum',smp('Anvil_Hit1_v2_rr1_Mid.wav'),5.22+.05*i,.13,rg.uniform(-.7,.7),.3,.8) for i in range(5)]; flow(5.3,6.1,170,.11,1000,4200,-.7,.7); sweep(5.2,6.1,400,3600,.26); slam(6.1,.9); bloom(6.1); groove(6.1,9.6,1.,1.1,True); ending(9.6); m_('ransom',12.2,((0,.85),(3.4,.8),(5.15,.65),(5.2,1.25),(6.1,1),(9.6,1.05),(12.2,1)),(5.2,))
if want('finale'):
    init(32); hat(0,5.4,.25,.13); walk(0,(62,None,66,69,None,66,74,None,71,None,69,66,None,69,None,None),.175,.36,.4)
    for t in (.7,1.2,1.7,2.1,2.25): slam(t,.42); sweep(t-.3,t,500,1700,.10)
    for a in (2.5,3.15): glide(a,a+.27,520,330,.10); glide(a+.28,a+.55,330,540,.10); [put('drum',smp(f'Clap_rr{1+i%6}.wav'),a+.1+i*.05+rg.uniform(0,.03),.20,rg.uniform(-.8,.8),.2,.3) for i in range(10)]
    slam(4.1,1.1); V(74,4.15,.4,0,.9); V(78,4.25,.4,0,.9); V(81,4.35,.4,0,1.2); [put('drum',smp(f'Clap_rr{1+i%6}.wav'),4.3+i*.06+rg.uniform(0,.03),.22,rg.uniform(-.8,.8),.2,.3) for i in range(15)]
    sweep(5.35,5.8,1800,300,.2,False); 
    for t in (5.6,6.1,6.6,7.1): sub(t,48,38,.3,.5,30); thump(t,.3)
    slam(7.4,1.); pad(7.4,1.,2.); groove(7.4,9.,.8); sweep(9.05,9.6,400,2800,.24); ending(9.6); m_('finale',12.4,((0,.85),(5.3,.9),(5.8,.65),(7.35,.65),(7.4,1.05),(9.6,1.05),(12.4,1)))
