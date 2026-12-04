// A typical receipt as raw ESC/POS bytes. Used by the tests and by
//   node windows-lab/virtual-printer/sample-receipt.mjs [host] [port]
// to send one print job to a printer (virtual or real) over the network.

import net from 'node:net';
import { fileURLToPath } from 'node:url';

const ESC = 0x1b;
const GS = 0x1d;

// French text in code page 858 (850 + euro sign), as a French/Algerian POS app would send it.
const CP858_ENCODE = { â: 0x83, à: 0x85, ç: 0x87, ê: 0x88, è: 0x8a, é: 0x82, î: 0x8c, ô: 0x93, ù: 0x97, É: 0x90, '€': 0xd5 };
const text = (s) => [...s].map((ch) => CP858_ENCODE[ch] ?? ch.charCodeAt(0));

function qr(data) {
  const bytes = [...Buffer.from(data, 'utf8')];
  const len = bytes.length + 3;
  return [
    GS, 0x28, 0x6b, 4, 0, 49, 65, 50, 0, // model 2
    GS, 0x28, 0x6b, 3, 0, 49, 67, 6, // module size
    GS, 0x28, 0x6b, len & 0xff, len >> 8, 49, 80, 48, ...bytes, // store
    GS, 0x28, 0x6b, 3, 0, 49, 81, 48, // print
  ];
}

export function sampleReceipt() {
  return Uint8Array.from([
    ESC, 0x40, // initialise
    ESC, 0x74, 19, // code page 858
    ESC, 0x61, 1, // centre
    GS, 0x21, 0x11, ...text('SARL EXEMPLE'), 0x0a, // double size
    GS, 0x21, 0x00, ...text('Réception des plis'), 0x0a,
    ESC, 0x61, 0, // left
    ESC, 0x45, 1, ...text('Désignation          Qté      Montant'), 0x0a, ESC, 0x45, 0,
    ...text('Câble électrique 2.5   10    4 500,00 DA'), 0x0a,
    ...text('Disjoncteur 16A         2    3 200,00 DA'), 0x0a,
    ESC, 0x61, 2, // right
    ESC, 0x45, 1, ...text('TOTAL TTC : 7 700,00 DA'), 0x0a, ESC, 0x45, 0,
    ESC, 0x61, 1,
    GS, 0x6b, 73, 11, 0x7b, 0x42, ...text('BC-000123'), // CODE128
    ...qr('https://example.com/bc/123'),
    ESC, 0x64, 3, // feed 3 lines
    ESC, 0x70, 0, 25, 250, // open cash drawer
    GS, 0x56, 66, 0, // partial cut with feed
  ]);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const host = process.argv[2] ?? '127.0.0.1';
  const port = Number(process.argv[3] ?? 9100);
  const socket = net.connect(port, host, () => {
    socket.end(sampleReceipt());
    console.log(`sent a sample receipt to ${host}:${port}`);
  });
  socket.on('error', (err) => {
    console.error(`could not reach a printer on ${host}:${port}: ${err.message}`);
    process.exit(1);
  });
}
