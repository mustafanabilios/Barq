import http from 'node:http'; import https from 'node:https'; import fs from 'node:fs'; import crypto from 'node:crypto'
import { WebSocketServer } from 'ws'; import ndc from 'node-datachannel'; import { Http3Server } from '@fails-components/webtransport'
const cert = fs.readFileSync('c.pem', 'utf8'), key = fs.readFileSync('k.pem', 'utf8')
const hash = crypto.createHash('sha256').update(new crypto.X509Certificate(cert).raw).digest('hex')
const block = crypto.randomBytes(2 << 20)
const wait = (e, n) => new Promise(r => e.once(n, r))
async function handler(q, r) {
  const u = new URL(q.url, 'http://x'), n = +u.searchParams.get('n')
  r.setHeader('Access-Control-Allow-Origin', '*'); r.setHeader('Access-Control-Allow-Methods', '*'); r.setHeader('Access-Control-Allow-Headers', '*')
  if (q.method === 'OPTIONS') { r.writeHead(204); return r.end() }
  if (u.pathname === '/hash') return r.end(hash)
  if (u.pathname === '/put') { let k = 0; q.on('data', d => k += d.length); await wait(q, 'end'); return r.end('' + k) }
  if (u.pathname === '/get') {
    const h = { 'Content-Type': 'application/octet-stream', 'Content-Length': n, 'Cache-Control': 'no-store' }
    if (u.searchParams.get('dl')) h['Content-Disposition'] = 'attachment; filename="big.bin"'
    r.writeHead(200, h); let left = n, gone = false; r.setMaxListeners(0); r.on('close', () => gone = true)
    while (left > 0 && !gone) { const k = Math.min(left, block.length); left -= k; if (!r.write(k === block.length ? block : block.subarray(0, k))) await Promise.race([wait(r, 'drain'), wait(r, 'close')]) }
    return r.end()
  }
  if (u.pathname === '/rtc') {
    let b = ''; for await (const d of q) b += d; const offer = JSON.parse(b)
    const pc = new ndc.PeerConnection('s', { iceServers: [], maxMessageSize: 262144 })
    pc.onDataChannel(d => { let left = n; const piece = block.subarray(0, 262144); d.setBufferedAmountLowThreshold(2 << 20)
      const go = () => { while (left > 0 && d.bufferedAmount() < (8 << 20)) { const k = Math.min(left, piece.length); d.sendMessageBinary(piece.subarray(0, k)); left -= k } }
      d.onBufferedAmountLow(go); d.onOpen(go); globalThis.keep = [pc, d]; setTimeout(go, 50) })
    pc.onGatheringStateChange(s => { if (s === 'complete') r.end(JSON.stringify(pc.localDescription())) })
    pc.setRemoteDescription(offer.sdp, offer.type); return
  }
  if (u.pathname === '/w.js') { r.setHeader('Content-Type', 'text/javascript'); return r.end(fs.readFileSync('w.js')) }
  r.setHeader('Content-Type', 'text/html'); r.end(fs.readFileSync('page.html'))
}
const h1 = http.createServer({ highWaterMark: 4 << 20 }, handler).listen(8080, '0.0.0.0'); https.createServer({ cert, key }, handler).listen(8443, '0.0.0.0')
new WebSocketServer({ server: h1, path: '/ws', perMessageDeflate: false }).on('connection', async (c, q) => {
  let left = +new URL(q.url, 'http://x').searchParams.get('n')
  while (left > 0) { const k = Math.min(left, 1 << 20); left -= k; await new Promise(r => c.send(block.subarray(0, k), r)) } })
const h3 = new Http3Server({ port: 4433, host: '0.0.0.0', secret: 'x', cert, privKey: key, initialStreamFlowControlWindow: 16 << 20, initialSessionFlowControlWindow: 32 << 20, streamShouldAutoTuneReceiveWindow: true, sessionShouldAutoTuneReceiveWindow: true })
h3.startServer()
for await (const s of h3.sessionStream('/wt')) (async () => { await s.ready
  for await (const st of s.incomingBidirectionalStreams) (async () => {
    const rd = st.readable.getReader(), w = st.writable.getWriter(); const { value } = await rd.read(); const v = new DataView(value.buffer, value.byteOffset); let left = v.getFloat64(1)
    if (value[0] === 103) { while (left > 0) { const k = Math.min(left, 1 << 20); left -= k; await w.ready; w.write(block.subarray(0, k)) } await w.close() }
    else { let got = value.length - 9; for (;;) { const { done, value } = await rd.read(); if (done) break; got += value.length } await w.write(new TextEncoder().encode('' + got)); await w.close() }
  })().catch(e => console.log('stream', e.message)) })().catch(() => {})
