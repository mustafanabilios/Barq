// cutter.mjs <port> <to port> <every ms> <pause ms>: a network that drops every connection again and again
import net from 'net';
const [port, to, every, pause] = process.argv.slice(2).map(Number), all = new Set(); let down = false, n = 0;
net.createServer(a => { if (down) return a.destroy(); const b = net.connect(to, '127.0.0.1'); all.add(a); all.add(b); a.pipe(b); b.pipe(a);
  for (const [x, y] of [[a, b], [b, a]]) { x.on('error', () => {}); x.on('close', () => { all.delete(x); y.destroy(); }); } }).listen(port);
setInterval(() => { if (!all.size) return; down = true; n++; for (const s of all) s.resetAndDestroy(); setTimeout(() => down = false, pause); console.log('cut', n); }, every);
