// Loopback origin for cloudflared. Only the signed APK and the mobile API are public.
import http from 'node:http';
import { createReadStream, statSync } from 'node:fs';
import { pipeline } from 'node:stream';

const apk = new URL('../build/share/public/Mac-On-Khong.apk', import.meta.url);
const routes = {
  GET: /^\/(garments\/[\w-]+\.jpg|api\/(garments|try-ons(\/[a-f\d-]{36}(\/(bottom|garment|result))?)?))$/,
  POST: /^\/api\/(auth\/(register|login|logout|change-password)|try-ons)$/,
  PUT: /^\/api\/try-ons\/[a-f\d-]{36}\/rating$/,
  DELETE: /^\/api\/(auth\/account|try-ons\/[a-f\d-]{36})$/,
};

const writes = new Map();
setInterval(() => writes.clear(), 60000).unref();
const server = http.createServer((req, res) => {
  const {method, url} = req;
  res.setHeader('Cache-Control', 'private, no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Robots-Tag', 'noindex, nofollow');
  function reject(status) {
    if (res.headersSent) return res.destroy();
    res.writeHead(status, {'Content-Type':'application/json'});
    res.end(JSON.stringify({code: status === 429 ? 'PROVIDER_BUSY' : 'REQUEST_INVALID'}));
  }
  if ((method === 'GET' || method === 'HEAD') && (url === '/' || url === '/Mac-On-Khong.apk')) {
    const file = statSync(apk, {throwIfNoEntry:false});
    if (!file) return reject(503);
    res.writeHead(200, {
      'Content-Type':'application/vnd.android.package-archive',
      'Content-Disposition':'attachment; filename="Mac-On-Khong.apk"',
      'Content-Length':file.size,
    });
    if (method === 'HEAD') return res.end();
    return pipeline(createReadStream(apk), res, () => {});
  }
  if (!Object.hasOwn(routes, method) || !routes[method].test(url)) return reject(404);
  if (method !== 'GET') {
    const ip = req.headers['cf-connecting-ip'] || req.socket.remoteAddress;
    const count = (writes.get(ip) || 0) + 1;
    writes.set(ip, count);
    if (count > 30) return reject(429);
    if (Number(req.headers['content-length']) > 32 * 1024 * 1024) return reject(413);
  }
  const headers = {};
  for (const name of ['authorization','content-type','content-length','idempotency-key']) {
    if (req.headers[name]) headers[name] = req.headers[name];
  }
  const upstream = http.request({hostname:'127.0.0.1', port:8080, method, path:url, headers}, response => {
    for (const name of ['content-type','content-length']) {
      if (response.headers[name]) res.setHeader(name, response.headers[name]);
    }
    res.writeHead(response.statusCode);
    pipeline(response, res, () => {});
  });
  upstream.setTimeout(60000, () => upstream.destroy());
  upstream.on('error', () => reject(502));
  req.on('error', () => upstream.destroy());
  req.pipe(upstream);
});
server.listen(18673,'127.0.0.1');
