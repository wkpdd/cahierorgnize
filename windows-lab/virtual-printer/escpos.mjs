// A streaming ESC/POS interpreter: it understands what an Epson-compatible thermal
// receipt printer receives, turns it into a "receipt" (lines, cuts, barcodes, QR codes,
// cash-drawer kicks) and answers the status queries real printers answer.
// No dependencies, so it runs anywhere Node runs.

const NEED_MORE = Symbol('need-more');

// ---------------------------------------------------------------- code pages
const CP437 = [
  'ÇüéâäàåçêëèïîìÄÅ', 'ÉæÆôöòûùÿÖÜ¢£¥₧ƒ', 'áíóúñÑªº¿⌐¬½¼¡«»', '░▒▓│┤╡╢╖╕╣║╗╝╜╛┐',
  '└┴┬├─┼╞╟╚╔╩╦╠═╬╧', '╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀', 'αßΓπΣσµτΦΘΩδ∞φε∩', '≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ',
];
const CP850 = [
  'ÇüéâäàåçêëèïîìÄÅ', 'ÉæÆôöòûùÿÖÜø£Ø×ƒ', 'áíóúñÑªº¿®¬½¼¡«»', '░▒▓│┤ÁÂÀ©╣║╗╝¢¥┐',
  '└┴┬├─┼ãÃ╚╔╩╦╠═╬¤', 'ðÐÊËÈıÍÎÏ┘┌█▄¦Ì▀', 'ÓßÔÒõÕµþÞÚÛÙýÝ¯´', '­±‗¾¶§÷¸°¨·¹³²■ ',
];

function tableFromRows(rows) {
  const upper = [...rows.join('')];
  if (upper.length !== 128) throw new Error('code page table must have 128 entries');
  return Array.from({ length: 256 }, (_, i) => (i < 128 ? String.fromCharCode(i) : upper[i - 128]));
}

function tableFromDecoder(label) {
  const decoder = new TextDecoder(label);
  return Array.from({ length: 256 }, (_, i) => decoder.decode(Uint8Array.of(i)));
}

const tableCache = new Map();
export function codePageTable(name) {
  if (!tableCache.has(name)) {
    let table;
    if (name === 'cp437') table = tableFromRows(CP437);
    else if (name === 'cp850') table = tableFromRows(CP850);
    else if (name === 'cp858') {
      table = tableFromRows(CP850);
      table[0xd5] = '€';
    } else table = tableFromDecoder(name); // windows-1252, windows-1256, ibm866, ...
    tableCache.set(name, table);
  }
  return tableCache.get(name);
}

// ESC t n numbers used by Epson-compatible printers. Others keep the current table.
export const ESC_T_CODE_PAGES = {
  0: 'cp437',
  2: 'cp850',
  16: 'windows-1252',
  17: 'ibm866',
  19: 'cp858',
};

// ---------------------------------------------------------------- receipt model
function freshStyle() {
  return { bold: false, underline: false, reverse: false, width: 1, height: 1 };
}

export class EscPosPrinter {
  /**
   * @param {object} [options]
   * @param {string} [options.codePage] initial code page, e.g. 'cp437', 'cp858', 'windows-1256'
   * @param {(bytes: Uint8Array) => void} [options.reply] called with bytes a real printer sends back
   * @param {(receipt: Receipt) => void} [options.onReceipt] called after each paper cut
   */
  constructor(options = {}) {
    this.defaultCodePage = options.codePage ?? 'cp437';
    this.reply = options.reply ?? (() => {});
    this.onReceipt = options.onReceipt ?? (() => {});
    this.pending = new Uint8Array(0);
    this.reset();
    this.startReceipt();
  }

  reset() {
    this.style = freshStyle();
    this.align = 'left';
    this.codePage = this.defaultCodePage;
    this.symbolData = { qr: null, pdf417: null };
  }

  startReceipt() {
    this.receipt = { items: [], events: [], bytes: 0, unknown: [] };
    this.line = [];
  }

  // ---- output helpers
  pushText(char) {
    const last = this.line[this.line.length - 1];
    const s = this.style;
    if (
      last && last.bold === s.bold && last.underline === s.underline && last.reverse === s.reverse &&
      last.width === s.width && last.height === s.height
    ) last.text += char;
    else this.line.push({ text: char, ...s });
  }

