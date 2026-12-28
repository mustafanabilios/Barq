# -*- coding: utf-8 -*-
"""Lays the campaign out as the `campaign` branch: one folder a day, a calendar, a table."""
import os,sys,csv,shutil,subprocess,datetime,glob,cv2,numpy as np
from camp_days import *
R='/home/claude/campaign'; VD='/home/claude/film/camp/v'; ST='/home/claude/film/camp/st'
RAW='https://raw.githubusercontent.com/mustafanabilios/Barq/campaign/'
START=datetime.date(2026,12,29); WD=['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد']; MO={12:'ديسمبر',1:'يناير',2:'فبراير'}
KIND={V:'فيديو',P:'بوستر',C:'ألبوم صور',Q:'سؤال'}
def date(d): return START+datetime.timedelta(days=d[0]-1)
def nice(x): return f'{WD[x.weekday()]} {x.day} {MO[x.month]}'
def run(*a): subprocess.check_call(a)
def files(d,l):
    n=f'barq-{d[0]:02d}-{l}'
    if d[2]==V: return [n+'.mp4',n+'-cover.jpg']
    if d[2]==C: return [f'{n}-{i+1}.jpg' for i in range(len(glob.glob(f'{ST}/{d[3]}-{l}-[0-9].jpg')))]
    return [n+'.png',n+'-story.png']
