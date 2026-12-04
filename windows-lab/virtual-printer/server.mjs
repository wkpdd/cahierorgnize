#!/usr/bin/env node
// Virtual thermal receipt printer.
//
// Listens on TCP 9100 (the "RAW / JetDirect" port every network receipt printer uses),
// understands ESC/POS, answers status queries, and saves every receipt as .bin (exact
// bytes), .txt and .html. A small web page shows the receipts live.
//
//   node windows-lab/virtual-printer/server.mjs [--port 9100] [--http-port 9101]
//        [--out printer-out] [--columns 48] [--code-page cp858] [--host 0.0.0.0]

import net from 'node:net';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { EscPosPrinter, renderText, renderHtml, RECEIPT_CSS } from './escpos.mjs';

const { values: opt } = parseArgs({
  options: {
    port: { type: 'string', default: '9100' },
    'http-port': { type: 'string', default: '9101' },
    host: { type: 'string', default: '0.0.0.0' },
    out: { type: 'string', default: 'printer-out' },
    columns: { type: 'string', default: '48' },
    'code-page': { type: 'string', default: 'cp437' },
    help: { type: 'boolean', short: 'h', default: false },
  },
});

if (opt.help) {
  console.log(`Virtual ESC/POS receipt printer
  --port N         raw printing port (default 9100)
  --http-port N    web viewer port, 0 to disable (default 9101)
  --host ADDR      address to listen on (default 0.0.0.0 so the Windows VM can reach it)
  --out DIR        where receipts are saved (default ./printer-out)
  --columns N      characters per line: 48 = 80 mm paper, 32 = 58 mm (default 48)
  --code-page CP   code page before any ESC t: cp437, cp850, cp858, windows-1252, windows-1256...`);
  process.exit(0);
}

const columns = Number(opt.columns);
const outDir = path.resolve(opt.out);
fs.mkdirSync(outDir, { recursive: true });

let counter = 0;
function save(receipt, rawBytes, peer) {
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const base = path.join(outDir, `receipt-${stamp}-${String(++counter).padStart(3, '0')}`);
  const text = renderText(receipt, columns);
  fs.writeFileSync(`${base}.bin`, rawBytes);
  fs.writeFileSync(`${base}.txt`, text + '\n');
  fs.writeFileSync(`${base}.html`, renderHtml(receipt, columns));
  fs.writeFileSync(`${base}.json`, JSON.stringify({ from: peer, ...receipt }, null, 2));

  console.log(`\n=== receipt from ${peer} → ${path.relative(process.cwd(), base)}.txt`);
  console.log(text);
  if (receipt.events.length) console.log(`events: ${receipt.events.join(', ')}`);
  if (receipt.unknown.length) console.log(`not understood: ${receipt.unknown.join('; ')}`);
}

const server = net.createServer((socket) => {
  const peer = `${socket.remoteAddress}:${socket.remotePort}`;
  let chunks = [];
  const printer = new EscPosPrinter({
    codePage: opt['code-page'],
    reply: (bytes) => socket.writable && socket.write(bytes),
    onReceipt: (receipt) => {
      // Apps often connect only to ask "are you online / paper OK?": log it, no paper.
      if (!receipt.items.length) console.log(`${peer}: ${receipt.events.join(', ')}`);
      else save(receipt, Buffer.concat(chunks), peer);
      chunks = [];
    },
  });
  socket.on('data', (data) => {
    chunks.push(data);
    printer.write(data);
  });
  socket.on('end', () => printer.end());
  socket.on('error', (err) => console.error(`connection ${peer}: ${err.message}`));
});

server.listen(Number(opt.port), opt.host, () => {
  console.log(`virtual thermal printer listening on ${opt.host}:${opt.port} (ESC/POS, ${columns} columns)`);
  console.log(`receipts are saved in ${outDir}`);
});

if (Number(opt['http-port'])) {
  http
    .createServer((req, res) => {
      const files = fs
        .readdirSync(outDir)
        .filter((f) => f.endsWith('.html'))
        .sort()
        .reverse()
        .slice(0, 50);
      const cards = files
        .map((f) => `<figure><figcaption>${f.replace('.html', '')}</figcaption>${fs.readFileSync(path.join(outDir, f), 'utf8')}</figure>`)
        .join('');
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      res.end(`<!doctype html><meta charset="utf-8"><title>Virtual thermal printer</title>
<meta http-equiv="refresh" content="3">
<style>body{font-family:system-ui,sans-serif;background:#e9e9ec;margin:24px}
h1{font-size:18px}main{display:flex;flex-wrap:wrap;gap:24px;align-items:flex-start}
figure{margin:0}figcaption{font-size:11px;color:#666;margin-bottom:4px}${RECEIPT_CSS}</style>
<h1>Virtual thermal printer: ${files.length ? `${files.length} latest receipts` : 'waiting for the first print…'}</h1>
<main>${cards}</main>`);
    })
    .listen(Number(opt['http-port']), '127.0.0.1', () =>
      console.log(`live view: http://127.0.0.1:${opt['http-port']}`),
    );
}
