// App Store screenshot frames. iPhone (6.9-inch, 1320×2868): a headline, a subline, and a rounded drop zone 1080 px
// wide; `render.mjs` draws them empty, and `screenshots.mjs` draws them around real simulator captures. Mac (2880×1800):
// the library page in a window. The last frame of each shows both, because one App Store listing covers both apps.
import { palette, svg } from '../../art/src/satchel.mjs';

export const FONT = "'Avenir Next', 'Helvetica Neue', Helvetica, Arial, sans-serif";

/** In order: the capture each frame holds is `apple/build/screenshots/<capture>.png` (StoreScreenshotTests). */
export const FRAMES = [
  { headline: 'Save any page in one tap', sub: 'From Safari or the share sheet', capture: '1-share' },
  { headline: 'Clean Markdown you own', sub: 'Readable anywhere, with frontmatter', capture: '2-page' },
  { headline: 'Your iCloud, your library', sub: 'No accounts, no servers, no tracking', capture: '3-library' },
];

/** The iPhone frame that shows the Mac, after FRAMES. */
export const IPHONE_WITH_MAC = { headline: 'On your Mac, too', sub: 'Your whole library, right in Safari' };

/** In order. The captures are `apple/build/screenshots/mac-<name>.png` (mac-captures.sh). */
export const MAC_FRAMES = [
  {
    headline: 'Your whole library, right in Safari',
    sub: 'Everything you saved, as clean Markdown',
    capture: 'mac-library',
  },
  { headline: 'Tag it, note it, rename it', sub: 'Filter by any mix of tags, sites, and dates', capture: 'mac-tags' },
  {
    headline: 'Find it by any word',
    sub: 'Search titles, tags, and the full text, in light or dark',
    capture: 'mac-search',
  },
  {
    headline: 'Save on iPhone, read on your Mac',
    sub: 'Synced through your own iCloud',
    capture: 'mac-library',
    phone: true,
  },
];

const W = 1320;
const H = 2868;
const ZONE = { x: 120, y: 520, w: 1080, h: 2348, r: 120 };

/** The frame; with `captureBase64` (a PNG), the capture fills the drop zone, clipped to its rounded corners. */
export function screenshotFrame(headline, sub, captureBase64) {
  const zone = captureBase64
    ? `<clipPath id="zone"><rect x="${ZONE.x}" y="${ZONE.y}" width="${ZONE.w}" height="${ZONE.h}" rx="${ZONE.r}"/></clipPath>
  <image href="data:image/png;base64,${captureBase64}" x="${ZONE.x}" y="${ZONE.y}" width="${ZONE.w}" height="${ZONE.h}"
    preserveAspectRatio="xMidYMin slice" clip-path="url(#zone)"/>
  <rect x="${ZONE.x}" y="${ZONE.y}" width="${ZONE.w}" height="${ZONE.h}" rx="${ZONE.r}" fill="none" stroke="${palette.leatherDark}" stroke-width="6"/>`
    : `<!-- Screenshot drop zone: composite a 6.9" capture scaled to 1080 wide here (mise run art:screenshots). -->
  <rect x="${ZONE.x}" y="${ZONE.y}" width="${ZONE.w}" height="${ZONE.h}" rx="${ZONE.r}" fill="${palette.ink}" opacity="0.55"/>
  <rect x="${ZONE.x}" y="${ZONE.y}" width="${ZONE.w}" height="${ZONE.h}" rx="${ZONE.r}" fill="none" stroke="${palette.leatherDark}" stroke-width="6" stroke-dasharray="28 20"/>`;
  return frame(W, H, { headline, sub, y: 300, size: 104, subSize: 52 }, zone);
}

/** The cedar background, the headline and subline, and what goes under them. */
function frame(w, h, { headline, sub, y, size, subSize }, content) {
  return svg(
    w,
    h,
    `
  <defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="${palette.cedarTop}"/><stop offset="1" stop-color="${palette.cedarBottom}"/>
  </linearGradient></defs>
  <rect width="${w}" height="${h}" fill="url(#f)"/>
  <text x="${w / 2}" y="${y}" text-anchor="middle" font-family="${FONT}" font-weight="700" font-size="${size}" fill="${palette.cream}">${headline}</text>
  <text x="${w / 2}" y="${y + 100}" text-anchor="middle" font-family="${FONT}" font-weight="500" font-size="${subSize}" fill="${palette.brass}">${sub}</text>
  ${content}`,
  );
}

/** The library page's captures are this size: 1240×740 points at 2x. */
export const MAC_CAPTURE = { width: 2480, height: 1480 };
const BAR = 76;

/** A plain Mac window around a library page capture, its top-left corner at x, y. */
function macWindow(captureBase64, x, y, scale = 1) {
  const { width, height } = MAC_CAPTURE;
  const lights = ['#ff5f57', '#febc2e', '#28c840'].map(
    (fill, i) => `<circle cx="${50 + i * 46}" cy="${BAR / 2}" r="14" fill="${fill}"/>`,
  );
  return `<g transform="translate(${x} ${y}) scale(${scale})">
    <clipPath id="window"><rect width="${width}" height="${height + BAR}" rx="32"/></clipPath>
    <g clip-path="url(#window)">
      <rect width="${width}" height="${BAR}" fill="#ebe7e2"/>
      ${lights.join('')}
      <image href="data:image/png;base64,${captureBase64}" y="${BAR}" width="${width}" height="${height}"/>
    </g>
    <rect width="${width}" height="${height + BAR}" rx="32" fill="none" stroke="${palette.leatherDark}" stroke-width="5"/>
  </g>`;
}

/** An iPhone capture with rounded corners, `width` wide. */
function phone(captureBase64, x, y, width) {
  const height = (width * H) / W;
  const shape = `x="${x}" y="${y}" width="${width}" height="${height}"`;
  const r = width / 9;
  return `<clipPath id="phone"><rect ${shape} rx="${r}"/></clipPath>
  <image href="data:image/png;base64,${captureBase64}" ${shape} clip-path="url(#phone)"/>
  <rect ${shape} rx="${r}" fill="none" stroke="${palette.ink}" stroke-width="16"/>
  <rect ${shape} rx="${r}" fill="none" stroke="${palette.leatherDark}" stroke-width="5"/>`;
}

/** A Mac App Store screenshot (2880×1800). With an iPhone capture, the phone stands in front of the window. */
export function macFrame(headline, sub, macBase64, phoneBase64) {
  const window = macWindow(macBase64, phoneBase64 ? 90 : 200, 340);
  const front = phoneBase64 ? phone(phoneBase64, 2130, 480, 580) : '';
  return frame(2880, 1800, { headline, sub, y: 165, size: 112, subSize: 56 }, window + front);
}

/** The iPhone screenshot (1320×2868) that shows the Mac behind the phone. */
export function iphoneWithMacFrame(headline, sub, macBase64, phoneBase64) {
  const content = macWindow(macBase64, 100, 560, 0.75) + phone(phoneBase64, 560, 1290, 660);
  return frame(W, H, { headline, sub, y: 300, size: 104, subSize: 52 }, content);
}
