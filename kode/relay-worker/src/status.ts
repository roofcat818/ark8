export function statusPage(): string {
  return `<!doctype html>
<html lang="tr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>KODE Relay</title>
  <style>
    :root { color-scheme: dark; }
    body {
      margin: 0; min-height: 100vh; display: grid; place-items: center;
      background: #0c0c0d; color: #f4f1ea;
      font-family: ui-sans-serif, system-ui, sans-serif;
    }
    main { width: min(36rem, calc(100% - 2rem)); }
    h1 { margin: 0 0 0.4rem; letter-spacing: 0.08em; color: #c81e32; }
    p { color: #b7b1a6; line-height: 1.5; }
    code { color: #f4f1ea; }
    ul { padding-left: 1.1rem; color: #d8d2c8; }
  </style>
</head>
<body>
  <main>
    <h1>KODE</h1>
    <p>Sıfır log, yalnızca RAM, mühürlü gönderici rölesi. Kimlik, IP ve sosyal grafik tutulmaz.</p>
    <ul>
      <li>Durum: <code>GET /health</code></li>
      <li>Anlık kanal: <code>GET /v1/ws</code></li>
      <li>Davet bırak: <code>POST /invite</code></li>
      <li>Davet al: <code>POST /invite/take</code></li>
      <li>Şifreli arama sinyali: <code>POST/GET /v1/call-signal</code></li>
      <li>TURN: <code>POST /v1/turn-credentials</code></li>
    </ul>
  </main>
</body>
</html>`;
}
