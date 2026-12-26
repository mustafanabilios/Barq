import sys,subprocess,threading,time,shutil
from playwright.sync_api import sync_playwright
MB=1<<20
def top():
    time.sleep(2.2); o=subprocess.run("top -b -n1 -H -w 200 | head -13 | tail -6",shell=True,capture_output=True,text=True).stdout
    print("   busiest:",[ (l.split()[8],l.split()[-1]) for l in o.strip().splitlines() if len(l.split())>10][:4])
with sync_playwright() as p:
    shutil.rmtree('/tmp/weblab-profile',ignore_errors=True)
    c=p.chromium.launch_persistent_context('/tmp/weblab-profile',executable_path="/usr/bin/google-chrome",headless=True,args=["--no-sandbox"])
    pg=c.new_page(); pg.set_default_timeout(60000); pg.goto("http://127.0.0.1:8080/")
    for label,js in [("WebTransport x1","run('wt',1<<28,1)"),("WebTransport x4","run('wt',1<<28,4)"),("disk worker x1","run('disk',1<<30,1)"),("disk worker x4","run('disk',1<<30,4)"),("createWritable x1","run('writable',1<<30)"),("PUT 8MB x4 (now)","run('put',1<<29,4,8<<20)"),("PUT 32MB x4","run('put',1<<29,4,32<<20)"),("PUT 8MB x1","run('put',1<<29,1,8<<20)")]:
        th=threading.Thread(target=top); th.start() if 'Tr' in label else None
        r=[]
        for _ in range(3):
            try: r.append(pg.evaluate(js))
            except Exception as e: print(label,str(e)[:200]); break
        if th.ident: th.join()
        if r: print(f"{label:22s} {sorted(r)[len(r)//2]:6.0f} MB/s {[round(x) for x in r]}",flush=True)
    c.close()