  flushLine({ evenIfEmpty = true } = {}) {
    if (this.line.length || evenIfEmpty) {
      this.receipt.items.push({ type: 'line', align: this.align, segments: this.line });
    }
    this.line = [];
  }

  feed(lines) {
    const hadText = this.line.length > 0;
    this.flushLine({ evenIfEmpty: !hadText });
    for (let i = 1; i < lines; i++) this.flushLine();
  }

  block(item) {
    this.flushLine({ evenIfEmpty: false });
    this.receipt.items.push({ align: this.align, ...item });
  }

  event(name, detail) {
    this.receipt.events.push(detail ? `${name}: ${detail}` : name);
  }

  cut(kind) {
    this.flushLine({ evenIfEmpty: false });
    this.receipt.items.push({ type: 'cut', kind });
    this.event('cut', kind);
    this.finishReceipt();
  }

  /** Emit what has been printed so far (also used when the connection closes). */
  finishReceipt() {
    this.flushLine({ evenIfEmpty: false });
    const r = this.receipt;
    if (r.items.length || r.events.length) this.onReceipt(r);
    this.startReceipt();
  }

  // ---- streaming input
  /** Feed raw bytes as they arrive. Commands split across chunks are handled. */
  write(chunk) {
    const merged = new Uint8Array(this.pending.length + chunk.length);
    merged.set(this.pending);
    merged.set(chunk, this.pending.length);
    this.receipt.bytes += chunk.length;
    let pos = 0;
    while (pos < merged.length) {
      const start = pos;
      try {
        pos = this.step(merged, pos);
      } catch (err) {
        if (err === NEED_MORE) {
          this.pending = merged.slice(start);
          return;
        }
        throw err;
      }
    }
    this.pending = new Uint8Array(0);
  }

  /** The connection closed: whatever is buffered is the end of the job. */
  end() {
    if (this.pending.length) this.receipt.unknown.push(`incomplete command at end: ${hex(this.pending)}`);
    this.pending = new Uint8Array(0);
    this.finishReceipt();
  }

  // ---- the interpreter: consumes one command or character, returns the new position
  step(b, pos) {
    const need = (n) => {
      if (pos + n > b.length) throw NEED_MORE;
    };
    const byte = b[pos];

    if (byte === 0x0a) { this.flushLine(); return pos + 1; } // LF
    if (byte === 0x0d) return pos + 1; // CR
    if (byte === 0x0c) { this.flushLine({ evenIfEmpty: false }); return pos + 1; } // FF
    if (byte === 0x09) { // HT
      const len = this.line.reduce((n, s) => n + s.text.length, 0);
      for (let i = len % 8; i < 8; i++) this.pushText(' ');
      return pos + 1;
    }
    if (byte === 0x10) return this.dle(b, pos, need);
    if (byte === 0x1b) return this.esc(b, pos, need);
    if (byte === 0x1c) return this.fs(b, pos, need);
    if (byte === 0x1d) return this.gs(b, pos, need);
    if (byte < 0x20) return pos + 1; // other control bytes are ignored by printers

    this.pushText(codePageTable(this.codePage)[byte]);
    return pos + 1;
  }

  dle(b, pos, need) {
    need(2);
    const fn = b[pos + 1];
    if (fn === 0x04) { // DLE EOT n: real-time status
      need(3);
      const n = b[pos + 2];
      // 0x16 = online, drawer closed; 0x12 = no error / paper present
      this.reply(Uint8Array.of(n === 1 ? 0x16 : 0x12));
      this.event('status query', `DLE EOT ${n}`);
      return pos + 3;
    }
    if (fn === 0x14) { // DLE DC4 fn m t
      need(5);
      if (b[pos + 2] === 1) this.event('cash drawer', `pulse pin ${b[pos + 3]}`);
      return pos + 5;
    }
    if (fn === 0x05) { need(3); return pos + 3; } // DLE ENQ n
    return pos + 1; // a lone DLE byte
  }

