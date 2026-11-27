// Servidor estático mínimo para la vista previa web del POS (build/web).
// Uso: node scripts/servir-web.mjs [puerto]
import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';

const raiz = join(fileURLToPath(new URL('..', import.meta.url)), 'build', 'web');
const puerto = Number(process.argv[2] ?? 5080);
const tipos = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.ico': 'image/x-icon', '.svg': 'image/svg+xml',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css', '.map': 'application/json',
};

createServer((req, res) => {
  const ruta = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^([/\\])+/, '');
  let archivo = join(raiz, ruta);
  if (!archivo.startsWith(raiz) || !existsSync(archivo) || statSync(archivo).isDirectory()) archivo = join(raiz, 'index.html');
  res.writeHead(200, { 'Content-Type': tipos[extname(archivo)] ?? 'application/octet-stream', 'Cache-Control': 'no-cache' });
  createReadStream(archivo).pipe(res);
}).listen(puerto, 'localhost', () => console.log(`POS web en http://localhost:${puerto}`));
