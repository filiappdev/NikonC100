import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PORT = Number(process.env.PORT || 3000);
const GITHUB_PAGES_BASE = 'https://filiappdev.github.io/NikonC100';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.woff2': 'font/woff2',
  '.wasm': 'application/wasm',
};

function hasFlutterSdk() {
  try {
    execSync('which flutter', { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

function renderIframeFallbackHtml() {
  return `<!DOCTYPE html>
<html lang="it">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>Rilievo Nikon C100 · Stazione Totale</title>
  <style>
    html, body {
      margin: 0;
      padding: 0;
      width: 100%;
      height: 100%;
      overflow: hidden;
      background: #171F21;
    }
    iframe {
      border: 0;
      width: 100%;
      height: 100%;
      display: block;
    }
  </style>
</head>
<body>
  <iframe
    src="${GITHUB_PAGES_BASE}/"
    title="Rilievo Nikon C100"
    allow="camera; microphone; geolocation; clipboard-read; clipboard-write; fullscreen"
  ></iframe>
</body>
</html>`;
}

function runBuild() {
  if (hasFlutterSdk()) {
    const res = spawnSync('flutter', ['build', 'web', '--release'], {
      cwd: __dirname,
      stdio: 'inherit',
    });
    if (res.status !== 0) {
      process.exit(res.status || 1);
    }
    return;
  }

  const distDir = path.join(__dirname, 'dist');
  fs.mkdirSync(distDir, { recursive: true });
  fs.writeFileSync(path.join(distDir, 'index.html'), renderIframeFallbackHtml(), 'utf8');
  console.log(`Preview collegata a GitHub Pages (${GITHUB_PAGES_BASE}/) in dist/.`);
}

function resolveSafePath(baseDir, reqPath) {
  const cleanRel = decodeURIComponent(reqPath.split('?')[0]).replace(/^\/+/, '');
  const full = path.resolve(baseDir, cleanRel);
  if (full !== baseDir && !full.startsWith(baseDir + path.sep)) {
    return null;
  }
  return full;
}

function serveFile(res, filePath) {
  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
  fs.createReadStream(filePath).pipe(res);
}

async function proxyToGithubPages(req, res) {
  const rawUrl = req.url || '/';
  const normalizedPath = rawUrl.replace(/^\/NikonC100(?=\/|$|\?)/, '') || '/';
  const upstreamPath = normalizedPath.startsWith('/') ? normalizedPath : `/${normalizedPath}`;
  const upstreamUrl = `${GITHUB_PAGES_BASE}${upstreamPath}`;

  try {
    const method = req.method === 'HEAD' ? 'HEAD' : 'GET';
    const upstreamRes = await fetch(upstreamUrl, {
      method,
      redirect: 'follow',
      headers: {
        'user-agent': req.headers['user-agent'] || 'NikonC100-Preview-Proxy',
      },
    });

    const contentType = upstreamRes.headers.get('content-type') || 'application/octet-stream';
    if (contentType.includes('text/html') && method !== 'HEAD') {
      const html = await upstreamRes.text();
      const rewritten = html.replace(
        /<base\s+href=["']\/NikonC100\/["']\s*\/?>/i,
        '<base href="/" />',
      );
      const buf = Buffer.from(rewritten, 'utf8');
      res.writeHead(upstreamRes.status, {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Length': buf.length,
        'Cache-Control': 'no-cache',
      });
      res.end(buf);
      return;
    }

    const body = method === 'HEAD'
      ? Buffer.alloc(0)
      : Buffer.from(await upstreamRes.arrayBuffer());

    const outHeaders = {
      'Content-Type': contentType,
      'Content-Length': body.length,
    };
    const cacheControl = upstreamRes.headers.get('cache-control');
    if (cacheControl) {
      outHeaders['Cache-Control'] = cacheControl;
    }
    res.writeHead(upstreamRes.status, outHeaders);
    res.end(body);
  } catch {
    const fallback = Buffer.from(renderIframeFallbackHtml(), 'utf8');
    res.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Length': fallback.length,
    });
    res.end(fallback);
  }
}

function startServer() {
  const builtWebDir = path.join(__dirname, 'build', 'web');
  const hasCompiledFlutterWeb = fs.existsSync(path.join(builtWebDir, 'flutter_bootstrap.js'));

  const server = http.createServer((req, res) => {
    if (hasCompiledFlutterWeb) {
      const reqUrl = req.url || '/';
      const target = reqUrl === '/'
        ? path.join(builtWebDir, 'index.html')
        : resolveSafePath(builtWebDir, reqUrl);
      if (target && fs.existsSync(target) && fs.statSync(target).isFile()) {
        serveFile(res, target);
        return;
      }
      serveFile(res, path.join(builtWebDir, 'index.html'));
      return;
    }

    void proxyToGithubPages(req, res);
  });

  server.listen(PORT, '0.0.0.0', () => {
    console.log(
      `Rilievo Nikon C-100 preview server listening on http://0.0.0.0:${PORT} -> ${GITHUB_PAGES_BASE}/`,
    );
  });
}

if (process.argv.includes('--build')) {
  runBuild();
} else {
  startServer();
}