  esc(b, pos, need) {
    need(2);
    const c = String.fromCharCode(b[pos + 1]);
    const arg = () => { need(3); return b[pos + 2]; };
    switch (c) {
      case '@': this.reset(); return pos + 2;
      case 'E': case 'G': this.style.bold = (arg() & 1) === 1; return pos + 3;
      case '-': this.style.underline = arg() % 48 !== 0; return pos + 3;
      case 'a': {
        const n = arg() % 48;
        this.flushLine({ evenIfEmpty: false });
        this.align = ['left', 'center', 'right'][n] ?? 'left';
        return pos + 3;
      }
      case '!': {
        const n = arg();
        this.style.bold = (n & 0x08) !== 0;
        this.style.height = n & 0x10 ? 2 : 1;
        this.style.width = n & 0x20 ? 2 : 1;
        this.style.underline = (n & 0x80) !== 0;
        return pos + 3;
      }
      case 'd': this.feed(arg()); return pos + 3;
      case 'J': this.feed(1); return pos + 3;
      case 't': {
        const n = arg();
        const cp = ESC_T_CODE_PAGES[n];
        if (cp) this.codePage = cp;
        else this.receipt.unknown.push(`code page ESC t ${n} not mapped, kept ${this.codePage}`);
        return pos + 3;
      }
      case 'p': need(5); this.event('cash drawer', `pin ${b[pos + 2] % 48}`); return pos + 5;
      case 'i': this.cut('full (ESC i)'); return pos + 2;
      case 'm': this.cut('partial (ESC m)'); return pos + 2;
      case '2': case '<': case 'L': case 'S': return pos + 2; // no arguments
      case '3': case 'M': case 'R': case 'V': case '{': case ' ': case 'r': case 'U':
      case 'e': case 'T': case '%': case 'K': case '=': case '?': // one argument
        need(3); return pos + 3;
      case '$': case '\\': case 'B': need(4); return pos + 4;
      case 'c': need(4); return pos + 4; // ESC c 3/4/5 n
      case 'W': need(10); return pos + 10;
      case 'D': { // ESC D n1 ... nk NUL
        let p = pos + 2;
        while (true) { need(p - pos + 1); if (b[p] === 0) return p + 1; p++; }
      }
      case '*': { // ESC * m nL nH d1...dk
        need(5);
        const m = b[pos + 2];
        const columns = b[pos + 3] + b[pos + 4] * 256;
        const len = columns * (m === 32 || m === 33 ? 3 : 1);
        need(5 + len);
        this.block({ type: 'image', description: `bit image ${columns} dots wide` });
        return pos + 5 + len;
      }
      case '&': { // ESC & y c1 c2 [x d1...d(y*x)] ... user-defined characters
        need(5);
        const y = b[pos + 2];
        const count = b[pos + 4] - b[pos + 3] + 1;
        let p = pos + 5;
        for (let i = 0; i < count; i++) {
          need(p - pos + 1);
          const x = b[p];
          p += 1 + y * x;
          need(p - pos);
        }
        return p;
      }
      default:
        this.receipt.unknown.push(`ESC ${describe(b[pos + 1])}`);
        return pos + 2;
    }
  }

  fs(b, pos, need) {
    need(2);
    const c = String.fromCharCode(b[pos + 1]);
    if (c === '&' || c === '.') return pos + 2;
    if (c === '!' || c === '-' || c === 'C' || c === 'W') { need(3); return pos + 3; }
    if (c === 'p' || c === 'S') {
      need(4);
      if (c === 'p') this.block({ type: 'image', description: `stored logo #${b[pos + 2]}` });
      return pos + 4;
    }
    if (c === '(') { // FS ( fn pL pH ...
      need(5);
      return pos + 5 + b[pos + 3] + b[pos + 4] * 256;
    }
    this.receipt.unknown.push(`FS ${describe(b[pos + 1])}`);
    return pos + 2;
  }

