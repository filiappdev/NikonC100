import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PORT = Number(process.env.PORT || 3000);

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

function renderLandingHtml() {
  return `<!DOCTYPE html>
<html lang="it">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Rilievo Nikon C100 · Progetto Flutter</title>
  <link rel="icon" type="image/png" href="/web/favicon.png" />
  <style>
    :root {
      color-scheme: light dark;
      --bg: #f6f6f2;
      --card: #ffffff;
      --text: #1c1b18;
      --muted: #5c5952;
      --accent: #3d6346;
      --blue: #2563eb;
      --red: #dc2626;
      --border: rgba(28, 27, 24, 0.12);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #141614;
        --card: #1d201d;
        --text: #f3f2ed;
        --muted: #b0aca3;
        --border: rgba(243, 242, 237, 0.14);
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      min-height: 100vh;
      display: grid;
      place-items: center;
      padding: 24px;
    }
    .card {
      width: 100%;
      max-width: 640px;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 20px;
      padding: 28px;
      box-shadow: 0 12px 36px rgba(0, 0, 0, 0.08);
    }
    .header {
      display: flex;
      align-items: center;
      gap: 16px;
      margin-bottom: 18px;
    }
    .logo {
      width: 56px;
      height: 56px;
      border-radius: 14px;
      object-fit: cover;
      background: #fff;
      padding: 4px;
      border: 1px solid var(--border);
    }
    h1 {
      margin: 0;
      font-size: 1.35rem;
      line-height: 1.2;
    }
    .subtitle {
      margin: 4px 0 0;
      font-size: 0.9rem;
      color: var(--muted);
    }
    .badges {
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin: 16px 0;
    }
    .chip {
      font-size: 0.78rem;
      font-weight: 700;
      padding: 5px 10px;
      border-radius: 8px;
      border: 1px solid var(--border);
    }
    .chip-red { color: var(--red); border-color: rgba(220, 38, 38, 0.3); }
    .chip-blue { color: var(--blue); border-color: rgba(37, 99, 235, 0.3); }
    pre {
      background: rgba(0, 0, 0, 0.06);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 14px;
      overflow-x: auto;
      font-size: 0.85rem;
      line-height: 1.5;
    }
    @media (prefers-color-scheme: dark) {
      pre { background: rgba(255, 255, 255, 0.06); }
    }
    p { line-height: 1.55; font-size: 0.95rem; }
  </style>
</head>
<body>
  <main class="card">
    <div class="header">
      <img class="logo" src="/assets/images/foto_strumento_nikon_c100.png" alt="Nikon C-100" />
      <div>
        <h1>Rilievo Nikon C-100</h1>
        <p class="subtitle">Progetto Flutter multi-piattaforma (Android, iOS, Web, Desktop)</p>
      </div>
    </div>
    <p>
      L'applicazione Flutter è configurata nella cartella principale del repository con acquisizione OCR display C-100,
      calcolo automatico della <strong>Quota terra rel. ST1</strong>, gestione fino a 20 planimetrie ed export XLSX, DXF, CSV e ZIP.
    </p>
    <div class="badges">
      <span class="chip chip-red">Stazioni: Triangolo Rosso CAD</span>
      <span class="chip chip-blue">Punti rilevati: Target Blu CAD</span>
    </div>
    <pre>flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d chrome</pre>
  </main>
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
  fs.writeFileSync(path.join(distDir, 'index.html'), renderLandingHtml(), 'utf8');

  const assetsSrc = path.join(__dirname, 'assets', 'images');
  const assetsDst = path.join(distDir, 'assets', 'images');
  if (fs.existsSync(assetsSrc)) {
    fs.mkdirSync(assetsDst, { recursive: true });
    for (const file of fs.readdirSync(assetsSrc)) {
      fs.copyFileSync(path.join(assetsSrc, file), path.join(assetsDst, file));
    }
  }

  const webDir = path.join(__dirname, 'web');
  if (fs.existsSync(path.join(webDir, 'favicon.png'))) {
    fs.mkdirSync(path.join(distDir, 'web'), { recursive: true });
    fs.copyFileSync(path.join(webDir, 'favicon.png'), path.join(distDir, 'web', 'favicon.png'));
  }

  console.log('Flutter SDK non presente nel container Node: generato bundle statico in dist/.');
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

function startServer() {
  const builtWebDir = path.join(__dirname, 'build', 'web');
  const hasCompiledFlutterWeb = fs.existsSync(path.join(builtWebDir, 'flutter_bootstrap.js'));

  const server = http.createServer((req, res) => {
    const reqUrl = req.url || '/';

    if (hasCompiledFlutterWeb) {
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

    if (reqUrl.startsWith('/assets/') || reqUrl.startsWith('/web/')) {
      const target = resolveSafePath(__dirname, reqUrl);
      if (target && fs.existsSync(target) && fs.statSync(target).isFile()) {
        serveFile(res, target);
        return;
      }
    }

    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(renderLandingHtml());
  });

  server.listen(PORT, '0.0.0.0', () => {
    console.log(`Rilievo Nikon C-100 preview server listening on http://0.0.0.0:${PORT}`);
  });
}

if (process.argv.includes('--build')) {
  runBuild();
} else {
  startServer();
}