def box(t): return '```text\n'+t+'\n```\n'
if __name__=='__main__':
    os.makedirs(R+'/days',exist_ok=True); rows=[]; th=[]
    for d in D:
        fo=f'days/{d[0]:02d}-{d[1]}'; p=f'{R}/{fo}'; os.makedirs(p,exist_ok=True)
        for l in ('ar','en'):
            F=files(d,l)
            if d[2]==V:
                shutil.copy2(f'{VD}/{d[3]}-{l}.mp4',f'{p}/{F[0]}'); run('ffmpeg','-y','-loglevel','error','-ss',str(d[4]),'-i',f'{p}/{F[0]}','-frames:v','1','-q:v','3',f'{p}/{F[1]}')
            elif d[2]==C: [shutil.copy2(f'{ST}/{d[3]}-{l}-{i+1}.jpg',f'{p}/{f}') for i,f in enumerate(F)]
            else: shutil.copy2(f'{ST}/{d[3]}-{l}.png',f'{p}/{F[0]}'); shutil.copy2(f'{ST}/{d[3]}-{l}-story.png',f'{p}/{F[1]}')
        A,E=files(d,'ar'),files(d,'en'); u=lambda f:RAW+fo+'/'+f; cov=lambda F:F[1] if d[2]==V else F[0]
        def links(F):
            if d[2]==V: return f'**[⬇️ نزّل الفيديو]({u(F[0])})** · [الغلاف]({u(F[1])})'
            if d[2]==C: return 'نزّل الصور بالترتيب: '+' · '.join(f'**[{i+1}]({u(f)})**' for i,f in enumerate(F))
            return f'**[⬇️ نزّل الصورة]({u(F[0])})** · [مقاس الستوري]({u(F[1])})'
        nav=' · '.join(([f'[→ اليوم {d[0]-1}](../{D[d[0]-2][0]:02d}-{D[d[0]-2][1]}/)'] if d[0]>1 else [])+['[التقويم](../../README.md)']+([f'[اليوم {d[0]+1} ←](../{D[d[0]][0]:02d}-{D[d[0]][1]}/)'] if d[0]<30 else []))
        md=f'<div dir="rtl">\n\n# اليوم {d[0]}: {d[5]}\n\n{nice(date(d))} · {KIND[d[2]]}\n\n'
        if d[11]: md+=f'> **انتبه:** {d[11]}\n\n'
        md+=f'{links(A)}\n\n</div>\n\n<a href="{u(A[0])}"><img src="{cov(A)}" width="240" alt="{d[5]}"></a> <a href="{u(E[0])}"><img src="{cov(E)}" width="240" alt="{d[6]}"></a>\n\n<div dir="rtl">\n\n## النص العربي\n\nإنستغرام، تيك توك، فيسبوك، يوتيوب شورتس:\n\n</div>\n\n{box(full(d,"ar"))}\n<div dir="rtl">\n\nX وThreads:\n\n</div>\n\n{box(short(d,"ar"))}\n'
        md+=f'<div dir="rtl">\n\n## النسخة الإنجليزية\n\n{links(E)}\n\nإنستغرام، تيك توك، فيسبوك، يوتيوب شورتس:\n\n</div>\n\n{box(full(d,"en"))}\n<div dir="rtl">\n\nX وThreads:\n\n</div>\n\n{box(short(d,"en"))}\n<div dir="rtl">\n\n{nav}\n\n</div>\n'
        open(p+'/README.md','w').write(md)
        rows.append([d[0],date(d).isoformat(),{V:'video',P:'image',C:'carousel',Q:'image'}[d[2]],d[5],d[6],full(d,'ar'),full(d,'en'),short(d,'ar'),short(d,'en'),' '.join(u(f) for f in (A[:1] if d[2]!=C else A)),' '.join(u(f) for f in (E[:1] if d[2]!=C else E)),d[11]])
        for l,F in (('ar',A),('en',E)): th.append((l,d[0],f'{p}/{cov(F)}'))
    with open(R+'/calendar.csv','w',encoding='utf-8-sig',newline='') as f: w=csv.writer(f); w.writerow('day,date,type,title_ar,title_en,caption_ar,caption_en,x_ar,x_en,media_ar,media_en,note'.split(',')); w.writerows(rows)
    # the whole month in one picture
    for l in ('ar','en'):
        s=np.full((5*400+20,6*(300)+20,3),30,np.uint8)
        for k,(_,n,q) in enumerate(t for t in th if t[0]==l):
            a=cv2.imread(q); h,w=a.shape[:2]
            if h/w>1.4: c=int(w*1.25); o=int(h*(.2 if n==30 else .04 if n==4 else .085)); a=a[o:o+c]
            a=cv2.resize(a,(280,350),interpolation=cv2.INTER_AREA); c=k%6; c=5-c if l=='ar' else c; y,x=20+(k//6)*400,20+c*300; s[y+30:y+380,x:x+280]=a; cv2.putText(s,str(n),(x+ (252 if l=='ar' else 2),y+20),cv2.FONT_HERSHEY_SIMPLEX,.62,(235,235,235),2,cv2.LINE_AA)
        cv2.imwrite(f'{R}/month-{l}.jpg',s,[cv2.IMWRITE_JPEG_QUALITY,88])
    t='| اليوم | التاريخ | المنشور | النوع | تنزيل |\n|:-:|:-:|:--|:-:|:-:|\n'
    for d in D:
        fo=f'days/{d[0]:02d}-{d[1]}'; g=lambda l:RAW+fo+'/'+files(d,l)[0]; x=date(d); dl=f'[عربي]({g("ar")}) · [EN]({g("en")})' if d[2]!=C else f'[الصور]({fo}/)'
        t+=f'| {d[0]} | {nice(x)} | **[{d[5]}]({fo}/)**{" ⚠️" if d[0] in (27,28) else ""} | {KIND[d[2]]} | {dl} |\n'
    open(R+'/README.md','w').write(open('camp_readme.md').read().replace('{{TABLE}}',t))
    shutil.copy2('camp_replies.md',R+'/replies.md')
    S=R+'/source'; os.makedirs(S,exist_ok=True)
    for f in ('dots.c','kit.py','film.py','ads.py','camp.py','snd.py','score.py','ads_score.py','camp_score.py','render.py','camp_render.py','camp_stills.py','camp_days.py','camp_build.py','camp_readme.md','camp_replies.md'): shutil.copy2(f,S+'/'+f)
    open(S+'/README.md','w').write('# How it was made\n\nEvery frame is drawn by this code: Python, cairo, HarfBuzz and a small C file for the dots. The music is played from the scores here.\n\n```\ngcc -O3 -march=native -ffast-math -shared -fPIC -o dots.so dots.c -lm\nAD_LANG=ar python3 camp_score.py            # music, once\nAD_LANG=ar python3 camp_render.py cable     # one video; leave the name out for all\nAD_LANG=ar python3 camp_stills.py out       # posters and albums\npython3 camp_build.py                       # captions, calendar, folders\n```\n\nThe paths at the top of the files point at the machine it was made on; change them first.\n\n- Fonts, not included: [Alexandria](https://github.com/google/fonts/tree/main/ofl/alexandria) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter), SIL Open Font License 1.1. Put them in `fonts/`.\n- Recorded instruments: Versilian Community Sample Library, CC0.\n- App screens: `store/screenshots` on `main`; the one for “All my photos” is from `release/1.3`.\n')
