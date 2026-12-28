import sys,subprocess; from multiprocessing import Pool
import film; from kit import *
def work(a):
    try: return _work(a)
    except Exception as e: import traceback; traceback.print_exc(); return 1,a[2]
def _work(a):
    lo,hi,out,w,h,crf,step=a; f=Frame()
    p=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r',str(film.FPS//step),'-i','-','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-preset','medium' if step==1 else 'veryfast','-crf',str(crf),'-g','60','-threads','1','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',out],stdin=subprocess.PIPE)
    for i in range(lo,hi,step):
        b=cv2.cvtColor(film.picture(i,f),cv2.COLOR_BGRA2RGB)
        if w!=W: b=cv2.resize(b,(w,h),interpolation=cv2.INTER_AREA)
        p.stdin.write(b.tobytes())
    p.stdin.close(); return p.wait(),out
if __name__=='__main__':
    cv2.setNumThreads(1); out=sys.argv[1]; proxy='proxy' in sys.argv; n=int(film.END*film.FPS); w,h,crf,step=(540,960,24,2) if proxy else (W,H,15,1)
    cuts=[0,180,480,600,780,870,960,1140,1290,1500,n]; jobs=[(a,b,f'../work/{"p" if proxy else "s"}{k:02d}.mp4',w,h,crf,step) for k,(a,b) in enumerate(zip(cuts,cuts[1:]))]
    with Pool(2) as P: r=P.map(work,jobs,chunksize=1)
    assert all(c==0 for c,_ in r); open('../work/list.txt','w').write(''.join(f"file '{os.path.abspath(o)}'\n" for _,o in r))
    subprocess.check_call(['ffmpeg','-y','-loglevel','error','-f','concat','-safe','0','-i','../work/list.txt','-i','../work/mix.wav','-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','256k','-t',str(film.END),'-movflags','+faststart',out])
