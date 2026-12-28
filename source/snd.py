"""Barq, original score and sound. Drums, metal and chimes are recordings from the Versilian Community Sample Library (CC0). Everything else is synthesised here."""
import numpy as np, soundfile as sf, glob, math
from scipy.signal import resample_poly, butter, sosfilt, fftconvolve
SR=48000; END=14.0; N=int(END*SR); V='/home/claude/vcsl/'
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
bus={}
def init(seed=7):
    global rg
    rg=np.random.default_rng(seed); _n[0]=0
    for k in ('drum','fx','tone','bass','rev'): bus[k]=np.zeros((N+SR*4,2),np.float32)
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

import pyloudnorm as pl; from scipy.ndimage import maximum_filter1d,uniform_filter1d
def limit(a,c=.81):
    o=resample_poly(a,4,1,axis=0); k=np.abs(o).max(1).reshape(-1,4).max(1)[:len(a)]; w=int(.004*SR); g=1/np.maximum(1,maximum_filter1d(k,2*w+1)/c); g=uniform_filter1d(g,w)
    return a*uniform_filter1d(np.minimum(g,uniform_filter1d(maximum_filter1d(-g,int(.03*SR))*-1,int(.03*SR))),w)[:,None]
def silence(a,b):
    """A real stop: everything, tails included, until b."""
    i,j=int(a*SR),int(b*SR)
    for k in bus: bus[k][i-144:i]*=np.linspace(1,0,144)[:,None]; bus[k][i:j]=0
def master(path,dur,ride,stops=()):
    n=int(dur*SR); L=int(1.9*SR); x=np.arange(L)/SR; r=np.random.default_rng(3); ir=np.stack([r.standard_normal(L)*np.exp(-x*3.6) for _ in range(2)],1).astype(np.float32); ir=filt(filt(ir,'lowpass',5200),'highpass',220); ir[:int(.012*SR)]=0; ir/=np.sqrt((ir**2).sum(0))
    wet=np.zeros((n,2),np.float32); cuts=[0]+[int(s*SR) for s in stops]+[n]
    for a,b in zip(cuts,cuts[1:]):   # reverb never crosses a hard stop
        for c in (0,1): wet[a:b,c]=fftconvolve(bus['rev'][a:b,c],ir[:,c])[:b-a]
    d,f,t,b=[bus[k][:n] for k in ('drum','fx','tone','bass')]
    m=d*.72+filt(d,'highpass',500)*2.1+f*.80+filt(f,'highpass',500)*.9+t*.42+b*.40+wet*.16
    m=filt(m*np.interp(np.arange(n)/SR,*zip(*ride))[:,None].astype(np.float32),'highpass',28); fo=int(.5*SR); m[-fo:]*=(np.linspace(1,0,fo)**1.5)[:,None]; me=pl.Meter(SR); g=1.
    for _ in range(6): o=limit(m*g); l=me.integrated_loudness(o.astype(np.float64)); g*=10**((-14.0-l)/20)
    sf.write(path,o,SR,subtype='FLOAT'); hp=filt(o,'highpass',300,4); print(path.split('/')[-1],'LUFS',round(l,1),'peak',round(float(20*np.log10(np.abs(resample_poly(o,4,1,axis=0)).max())),1),'| each second above 300 Hz:',' '.join(f'{20*np.log10(np.sqrt((hp[int(q*SR):int((q+1)*SR)]**2).mean())+1e-9):.0f}' for q in range(int(dur))))
