import ctypes, math, os, numpy as np, cv2, cairocffi as cairo, uharfbuzz as hb
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.dirname(HERE)
W,H=1080,1920
_c=ctypes.CDLL(HERE+'/dots.so'); _p=ctypes.c_void_p
for f in ('caps','caps_rgb'): getattr(_c,f).restype=None
def _f(a): return np.ascontiguousarray(a,np.float32)
class Frame:
    def __init__(s,bg=0):
        s.buf=np.empty((H,W,4),np.uint8); s.buf[:]=bg
        s.surf=cairo.ImageSurface(cairo.FORMAT_RGB24,W,H,data=s.buf,stride=W*4); s.x=cairo.Context(s.surf)
        s.mask=np.zeros((H,W),np.uint8)
    def clear(s,bg): s.x.identity_matrix(); s.surf.flush(); s.buf[:]=bg; s.surf.mark_dirty()
    def dots(s,x,y,r,a=1.,px=None,py=None,diff=True):
        """Black on white, white on black. px,py: where the dot was when the shutter opened."""
        x,y=_f(x),_f(y); n=len(x)
        if not n: return
        r=_f(np.broadcast_to(r,n)); a=_f(np.broadcast_to(a,n)); px=x if px is None else _f(px); py=y if py is None else _f(py)
        s.surf.flush(); s.mask[:]=0
        _c.caps(_p(s.mask.ctypes.data),W,H,n,*[_p(q.ctypes.data) for q in (px,py,x,y,r,a)])
        _c.diff(_p(s.buf.ctypes.data),_p(s.mask.ctypes.data),ctypes.c_long(W*H)); s.surf.mark_dirty()
    def dots_rgb(s,x,y,r,c,a=1.,px=None,py=None):
        x,y=_f(x),_f(y); n=len(x)
        if not n: return
        r=_f(np.broadcast_to(r,n)); a=_f(np.broadcast_to(a,n)); c=_f(c); px=x if px is None else _f(px); py=y if py is None else _f(py)
        s.surf.flush(); _c.caps_rgb(_p(s.buf.ctypes.data),W,H,n,*[_p(q.ctypes.data) for q in (px,py,x,y,r,a,c)]); s.surf.mark_dirty()

# ---------- easing ----------
def cl(t,a=0.,b=1.): return min(b,max(a,t))
def part(t,a,b): return cl((t-a)/(b-a))
def smooth(t): t=cl(t); return t*t*(3-2*t)
def out3(t): t=cl(t); return 1-(1-t)**3
def out5(t): t=cl(t); return 1-(1-t)**5
def in3(t): t=cl(t); return t**3
def inout(t): t=cl(t); return 4*t**3 if t<.5 else 1-(-2*t+2)**3/2
def back(t,s=1.4): t=cl(t); return 1+(s+1)*(t-1)**3+s*(t-1)**2
def mix(a,b,t): return a+(b-a)*t
def rnd(n,seed): return np.random.default_rng(seed).random(n).astype(np.float32)

# ---------- type ----------
_fonts={}
def font(name,**var):
    k=(name,tuple(sorted(var.items())))
    if k not in _fonts:
        face=hb.Face(hb.Blob.from_file_path(f'{ROOT}/fonts/{name}.ttf')); f=hb.Font(face)
        if var: f.set_variations(var)
        _fonts[k]=(f,face.upem)
    return _fonts[k]
AR=lambda w=600: font('Alexandria',wght=w)
UI=lambda w=800: font('Inter',wght=w,opsz=32)
def _contours(f,upem,gid,ox,oy):
    out=[];cur=[]
    s=1/upem
    P=lambda a,b:(ox+a*s,oy-b*s)
    def mv(a,b,_): cur.clear(); cur.append(('m',)+P(a,b))
    def ln(a,b,_): cur.append(('l',)+P(a,b))
    def cu(a,b,c,d,e,g,_): cur.append(('c',)+P(a,b)+P(c,d)+P(e,g))
    def qu(a,b,c,d,_):
        x0,y0=cur[-1][-2:]; ax,ay=P(a,b); ex,ey=P(c,d)
        cur.append(('c',x0+2/3*(ax-x0),y0+2/3*(ay-y0),ex+2/3*(ax-ex),ey+2/3*(ay-ey),ex,ey))
    def cp(_): out.append(list(cur)); cur.clear()
    d=hb.DrawFuncs(); d.set_move_to_func(mv); d.set_line_to_func(ln); d.set_cubic_to_func(cu); d.set_quadratic_to_func(qu); d.set_close_path_func(cp)
    f.draw_glyph(gid,d,None); return out
def _box(cs):
    p=np.array([q for c in cs for seg in c for q in zip(seg[1::2],seg[2::2])]); return p.min(0),p.max(0)
