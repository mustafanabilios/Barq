from playwright.sync_api import sync_playwright
import shutil
for grant in (False,True):
  with sync_playwright() as p:
    shutil.rmtree('/tmp/weblab-profile',ignore_errors=True)
    c=p.chromium.launch_persistent_context('/tmp/weblab-profile',executable_path="/usr/bin/google-chrome",headless=True,ignore_https_errors=True,args=["--no-sandbox","--ip-address-space-overrides=127.0.0.1:8443=public,LOCAL_IP:8080=local,LOCAL_IP:4433=local"])
    if grant:
        for n in ("local-network-access","local-network"):
            try: c.grant_permissions([n],origin="https://127.0.0.1:8443"); print("granted",n)
            except Exception as e: print("grant",n,str(e).splitlines()[0][:120])
    pg=c.new_page(); pg.on("console",lambda m:print("   console:",m.text[:230])); pg.goto("https://127.0.0.1:8443/")
    print("allowed by the person:",grant,"| secure page:",pg.evaluate("isSecureContext"),"| can save into a folder:",pg.evaluate("'showDirectoryPicker' in window"))
    pg.evaluate("()=>{window.LOCAL='http://LOCAL_IP:8080';window.LHOST='LOCAL_IP'}")
    for label,js in [("plain fetch","fetch('http://LOCAL_IP:8080/hash').then(r=>r.text()).then(x=>x.length)"),("fetch marked local","fetch('http://LOCAL_IP:8080/hash',{targetAddressSpace:'local'}).then(r=>r.text()).then(x=>x.length)")]:
        try: print("  ",label,pg.evaluate("Promise.race(["+js+",new Promise((_,n)=>setTimeout(()=>n(new Error('no answer in 5 s')),5000))])"))
        except Exception as e: print("  ",label,"->",str(e).splitlines()[0][:150])
    if grant:
        # rebuild base/opt inside the page for the speed runs
        for label,js in [("1 GB, 4 parts, straight to memory","(async()=>{const n=1<<30,t=performance.now();await Promise.all([0,1,2,3].map(()=>fetch('http://LOCAL_IP:8080/get?n='+n/4,{targetAddressSpace:'local'}).then(r=>drain(r.body))));return n/(performance.now()-t)/1000})()"),
                         ("1 GB to disk through a stream","(async()=>{const n=1<<30,d=await navigator.storage.getDirectory(),w=await(await d.getFileHandle('q',{create:true})).createWritable();const t=performance.now();const r=await fetch('http://LOCAL_IP:8080/get?n='+n,{targetAddressSpace:'local'});await r.body.pipeTo(w);return n/(performance.now()-t)/1000})()")]:
            try: print("  ",label,round(pg.evaluate(js)),"MB/s")
            except Exception as e: print("  ",label,"->",str(e).splitlines()[0][:200])
    c.close()
