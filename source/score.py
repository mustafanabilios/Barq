"""Barq, original score and sound. Drums, metal and chimes are recordings from the Versilian Community Sample Library (CC0). Everything else is synthesised here."""
import numpy as np, soundfile as sf, glob, math
from scipy.signal import resample_poly, butter, sosfilt, fftconvolve
SR=48000; END=29.0; N=int((END+.0)*SR); V='/home/claude/vcsl/'
rg=np.random.default_rng(7)
def find(p): r=sorted(glob.glob(V+'**/'+p,recursive=True)); assert r,p; return r[0]
_c={}
def smp(p,trim=True):
    if p not in _c:
        a,sr=sf.read(find(p),always_2d=True); a=a[:,:2].astype(np.float32)
        if a.shape[1]==1: a=np.repeat(a,2,1)
        if sr!=SR: g=math.gcd(sr,SR); a=resample_poly(a,SR//g,sr//g,axis=0).astype(np.float32)
        a/=np.abs(a).max()+1e-9
        if trim: k=np.argmax(np.abs(a).max(1)>.06); a=a[max(0,k-48):]
        _c[p]=a
    return _c[p]
def pitch(a,st):
    r=2**(st/12); n=int(len(a)/r); x=np.arange(n)*r; i=np.clip(x.astype(int),0,len(a)-2); f=(x-i)[:,None]; return a[i]*(1-f)+a[i+1]*f
def filt(a,kind,f,o=2): return sosfilt(butter(o,np.array(f)/(SR/2),kind,output='sos'),a,axis=0).astype(np.float32)
bus={k:np.zeros((N+SR*4,2),np.float32) for k in ('drum','fx','tone','bass','rev')}
def put(b,a,t,g=1.,pan=0.,rev=0.,dur=None,fade=.02):
    if a.ndim==1: a=np.repeat(a[:,None],2,1)
    a=a.copy()
    if dur: 
        n=min(len(a),int(dur*SR)); a=a[:n]; m=min(n,int(fade*SR)); a[-m:]*=np.linspace(1,0,m)[:,None]
    i=int(round(t*SR)); 
    if i<0: a=a[-i:]; i=0
    a=a*g*np.array([math.cos((pan+1)*math.pi/4),math.sin((pan+1)*math.pi/4)],np.float32)*1.414
    a=a[:len(bus[b])-i]; bus[b][i:i+len(a)]+=a
    if rev: bus['rev'][i:i+len(a)]+=a*rev
T=lambda d:np.arange(int(d*SR))/SR
def noise(d): return rg.standard_normal(int(d*SR)).astype(np.float32)
def sub(t,f0=62,f1=36,d=.5,g=.9,k=26): x=T(d); ph=2*np.pi*np.cumsum(f1+(f0*2-f1)*np.exp(-x*k))/SR; put('bass',(np.tanh(np.sin(ph)*1.5)*np.exp(-x*(3.2/d))).astype(np.float32),t,g)
def tick(t,g,pan,f=None): 
    f=f or rg.uniform(1900,5200); x=T(.03); a=np.sin(2*np.pi*f*x)*np.exp(-x*260)+.4*np.sin(2*np.pi*f*2.7*x)*np.exp(-x*420); put('fx',a.astype(np.float32),t,g,pan,.25)
def patter(t0,t1,n,g,curve=1.,f=None):
    for q in np.sort(rg.random(n)**curve): tick(t0+(t1-t0)*q,g*rg.uniform(.35,1),rg.uniform(-.8,.8),f)
def sweep(t0,t1,f0,f1,g,up=True,pan0=0,pan1=0,power=2.):
    d=t1-t0; a=noise(d); n=len(a); out=np.zeros(n,np.float32); B=1024; win=np.hanning(B*2)
    for s in range(0,n-B*2,B):
        u=(s+B)/n; fc=f0*(f1/f0)**u; X=np.fft.rfft(a[s:s+2*B]*win); fr=np.fft.rfftfreq(2*B,1/SR); X*=np.exp(-(np.log((fr+1)/fc)/.42)**2); out[s:s+2*B]+=np.fft.irfft(X).astype(np.float32)
    e=np.linspace(0,1,n)**power if up else np.linspace(1,0,n)**power; out*=e.astype(np.float32); out/=np.abs(out).max()+1e-9; p=np.linspace(pan0,pan1,n); st=np.stack([out*np.cos((p+1)*np.pi/4),out*np.sin((p+1)*np.pi/4)],1)*1.414; put('fx',st.astype(np.float32),t0,g,0,.15)
def crack(t,g=1.):
    """Lightning: a dry crack, a few ragged echoes of it, then the sky rolling away."""
    d=1.9; x=T(d); a=noise(d)*np.exp(-x*46); 
    for k in range(9): 
        dt=rg.uniform(.012,.24); i=int(dt*SR); m=noise(.05)*np.exp(-T(.05)*rg.uniform(70,160))*rg.uniform(.2,.7)*np.exp(-dt*5); a[i:i+len(m)]+=m
    a=filt(a,'highpass',900); put('fx',a/np.abs(a).max(),t,.62*g,rg.uniform(-.2,.2),.35)
    r=filt(noise(d),'lowpass',150,3); e=np.interp(x,[0,.03,.2,.35,.6,.8,d],[0,1,.55,.8,.35,.42,0]); r=r*e; put('fx',(r/np.abs(r).max()).astype(np.float32),t,.62*g,0,.1)
def boom(t,g=1.,gong=0.): 
    put('drum',smp('bassdrum_hit_ff.wav'),t,.95*g,0,.18,1.6,.6); sub(t,70,32,.9,.95*g,20)
    if gong: put('drum',smp('gong_fff.wav'),t,gong,0,.2,3.2,1.6)
def dum(t,g=1.): put('drum',smp('Darbuka_1_hit_vl2_rr1.wav'),t,.62*g,-.08,.08); sub(t,58,41,.26,.62*g,40)
teks=['Darbuka_3_hit_vl2_rr1.wav','Darbuka_3_hit_vl2_rr2.wav','Darbuka_4_hit_vl2_rr1.wav','Darbuka_4_hit_vl2_rr2.wav']; soft=['Darbuka_4_hit_vl1_rr1.wav','Darbuka_4_hit_vl1_rr2.wav','Darbuka_5_hit_vl1_rr1.wav','Darbuka_5_hit_vl1_rr2.wav']
_n=[0]
def tek(t,g=1.,s=False): _n[0]+=1; put('drum',smp((soft if s else teks)[_n[0]%4]),t,(.26 if s else .5)*g,.16,.1)
hats=['HiHat_HitC_v2_rr1_Mid.wav','HiHat_HitC_v2_rr2_Mid.wav','HiHat_HitC_v1_rr1_Mid.wav','HiHat_HitC_v1_rr2_Mid.wav']
def clap(t,g=1.): put('drum',smp(f'Clap_rr{1+int(t*8)%6}.wav'),t,.42*g,0,.22,.5)
def note(p,t,g,st=0,pan=0,rev=.5,dur=3.): put('tone',pitch(smp(p),st) if st else smp(p),t,g,pan,rev,dur,.6)
def dots3(t,times,g=1.):   # the sound of the three dots of the name: D, A, E
    for (p,pan),q in zip((('sus_D4_r01_main.wav',.35),('sus_A4_r01_main.wav',-.1),('sus_E5_r01_main.wav',-.35)),times):
        note(p,q,.5*g,0,pan,.7,3.4); tick(q,.30*g,pan,1500)
def bassline(t0,t1,g=.5):
    """D, E flat and the low F sharp: Hijaz, on eighths, leaving the dums alone."""
    pat=[38,None,38,38,None,38,39,None, 38,None,38,38,None,42,39,None]; x0=t0
    k=0; t=t0
    while t<t1-1e-6:
        m=pat[k%16]
        if m: 
            f=440*2**((m-69)/12); x=T(.23); a=sum(np.sin(2*np.pi*f*h*x)/h for h in range(1,9)); a=np.tanh(1.6*a)*np.exp(-x*9)*np.minimum(1,x*400); a=filt(a.astype(np.float32),'lowpass',700); put('bass',a,t,g*.34)
        t+=.25; k+=1
def groove(t0,t1,g=1.,hat=1.,extra=False,bass=True):
    b=t0
    while b<t1-1e-6:
        for q,k in ((0,'D'),(.25,'T'),(.75,'T'),(1.0,'D'),(1.5,'T')):
            if b+q<t1-1e-6: (dum if k=='D' else tek)(b+q,g)
        for q in (.375,.625,1.25,1.375,1.625,1.75,1.875):
            if b+q<t1-1e-6: tek(b+q,g*rg.uniform(.7,1),True)
        if extra:
            for q in (.5,1.5):
                if b+q<t1-1e-6: clap(b+q,g)
        for i in range(16):
            q=i*.125
            if b+q<t1-1e-6: put('drum',smp(hats[i%4]),b+q,.13*hat*(1.3 if i%4==2 else .8),.3,0,.12)
        b+=2
    if bass: bassline(t0,t1)
# --- 0.0 everybody shouting
put('drum',smp('cymbal_crash1_ff2.wav'),0,.5,0,.1,3)
for t,g in ((0,1),(.5,.8),(1,1),(1.5,.8),(2,1),(2.25,.8),(2.5,1),(2.625,.8),(2.75,.9),(2.875,1)):
    put('drum',smp('bassdrum_hit_ff.wav'),t,.6*g,0,.1,.6,.2); sub(t,66,40,.3,.6*g,30); clap(t,1.1*g); put('drum',smp('BrakeDrum1_Hammer_v3_rr1_Mid.wav'),t,.16*g,-.3,.1,.4)
for i in range(24):
    t=i*.125; put('drum',smp('Tamb1_Hit_v2_rr1_Mid.wav'),t,.16+.12*(t/3),.4*(-1)**i,.05,.2); tek(t+.0625,.5+.5*t/3)
    for k in range(3): put('drum',smp(f'Clap_rr{1+(i+k*2)%6}.wav'),t+rg.uniform(0,.1),.10+.16*(t/3)**1.5,rg.uniform(-.9,.9),.1,.4)
put('drum',smp('Tamb1_Roll_v3_rr1_Mid.wav'),1.4,.35,.2,0,1.6)
for i,p in enumerate(('Main_SirenWhistle-002.wav','Main_SirenWhistle-009.wav')): put('fx',smp(p),1.75+.35*i,.13,.6*(-1)**i,.1,1.25-.35*i)
for i in range(32): t=2+i/32; put('drum',smp(f'Snare2_HitSN_v7_rr{1+i%2}_Mid.wav'),t,.08+.30*(i/32)**1.5,0,.05,.2)
v=np.concatenate([filt(noise(3.0),'bandpass',[350+90*k,1500+300*k],2)[None] for k in range(4)]); e=np.linspace(.15,1,v.shape[1])**2
for k in range(4): put('fx',(v[k]*e*(1+.5*np.sin(2*np.pi*(5.3+1.7*k)*T(3.0)+k))).astype(np.float32),0,.17,-.9+.6*k)
hype_end=int(3.0*SR)
for b in ('drum','fx','bass','rev'): bus[b][hype_end-144:hype_end]*=np.linspace(1,0,144)[:,None]; bus[b][hype_end:]=0
# --- 3.0 quiet
patter(3.08,3.85,95,.17,1.); dots3(3.5,(3.5,3.75,4.0))
put('drum',smp('HDrumL_Hand_rr1_Sum.wav'),4.5,.22,0,.4)
for t in (5.0,5.5): sub(t,46,38,.32,.33,30)
# --- 6.0 the sentence, then the ground starts to move
for t,g in ((6.0,.55),(6.18,.4),(6.36,.5)): put('drum',smp('HDrumL_HitMuted_v3_rr1_Sum.wav'),t,g,0,.25,.5)
a=smp('bassdrum_roll_ff.wav',False); n=int(1.35*SR); a=a[:n]*np.linspace(0,1,n)[:,None]**2.2; put('drum',a,8.0-1.35,.75,0,.1)
a=smp('susCymb1_cresc_1.5s.wav',False); k=int(np.argmax(np.convolve(np.abs(a).max(1),np.ones(2400)/2400,'same'))); put('drum',a[:k],8.0-k/SR,.34,0,.1)
for q in 1-(1-rg.random(70))**2.2: tick(6.95+1.03*q,.03+.13*q*q,rg.uniform(-.6,.6))
for b in ('drum','fx','rev'): i=int(7.985*SR); bus[b][i-96:i]*=np.linspace(1,0,96)[:,None]; bus[b][i:int(8*SR)]=0
# --- 8.0 the strike
crack(8.0,1.15); boom(8.0,1.1,.30); put('drum',smp('cymbal_crash1_ff3.wav'),8.0,.36,0,.1,.9,.6); patter(8.05,8.5,50,.12)
note('sus_A4_r01_main.wav',8.90,.5,0,.3,.6); note('sus_E5_r01_main.wav',8.97,.5,0,.2,.6); tick(8.48,.5,.3,1250); tick(8.55,.5,.25,1500)
put('drum',smp('BDrumNew_hit_v7_rr1_Sum.wav'),9.0,.9,0,.15,1.2); sub(9.0,74,36,.7,.9); clap(9.0,1.1); put('drum',smp('BrakeDrum1_Hammer_v2_rr1_Mid.wav'),9.0,.2,.1,.3,.8)
for t,g in ((9.375,.5),(9.5,.8),(9.625,.6),(9.75,.9),(9.875,1.)): tek(t,g)
# --- 10.0 the app
put('drum',smp('BDrumNew_hit_v7_rr2_Sum.wav'),10.0,.55,0,.1,.8); groove(10.0,14.0,.95)
for t in (10.48,11.0): put('fx',smp('Darbuka_5_hit_vl2_rr1.wav'),t,.30,0,.2); tick(t,.5,0,1250)
sweep(10.6,10.9,600,2600,.10,True,-.5,.3,1.); sweep(11.1,11.4,600,2600,.10,True,-.5,.3,1.)
crack(11.5,.62); boom(11.5,.55)
for i in range(120): u=i/120; tick(11.64+1.33*u,.05+.05*u,rg.uniform(-.35,.35),900*(3.6**u)*rg.uniform(.94,1.06))
sweep(11.6,14.0,300,3400,.30,True,0,-.2,1.6)
for i in range(14): put('drum',smp(f'Snare2_HitNS_v6_rr{1+i%2}_Mid.wav'),13.125+i*.0625,.06+.2*(i/14)**1.4,0,.05,.18)
# --- 14.0 the giants shake
groove(14.0,16.0,1.05,1.2,True)
for i,(t,pan,anv) in enumerate(((14.0,-.2,'Anvil_Hit1_v3_rr1_Mid.wav'),(14.5,.2,'BrakeDrum1_Hammer_v3_rr1_Mid.wav'),(15.0,0,'Anvil_Hit1_v2_rr1_Mid.wav'))):
    boom(t,.85+.07*i); crack(t,.40+.08*i); put('drum',smp(anv),t,.26,pan,.4,1.2)
    for k in range(16): put('drum',smp('BrakeDrum1_Hammer_v1_rr1_Mid.wav'),t+.04+.42*(k/16)**1.2,.10*(1-k/18),rg.uniform(-.7,.7),.15,.09)
    if i<2: sweep(t+.22,t+.5,500,3000,.22,True,0,0,1.)
sweep(15.18,15.5,400,3600,.25,True,0,0,1.); boom(15.5,1.1,.45); crack(15.5,1.0); put('drum',smp('cymbal_crash1_ff2.wav'),15.5,.4,0,.1,2.4,1.2)
x=T(4.2); w=filt(noise(4.2),'bandpass',[500,2600]); e=np.interp(x,[0,1.9,2.0,3.9,4.0,4.2],[0,.5,1,1,0,0]); pn=.55*np.sin(2*np.pi*.5*x); put('fx',(np.stack([w*(1-pn),w*(1+pn)],1)*e[:,None]*.5).astype(np.float32),12.0,.16)
# --- 16.0 the number
for i in range(70): q=rg.random(); tick(16.06+.42*q,.12,rg.uniform(-.5,.5),700+500*q)
put('drum',smp('HDrumL_Hit_v3_rr1_Sum.wav'),16.5,.5,0,.3); sub(16.5,56,38,.4,.5)
for t in (16.0,16.25,16.75,17.0,17.25): tek(t,.5,t%.5!=0); 
for i in range(16): put('drum',smp(hats[i%4]),16+i*.09375,.10,.3,0,.12)
a=smp('susCymb1_cresc_1.5s.wav',False); put('drum',a[:k],17.5-k/SR,.30,0,.1); sweep(16.4,17.5,200,5200,.30,True,-.3,.3,2.2)
crack(17.5,1.1); boom(17.5,1.05,.35); patter(17.52,17.9,50,.14)
put('drum',smp('BDrumNew_hit_v7_rr1_Sum.wav'),17.75,.7,0,.1,.8); clap(17.75,.9)
boom(18.0,.9); clap(18.0,1); groove(18.0,19.0,1.05,1.2,True)
# --- 19.0 it lands, and the only colour comes in
for i in range(150): u=rg.random()**.8; tick(19.05+.88*u,.07,rg.uniform(-.4,.4),2600*(.4**u)*rg.uniform(.94,1.06))
sweep(19.0,20.0,3200,500,.18,False,0,0,.8)
for t in (19.0,19.5): dum(t,.6)
for t in (19.25,19.75): tek(t,.4,True)
for p,st,pan,g in (('Vibes_bowed_D4_rr1_Main.wav',0,-.4,.30),('Vibes_bowed_A4_rr1_Main.wav',0,.4,.28),('Vibes_bowed_D4_rr1_Main.wav',4,.15,.22),('Vibes_bowed_E5_rr1_Main.wav',0,-.15,.15)): note(p,19.98,g,st,pan,.7,1.75)
for p,t,g,st,pan in (('sus_D4_r01_main.wav',20.0,.42,0,.3),('sus_F#4_r01_main.wav',20.02,.30,0,-.2),('sus_A4_r01_main.wav',20.05,.34,0,.1),('sus_E5_r01_main.wav',20.12,.30,0,-.3),('sus_A4_r01_main.wav',20.5,.16,12,.4),('sus_F#5_r01_main.wav',20.75,.2,0,-.4),('sus_E5_r01_main.wav',21.0,.18,0,.3)): note(p,t,g,st,pan,.7,3)
sub(20.0,60,36.7,1.1,.6,30); put('drum',smp('HDrumL_Hit_v3_rr2_Sum.wav'),20.0,.4,0,.4)
for i in range(12): put('drum',smp(hats[2+i%2]),20+i*.125,.08,.3,0,.12)
for t in (20.5,21.0): dum(t,.42)
for t in (20.75,21.25,21.375): tek(t,.5,True)
# --- 21.5 none of it
for i,t in enumerate((21.5,22.0,22.5,23.0)):
    put('drum',smp('BDrumNew_hit_v7_rr1_Sum.wav'),t,.8,0,.12,.7); sub(t,70,38,.38,.8,34); clap(t,1); put('drum',smp('BrakeDrum1_Hammer_v2_rr1_Mid.wav'),t,.12,.2,.2,.4)
    if i: patter(t+.02,t+.42,30,.13)
    if i<3: tek(t+.25,.8); tek(t+.375,.7,True)
patter(24.0,24.6,42,.13); put('drum',smp('SoloClap_vl2.wav'),24.25,.5,0,.12)
# --- 25.0 the name again
sweep(24.72,25.32,250,2400,.30,True,0,0,1.6); boom(25.33,.95,.28); crack(25.33,.55)
dots3(25.75,(25.75,26.0,26.25),1.05)
for p,st,pan,g in (('Vibes_bowed_D4_rr1_Main.wav',0,-.4,.26),('Vibes_bowed_A4_rr1_Main.wav',0,.4,.24),('Vibes_bowed_E5_rr1_Main.wav',0,0,.12),('Vibes_bowed_A2_rr1_Main.wav',5,0,.22)): note(p,26.48,g,st,pan,.8,2.4)
put('drum',smp('HDrumL_Hit_v3_rr1_Sum.wav'),26.5,.42,0,.5); sub(26.5,56,36.7,1.2,.55,30); put('drum',smp('HDrumL_HitMuted_v3_rr2_Sum.wav'),27.0,.4,0,.4); tick(27.0,.3,0,1250)
# --- mix
L=int(1.9*SR); x=np.arange(L)/SR; ir=np.stack([rg.standard_normal(L)*np.exp(-x*3.6) for _ in range(2)],1).astype(np.float32); ir=filt(filt(ir,'lowpass',5200),'highpass',220); ir[:int(.012*SR)]=0; ir/=np.sqrt((ir**2).sum(0))
wet=np.stack([fftconvolve(bus['rev'][:,c],ir[:,c])[:N] for c in (0,1)],1)
i0,i1=int(3.0*SR),int(3.06*SR); wet[i0:i1]*=np.linspace(1,.0,i1-i0)[:,None]; 
wm=np.stack([fftconvolve(np.where((np.arange(len(bus['rev']))>=i0)[:,None],bus['rev'],0)[:,c],ir[:,c])[:N] for c in (0,1)],1); wet[i0:]=wm[i0:]+wet[i0:]*0
stems={'drum':bus['drum'][:N]*.72+filt(bus['drum'][:N],'highpass',500)*2.1,'fx':bus['fx'][:N]*.80+filt(bus['fx'][:N],'highpass',500)*.9,'tone':bus['tone'][:N]*.42,'bass':bus['bass'][:N]*.40,'wet':wet*.16}
# the ride: quiet passages are really quiet, the strikes are the loudest thing in the film
ride=np.interp(np.arange(N)/SR,[0,2.0,2.99,3.0,6.0,7.0,7.98,8.0,8.6,10.0,11.4,11.5,13.0,14.0,15.4,15.5,16.0,16.2,17.45,17.5,18.9,19.1,20.0,21.4,21.5,23.3,25.2,25.33,26.3,29],
                              [.80,.85,1.05,.50,.50,.75,1.0,1.25,.85,.85,.80,.9,.85,1.0,1.05,1.25,1.0,.80,.95,1.25,1.0,.80,.95,.9,.95,.95,.95,1.1,1.0,1.0])[:,None].astype(np.float32)
mixd=sum(stems.values())*ride
mixd=filt(mixd,'highpass',28); fo=int(.55*SR); mixd[-fo:]*=(np.linspace(1,0,fo)**1.5)[:,None]
import pyloudnorm as pl; from scipy.ndimage import maximum_filter1d,uniform_filter1d
meter=pl.Meter(SR)
def limit(a,c=.86):
    a=np.tanh(a*.9)/.9 if False else a; o=resample_poly(a,4,1,axis=0); k=np.abs(o).max(1).reshape(-1,4).max(1)[:len(a)]; w=int(.004*SR); g=1/np.maximum(1,maximum_filter1d(k,2*w+1)/c); g=uniform_filter1d(g,w); r=np.empty_like(g); 
    return a*uniform_filter1d(np.minimum(g,uniform_filter1d(maximum_filter1d(-g,int(.03*SR))*-1,int(.03*SR))),w)[:,None]
gain=1.
for _ in range(6):
    out=limit(mixd*gain); l=meter.integrated_loudness(out.astype(np.float64)); gain*=10**((-14.0-l)/20)
print('LUFS',round(l,2),'gain',round(gain,3),'peak',round(float(20*np.log10(np.abs(resample_poly(out,4,1,axis=0)).max())),2))
sf.write('/home/claude/film/work/mix.wav',out,SR,subtype='FLOAT')
ml=lambda a,t,d=.42: meter.integrated_loudness(np.pad(a[int(t*SR):int((t+d)*SR)].astype(np.float64),((0,0),(0,0)))) if np.abs(a[int(t*SR):int((t+d)*SR)]).max()>1e-5 else -99
print('momentary:',' '.join(f'{t:.1f}:{ml(out,t):.0f}' for t in np.arange(0,28.5,.5)))
for n,a in stems.items(): print(n,[round(float(20*np.log10(np.sqrt(((a*ride)[int(p*SR):int(q*SR)]**2).mean())*gain+1e-9)),1) for p,q in ((0,3),(3,6),(6,8),(8,10),(10,14),(14,16),(16,17.5),(17.5,19),(19,21.5),(21.5,23.4),(23.4,25),(25,29))])
hp=filt(out,'highpass',300,4); print('phone speaker:',' '.join(f'{t:.0f}:{20*np.log10(np.sqrt((hp[int(t*SR):int((t+1)*SR)]**2).mean())+1e-9):.0f}' for t in range(29)))
print('mono loss dB',round(float(10*np.log10((out.mean(1)**2).mean()/((out**2).mean()))),2))
