// One worker: takes ranges and writes them at their place in one file, without going through the page.
let h, dir
onmessage = async e => { const m = e.data
  if (m.open) { dir = await navigator.storage.getDirectory(); const f = await dir.getFileHandle('big', { create: true }); h = await f.createSyncAccessHandle({ mode: 'readwrite-unsafe' }); return postMessage('open') }
  const r = await fetch(m.url, m.opt), rd = r.body.getReader({ mode: 'byob' }); let at = m.at, buf = new ArrayBuffer(1 << 20)
  for (;;) { const { done, value } = await rd.read(new Uint8Array(buf)); if (done) break; h.write(value, { at }); at += value.length; buf = value.buffer }
  h.flush(); h.close(); postMessage('done') }
