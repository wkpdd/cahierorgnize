import { describe, expect, it } from 'vitest';
import { EscPosPrinter, renderText, renderHtml, codePageTable } from './escpos.mjs';
import { sampleReceipt } from './sample-receipt.mjs';

function print(bytes, { chunkSize = bytes.length } = {}) {
  const receipts = [];
  const replies = [];
  const printer = new EscPosPrinter({
    onReceipt: (r) => receipts.push(r),
    reply: (b) => replies.push(...b),
  });
  for (let i = 0; i < bytes.length; i += chunkSize) printer.write(bytes.subarray(i, i + chunkSize));
  printer.end();
  return { receipts, replies };
}

describe('virtual ESC/POS printer', () => {
  it('turns a receipt into text with alignment, accents, barcode, QR, drawer and cut', () => {
    const { receipts } = print(sampleReceipt());
    expect(receipts).toHaveLength(1);
    const [r] = receipts;
    const text = renderText(r, 48);
    expect(text).toContain('Réception des plis');
    expect(text).toContain('Câble électrique 2.5');
    expect(text).toContain('[CODE128: BC-000123]');
    expect(text).toContain('[QR: https://example.com/bc/123]');
    expect(text.split('\n').find((l) => l.includes('TOTAL'))).toMatch(/^ +TOTAL TTC : 7 700,00 DA$/);
    expect(r.events).toEqual(['cash drawer: pin 0', 'cut: partial']);
    expect(r.unknown).toEqual([]);

    const title = r.items.find((i) => i.type === 'line' && i.segments[0]?.text === 'SARL EXEMPLE');
    expect(title.align).toBe('center');
    expect(title.segments[0]).toMatchObject({ width: 2, height: 2 });
  });

  it('gives the same result when bytes arrive one at a time (USB / slow network)', () => {
    const whole = print(sampleReceipt()).receipts;
    const trickled = print(sampleReceipt(), { chunkSize: 1 }).receipts;
    expect(trickled.map((r) => renderText(r))).toEqual(whole.map((r) => renderText(r)));
  });

  it('answers status queries like a healthy printer', () => {
    const { replies } = print(Uint8Array.of(0x10, 0x04, 1, 0x10, 0x04, 4, 0x1d, 0x72, 1));
    expect(replies).toEqual([0x16, 0x12, 0x00]);
  });

  it('starts a new receipt after each cut', () => {
    const job = Uint8Array.from([...Buffer.from('one\n'), 0x1d, 0x56, 0, ...Buffer.from('two\n'), 0x1d, 0x56, 1]);
    const { receipts } = print(job);
    expect(receipts.map((r) => renderText(r).split('\n')[0])).toEqual(['one', 'two']);
  });

  it('skips raster images without printing their bytes as text', () => {
    const image = [0x1d, 0x76, 0x30, 0, 2, 0, 3, 0, ...new Array(6).fill(0x41)];
    const { receipts } = print(Uint8Array.from([...image, ...Buffer.from('after\n')]));
    expect(renderText(receipts[0])).toBe('[raster image 16x3 dots]\nafter');
  });

  it('has complete code page tables', () => {
    expect(codePageTable('cp437')[0x82]).toBe('é');
    expect(codePageTable('cp858')[0xd5]).toBe('€');
    expect(codePageTable('windows-1256')[0xc7]).toBe('ا');
  });

  it('renders HTML without letting printed text inject markup', () => {
    const { receipts } = print(Uint8Array.from(Buffer.from('<script>x</script>\n')));
    expect(renderHtml(receipts[0])).toContain('&lt;script&gt;');
  });
});
