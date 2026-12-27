// Composites the captures in apple/build/screenshots/ into the App Store frames, store/app-store/screenshot-*.png
// (iPhone) and mac-screenshot-*.png. Run by screenshots.sh, after StoreScreenshotTests and mac-captures.sh.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Resvg } from '@resvg/resvg-js';
import { FRAMES, IPHONE_WITH_MAC, iphoneWithMacFrame, MAC_FRAMES, macFrame, screenshotFrame } from './frames.mjs';

const root = join(import.meta.dirname, '../..');
const captures = process.env.CAPTURES ?? join(root, 'apple/build/screenshots');
const IPHONE_LIBRARY = '3-library';

let missing = 0;
/** Draws one screenshot from its captures (base64 PNGs), unless one of them is missing. */
function compose(name, width, needs, draw) {
  const sources = needs.map((capture) => join(captures, `${capture}.png`));
  const absent = sources.filter((source) => !existsSync(source));
  if (absent.length > 0) {
    console.error(`${name}: missing ${absent.join(', ')}`);
    missing += 1;
    return;
  }
  const out = new Resvg(draw(...sources.map((source) => readFileSync(source).toString('base64'))), {
    fitTo: { mode: 'width', value: width },
    font: { loadSystemFonts: true, defaultFontFamily: 'Helvetica Neue' },
  })
    .render()
    .asPng();
  const rel = `store/app-store/${name}.png`;
  writeFileSync(join(root, rel), out);
  console.log(`  ${rel}`);
}

FRAMES.forEach(({ headline, sub, capture }, i) => {
  compose(`screenshot-${i + 1}-1320x2868`, 1320, [capture], (phone) => screenshotFrame(headline, sub, phone));
});
compose(`screenshot-${FRAMES.length + 1}-1320x2868`, 1320, ['mac-library', IPHONE_LIBRARY], (mac, phone) =>
  iphoneWithMacFrame(IPHONE_WITH_MAC.headline, IPHONE_WITH_MAC.sub, mac, phone),
);
MAC_FRAMES.forEach(({ headline, sub, capture, phone: withPhone }, i) => {
  compose(`mac-screenshot-${i + 1}-2880x1800`, 2880, withPhone ? [capture, IPHONE_LIBRARY] : [capture], (mac, phone) =>
    macFrame(headline, sub, mac, phone),
  );
});
process.exit(missing ? 1 : 0);
