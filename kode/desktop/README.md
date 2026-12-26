# KODE Desktop

Windows desktop client for KODE. It speaks the same sealed-sender inbox, dead-drop handshake, and relay endpoints as the iOS app.

## Develop

```bash
cd kode/desktop
npm install
npm test
npm run build
```

`npm test` covers the TypeScript crypto port and, when Swift is installed, a live Swift `KODECore` ↔ TypeScript envelope round trip. A committed Swift fixture is always decrypted in TypeScript.

## Windows portable build

On Windows:

```bash
npm run dist
```

The portable executable is written to `release/KODE-Windows-x64.exe`.