def _area(c):
    p=np.array([seg[-2:] for seg in c]); x,y=p[:,0],p[:,1]; return .5*np.sum(x*np.roll(y,-1)-y*np.roll(x,-1))
def trace(x,cs):
    for c in cs:
        for s in c: (x.move_to if s[0]=='m' else x.line_to if s[0]=='l' else x.curve_to)(*s[1:])
        x.close_path()
class G: pass
class Line:
    """One shaped line. Units: font size 1. Origin: centre of the ink horizontally, baseline vertically."""
    def __init__(s,text,f=None,track=0.,ar=True):
        runs=text if isinstance(text,list) else [(text,f or AR())]
        s.g=[]; pen=0.
        for tx,(fo,up) in runs:
            b=hb.Buffer(); b.add_str(tx); b.guess_segment_properties(); hb.shape(fo,b)
            for i,p in zip(b.glyph_infos,b.glyph_positions):
                cs=_contours(fo,up,i.codepoint,pen+p.x_offset/up,-p.y_offset/up)
                g=G(); g.cluster=i.cluster; g.body=[]; g.dots=[]; g.adv=p.x_advance/up
                out=math.copysign(1,max((_area(c) for c in cs),key=abs)) if cs else 1   # a hole turns the other way: the eye of a 6 is no dot
                for c in cs:
                    lo,hi=_box([c]); w,h=hi-lo; A=_area(c)*out
                    if ar and .05<w<.24 and abs(w-h)<.02 and abs(A/(w*h)-.785)<.09: g.dots.append(((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,w/2))
                    else: g.body.append(c)
                if cs: g.lo,g.hi=_box(cs); s.g.append(g)
                pen+=p.x_advance/up+track
        s.lo=np.min([g.lo for g in s.g],0); s.hi=np.max([g.hi for g in s.g],0); s.w=s.hi[0]-s.lo[0]
        cx=(s.lo[0]+s.hi[0])/2; s.shift(-cx)
    def shift(s,dx):
        for g in s.g:
            g.body=[[(q[0],)+tuple(v+dx if k%2==0 else v for k,v in enumerate(q[1:])) for q in c] for c in g.body]
            g.dots=[(a+dx,b,r) for a,b,r in g.dots]; g.lo=g.lo+[dx,0]; g.hi=g.hi+[dx,0]
        s.lo=s.lo+[dx,0]; s.hi=s.hi+[dx,0]
    def fit(s,width): return width/s.w
    def path(s,x,glyphs=None,dots=True):
        for g in (s.g if glyphs is None else glyphs):
            trace(x,g.body)
            if dots:
                for a,b,r in g.dots: x.new_sub_path(); x.arc(a,b,r,0,2*math.pi); x.close_path()
    def draw(s,x,cx,y,size,col=(1,1,1),alpha=1.,glyphs=None,dots=True,rot=0):
        x.save(); x.translate(cx,y); x.rotate(rot); x.scale(size,size); x.new_path(); s.path(x,glyphs,dots); x.set_source_rgba(*col,alpha); x.fill(); x.restore()
    def mask(s,cx,y,size,glyphs=None,dots=True):
        m=np.zeros((H,W),np.uint8); m=np.ascontiguousarray(m); su=cairo.ImageSurface(cairo.FORMAT_A8,W,H,data=m,stride=W); x=cairo.Context(su)
        s.draw(x,cx,y,size,(0,0,0),1,glyphs,dots); su.flush(); return m
def grid(mask,cell,thr=.35,jit=0,full=.62):
    """Halftone points of a mask on Barq's staggered grid: x, y, radius."""
    ch=cell; rows=int(H/ch); cols=int(W/cell)
    small=cv2.resize(mask,(cols*2,rows*2),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    small=cv2.blur(small,(2,2),anchor=(0,0))
    r,c=np.mgrid[0:rows,0:cols]; ox=np.where(r%2==0,.25,.75); sx=np.clip((2*(c+ox)-.5).round().astype(int),0,cols*2-1); v=small[r*2,sx]
    x=(c+ox)*W/cols; y=(r+.5)*H/rows; k=v>thr
    return x[k].astype(np.float32),y[k].astype(np.float32),(np.sqrt(v[k])*cell*full).astype(np.float32)
BOLT=[(13.5,2),(4,13.5),(10.5,13.5),(9.5,22),(20,9.5),(13.4,9.5)]
def bolt(x,cx,cy,side,col=(1,1,1),a=1.,path_only=False):
    x.new_path() if not path_only else None
    for i,(p,q) in enumerate(BOLT): (x.line_to if i else x.move_to)(cx+(p-11.76)/24*side,cy+(q-11.64)/24*side)
    x.close_path()
    if not path_only: x.set_source_rgba(*col,a); x.fill()