  gs(b, pos, need) {
    need(2);
    const c = String.fromCharCode(b[pos + 1]);
    const arg = () => { need(3); return b[pos + 2]; };
    switch (c) {
      case '!': {
        const n = arg();
        this.style.width = ((n >> 4) & 7) + 1;
        this.style.height = (n & 7) + 1;
        return pos + 3;
      }
      case 'B': this.style.reverse = (arg() & 1) === 1; return pos + 3;
      case 'V': {
        const m = arg();
        const withFeed = [65, 66, 97, 98, 103, 104].includes(m);
        if (withFeed) need(4);
        this.cut([0, 48, 65, 97].includes(m) ? 'full' : 'partial');
        return pos + (withFeed ? 4 : 3);
      }
      case 'r': this.reply(Uint8Array.of(0x00)); this.event('status query', `GS r ${arg()}`); return pos + 3;
      case 'I': {
        const n = arg();
        if (n >= 65 && n <= 69) this.reply(Uint8Array.of(0x5f, ...Buffer.from('VirtualPOS'), 0x00));
        else this.reply(Uint8Array.of(n === 2 ? 0x02 : n === 1 ? 0x20 : 0x00));
        return pos + 3;
      }
      case 'H': case 'h': case 'w': case 'f': case 'a': case 'b': case 'T': case 'E': case '/': case 'j':
        need(3); return pos + 3;
      case 'L': case 'W': case '$': case '\\': case 'P': case 'g': need(4); return pos + 4;
      case 'v': { // GS v 0 m xL xH yL yH d1...dk: raster image
        need(8);
        const widthBytes = b[pos + 4] + b[pos + 5] * 256;
        const height = b[pos + 6] + b[pos + 7] * 256;
        const len = widthBytes * height;
        need(8 + len);
        this.block({ type: 'image', description: `raster image ${widthBytes * 8}x${height} dots` });
        return pos + 8 + len;
      }
      case '*': { // GS * x y d1...d(x*y*8)
        need(4);
        const len = b[pos + 2] * b[pos + 3] * 8;
        need(4 + len);
        return pos + 4 + len;
      }
      case '(': { // GS ( fn pL pH data
        need(5);
        const fn = String.fromCharCode(b[pos + 2]);
        const len = b[pos + 3] + b[pos + 4] * 256;
        need(5 + len);
        if (fn === 'k') this.symbol(b.subarray(pos + 5, pos + 5 + len));
        else if (fn === 'L') this.graphics(b.subarray(pos + 5, pos + 5 + len));
        return pos + 5 + len;
      }
      case '8': { // GS 8 L p1 p2 p3 p4 data: large graphics
        need(7);
        const len = b[pos + 3] + b[pos + 4] * 256 + b[pos + 5] * 65536 + b[pos + 6] * 16777216;
        need(7 + len);
        this.graphics(b.subarray(pos + 7, pos + 7 + len));
        return pos + 7 + len;
      }
      case 'k': { // barcodes
        const m = arg();
        if (m <= 6) { // format A: data ends with NUL
          let p = pos + 3;
          while (true) { need(p - pos + 1); if (b[p] === 0) break; p++; }
          this.barcode(m, b.subarray(pos + 3, p));
          return p + 1;
        }
        need(4);
        const n = b[pos + 3];
        need(4 + n);
        this.barcode(m, b.subarray(pos + 4, pos + 4 + n));
        return pos + 4 + n;
      }
      default:
        this.receipt.unknown.push(`GS ${describe(b[pos + 1])}`);
        return pos + 2;
    }
  }

  symbol(params) { // GS ( k: cn fn [data]
    const [cn, fn] = params;
    const kind = cn === 49 ? 'qr' : cn === 48 ? 'pdf417' : null;
    if (!kind) return;
    if (fn === 80) this.symbolData[kind] = Buffer.from(params.subarray(3)).toString('utf8');
    if (fn === 81) this.block({ type: kind, data: this.symbolData[kind] ?? '' });
  }

  graphics(params) { // GS ( L / GS 8 L: m fn ...
    const fn = params[1];
    if (fn === 50 || fn === 69) this.block({ type: 'image', description: 'graphics' });
  }

