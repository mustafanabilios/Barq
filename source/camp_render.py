import sys,subprocess,time; from multiprocessing import Pool
import camp,ads; from kit import *
LG='en' if ads.EN else 'ar'
def one(name):
    try:
        n=round(ads.ADS[name][0]*60); out=f'../camp/v/{name}-{LG}.mp4'; f=Frame(); a=time.time()
        p=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','60','-i','-','-i','../work/'+(f'ad{name[0]}' if name[0].isdigit() else name)+'.wav','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-map','0:v','-map','1:a','-c:v','libx264','-profile:v','high','-level','4.2','-preset','medium','-crf','20','-maxrate','8M','-bufsize','14M','-g','60','-threads','1','-tag:v','avc1','-color_range','tv','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','aac','-b:a','192k','-t',str(n/60),'-movflags','+faststart',out],stdin=subprocess.PIPE)
        for i in range(n): p.stdin.write(cv2.cvtColor(ads.frame(name,i,f),cv2.COLOR_BGRA2RGB).tobytes())
        p.stdin.close(); return p.wait(),out,round(time.time()-a)
    except Exception: import traceback; traceback.print_exc(); return 1,name,0
if __name__=='__main__':
    cv2.setNumThreads(1); names=[k for k in ads.ADS if len(sys.argv)<2 or k in sys.argv[1].split(',')]
    with Pool(2) as P:
        for r in P.imap_unordered(one,names,chunksize=1): print(r,flush=True)
