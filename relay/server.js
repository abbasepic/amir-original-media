// Upload relay inside Iran: Rubika's upload servers only accept connections from Iranian IPs.
// POST /upload {url, b64, name, type} with header x-key -> forwards the file to Rubika's upload_url.
// It never sees the bot token (upload_url is a one-time link). GET /probe checks the route to Rubika.
const http = require('http');
const KEY = process.env.RELAY_KEY || '';
const send = (res, code, obj) => { res.writeHead(code, { 'content-type': 'application/json' }); res.end(JSON.stringify(obj)) };
http.createServer((req, res) => {
  if (req.method === 'GET' && req.url === '/') return send(res, 200, { ok: true, service: 'rubika-relay' });
  if (req.headers['x-key'] !== KEY || !KEY) return send(res, 403, { ok: false, error: 'forbidden' });
  if (req.method === 'GET' && req.url === '/probe') {
    return fetch('https://messengerg2f1.rubika.ir/', { signal: AbortSignal.timeout(15000) })
      .then(r => send(res, 200, { ok: true, status: r.status })).catch(e => send(res, 200, { ok: false, error: String(e.cause || e) }));
  }
  if (req.method !== 'POST' || req.url !== '/upload') return send(res, 404, { ok: false });
  const chunks = []; let size = 0;
  req.on('data', d => { size += d.length; if (size > 20e6) req.destroy(); else chunks.push(d) });
  req.on('end', async () => {
    try {
      const { url, b64, name = 'post.jpg', type = 'image/jpeg' } = JSON.parse(Buffer.concat(chunks).toString());
      if (!process.env.ALLOW_ANY && !/^https:\/\/[a-z0-9.-]+\.rubika\.ir\/upload\//.test(url)) return send(res, 400, { ok: false, error: 'bad url' });
      const fd = new FormData(); fd.append('file', new Blob([Buffer.from(b64, 'base64')], { type }), name);
      let last;
      for (let i = 0; i < 3; i++) {
        try { const r = await fetch(url, { method: 'POST', body: fd, signal: AbortSignal.timeout(60000) }); return send(res, 200, { ok: true, status: r.status, body: await r.text() }) }
        catch (e) { last = e; await new Promise(r => setTimeout(r, 2000)) }
      }
      send(res, 502, { ok: false, error: String(last && (last.cause || last)) });
    } catch (e) { send(res, 400, { ok: false, error: String(e) }) }
  });
}).listen(process.env.PORT || 3000, () => console.log('relay up'));