  barcode(m, data) {
    const names = {
      0: 'UPC-A', 1: 'UPC-E', 2: 'EAN13', 3: 'EAN8', 4: 'CODE39', 5: 'ITF', 6: 'CODABAR',
      65: 'UPC-A', 66: 'UPC-E', 67: 'EAN13', 68: 'EAN8', 69: 'CODE39', 70: 'ITF', 71: 'CODABAR',
      72: 'CODE93', 73: 'CODE128',
    };
    let text = Buffer.from(data).toString('latin1');
    if (m === 73 && /^\{[ABC]/.test(text)) text = text.slice(2); // CODE128 code set prefix
    this.block({ type: 'barcode', symbology: names[m] ?? `type ${m}`, data: text });
  }
}

function describe(byte) {
  return byte >= 0x20 && byte < 0x7f ? `'${String.fromCharCode(byte)}'` : `0x${byte.toString(16)}`;
}

function hex(bytes) {
  return [...bytes.slice(0, 32)].map((x) => x.toString(16).padStart(2, '0')).join(' ');
}

// ---------------------------------------------------------------- rendering
const segWidth = (s) => [...s.text].length * s.width;

/** Plain-text rendering, `columns` wide (48 for 80 mm paper, 32 for 58 mm). */
export function renderText(receipt, columns = 48) {
  const out = [];
  const place = (text, align) => {
    const len = [...text].length;
    const pad = Math.max(0, columns - len);
    if (!len || align === 'left') return text;
    if (align === 'center') return ' '.repeat(Math.floor(pad / 2)) + text;
    return ' '.repeat(pad) + text;
  };
  for (const item of receipt.items) {
    if (item.type === 'line') {
      // Double-width characters take two columns: spread them so alignment stays honest.
      let text = item.segments
        .map((s) => (s.width > 1 ? [...s.text].join(' '.repeat(s.width - 1)) + ' '.repeat(s.width - 1) : s.text))
        .join('')
        .replace(/\s+$/, '');
      while ([...text].length > columns) {
        out.push([...text].slice(0, columns).join(''));
        text = [...text].slice(columns).join('');
      }
      out.push(place(text, item.align));
    } else if (item.type === 'cut') out.push('-'.repeat(columns - 6) + ' ✂ cut');
    else if (item.type === 'qr') out.push(place(`[QR: ${item.data}]`, item.align));
    else if (item.type === 'pdf417') out.push(place(`[PDF417: ${item.data}]`, item.align));
    else if (item.type === 'barcode') out.push(place(`[${item.symbology}: ${item.data}]`, item.align));
    else if (item.type === 'image') out.push(place(`[${item.description}]`, item.align));
  }
  return out.join('\n');
}

const escapeHtml = (s) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

/** An HTML fragment that looks like the paper receipt. */
export function renderHtml(receipt, columns = 48) {
  const rows = receipt.items.map((item) => {
    const align = `text-align:${item.align ?? 'left'}`;
    if (item.type === 'line') {
      if (!item.segments.length) return '<div class="l">&nbsp;</div>';
      const spans = item.segments.map((s) => {
        const css = [];
        if (s.bold) css.push('font-weight:700');
        if (s.underline) css.push('text-decoration:underline');
        if (s.reverse) css.push('background:#111;color:#fff');
        if (s.width > 1 || s.height > 1) {
          css.push(`display:inline-block;font-size:${s.height}em;line-height:1.1`);
          css.push(`transform:scaleX(${s.width / s.height});transform-origin:left`);
          css.push(`width:${(segWidth(s) / s.height).toFixed(2)}ch`);
        }
        return `<span style="${css.join(';')}">${escapeHtml(s.text)}</span>`;
      });
      return `<div class="l" style="${align}">${spans.join('')}</div>`;
    }
    if (item.type === 'cut') return `<div class="cut">✂ ${escapeHtml(item.kind)} cut</div>`;
    const label =
      item.type === 'barcode' ? `${item.symbology}: ${item.data}`
      : item.type === 'image' ? item.description
      : `${item.type.toUpperCase()}: ${item.data}`;
    return `<div class="l" style="${align}"><span class="sym">${escapeHtml(label)}</span></div>`;
  });
  const events = receipt.events.length
    ? `<div class="ev">${receipt.events.map(escapeHtml).join(' · ')}</div>` : '';
  return `<div class="paper" style="width:${columns}ch">${rows.join('')}</div>${events}`;
}

export const RECEIPT_CSS = `
.paper{font:14px/1.35 ui-monospace,Menlo,Consolas,monospace;background:#fffef8;color:#111;padding:14px 12px;
  box-shadow:0 1px 4px rgba(0,0,0,.25);white-space:pre;overflow:hidden;box-sizing:content-box}
.paper .l{min-height:1.35em}
.paper .cut{border-top:2px dashed #999;color:#999;font-size:11px;margin:8px 0 0;padding-top:2px;text-align:right}
.paper .sym{display:inline-block;border:1px solid #444;padding:2px 6px;font-size:12px}
.ev{font:12px system-ui,sans-serif;color:#666;margin:6px 0 0}`;
