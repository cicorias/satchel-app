// Image and link fix-ups around extraction (spec §4.4 steps 2 and 4). Both run on the cloned document or on
// elements it owns. A cloned document has no browsing context, so nothing here loads or runs.

import { isDangerousUrl } from './markdown/convert.ts';

const LAZY_SRC = ['data-src', 'data-lazy-src', 'data-original'];
const LAZY_SRCSET = ['data-srcset', 'data-lazy-srcset'];
const DATA_IMAGE_LIMIT = 8 * 1024;
/** Declared edges up to this many CSS pixels are icons, which can repeat on purpose (rating stars). */
const ICON_SIZE = 64;

/** Absolute http(s) URL, or the `data:` URL unchanged. Anything else is `undefined`. */
export function absolutize(value: string | null | undefined, base: string): string | undefined {
  const trimmed = value?.trim();
  if (!trimmed) return undefined;
  if (/^data:/i.test(trimmed)) return trimmed;
  try {
    const url = new URL(trimmed, base);
    return url.protocol === 'http:' || url.protocol === 'https:' ? url.href : undefined;
  } catch {
    return undefined;
  }
}

/** The base for relative URLs: `<base href>` resolved against the page URL. */
export function documentBase(doc: Document, pageUrl: string): string {
  const href = doc.querySelector('base[href]')?.getAttribute('href');
  return absolutize(href, pageUrl) ?? pageUrl;
}

interface Candidate {
  url: string;
  score: number;
}

/**
 * srcset candidates. Tokens are split on whitespace, not commas, because CDN URLs can contain commas; a
 * descriptor (or a trailing comma) ends a candidate. Width descriptors outrank density descriptors.
 */
function candidates(srcset: string | null): Candidate[] {
  if (!srcset) return [];
  const out: Candidate[] = [];
  let parts: string[] = [];
  const flush = (score: number) => {
    const url = parts.join(' ').replace(/^,\s*/, '').replace(/,$/, '');
    if (url) out.push({ url, score });
    parts = [];
  };
  for (const token of srcset.trim().split(/\s+/)) {
    const width = token.match(/^(\d+)w,?$/);
    const density = token.match(/^(\d+(?:\.\d+)?)x,?$/);
    if (width) flush(Number(width[1]));
    else if (density) flush(Number(density[1]) / 1000);
    else {
      parts.push(token);
      if (token.endsWith(',')) flush(0);
    }
  }
  flush(0);
  return out;
}

function largest(list: Candidate[]): string | undefined {
  let best: Candidate | undefined;
  for (const candidate of list) if (!best || candidate.score > best.score) best = candidate;
  return best?.url;
}

/** Parse the images out of a <noscript> (browsers with scripting on keep its content as text). */
function noscriptImages(doc: Document, noscript: Element): Element[] {
  const holder = doc.createElement('div');
  holder.innerHTML = noscript.children.length > 0 ? noscript.innerHTML : (noscript.textContent ?? '');
  return Array.from(holder.querySelectorAll('img'));
}

const isPlaceholder = (src: string | null) =>
  !src ||
  /^data:image\/(?:gif|svg\+xml)/i.test(src) ||
  /(?:placeholder|blank|spacer|lazy|pixel)\.(?:gif|png|svg)/i.test(src);

const IGNORED_TEXT = new Set(['SCRIPT', 'STYLE', 'TEMPLATE', 'NOSCRIPT']);
const SEPARATORS = new Set(['TD', 'TH', 'HR', 'VIDEO', 'AUDIO', 'IFRAME']);

/** Images in document order, split into runs wherever text, a table cell, or other media comes between them. */
function imageRuns(root: Element): Element[][] {
  const runs: Element[][] = [[]];
  const visit = (node: Node) => {
    if (IGNORED_TEXT.has(node.nodeName)) return;
    if (node.nodeName === 'IMG') runs.at(-1)?.push(node as Element);
    else if (SEPARATORS.has(node.nodeName) || (node.nodeType === 3 && node.textContent?.trim())) runs.push([]);
    for (const child of Array.from(node.childNodes)) visit(child);
  };
  visit(root);
  return runs.filter((run) => run.length > 1);
}

/** Every URL an image can load, without the parts that only pick a size (`?w=800`, WordPress's `-800x600`). */
function imageKeys(img: Element, base: string): Set<string> {
  const picture = img.parentNode?.nodeName === 'PICTURE' ? (img.parentNode as Element) : undefined;
  const keys = new Set<string>();
  for (const el of [img, ...Array.from(picture?.querySelectorAll('source') ?? [])]) {
    const urls = ['src', ...LAZY_SRC].map((attr) => el.getAttribute(attr));
    for (const attr of ['srcset', ...LAZY_SRCSET]) urls.push(...candidates(el.getAttribute(attr)).map((c) => c.url));
    for (const value of urls) {
      const absolute = absolutize(value, base);
      if (!absolute || absolute.startsWith('data:')) continue;
      const url = new URL(absolute);
      const isFile = /\.(?:avif|gif|jpe?g|png|svg|webp)$/i.test(url.pathname);
      keys.add(isFile ? url.origin + url.pathname.replace(/-\d+x\d+(?=\.\w+$)/, '') : url.href);
    }
  }
  return keys;
}

/**
 * Drop the <noscript> images that repeat the image next to them. Once a page's lazy loader has run, the live
 * image no longer looks like a placeholder, so both it and its fallback would be kept.
 */
function dropRepeatedFallbacks(root: Element, fallbacks: Set<Element>, base: string): void {
  for (const run of imageRuns(root)) {
    const paired = new Set<Element>();
    const drop = (fallback: Element, live: Element) => {
      paired.add(live);
      // A bare live image may still be the blurred preview, while the fallback is always the full image.
      const hasChoices = [...LAZY_SRC, 'srcset', ...LAZY_SRCSET].some((attr) => live.getAttribute(attr));
      if (!hasChoices && live.parentNode?.nodeName !== 'PICTURE') {
        for (const attr of ['src', 'srcset']) {
          const value = fallback.getAttribute(attr);
          if (value) live.setAttribute(attr, value);
        }
      }
      const alt = fallback.getAttribute('alt');
      if (alt && !live.getAttribute('alt')) live.setAttribute('alt', alt);
      run.splice(run.indexOf(fallback), 1);
      fallback.remove();
    };
    for (const img of run.filter((el) => fallbacks.has(el))) {
      const keys = imageKeys(img, base);
      const at = run.indexOf(img);
      const live = [run[at - 1], run[at + 1]].find(
        (el) => el && !fallbacks.has(el) && !paired.has(el) && [...imageKeys(el, base)].some((key) => keys.has(key)),
      );
      if (live) drop(img, live);
    }
    // The URLs can differ altogether (a resizing CDN), but a fallback right after a lazy image belongs to it.
    for (const img of run.filter((el) => fallbacks.has(el))) {
      const live = run[run.indexOf(img) - 1];
      if (!live || fallbacks.has(live) || paired.has(live)) continue;
      if ([...LAZY_SRC, ...LAZY_SRCSET].some((attr) => live.getAttribute(attr))) drop(img, live);
    }
  }
}

const isIcon = (img: Element) =>
  ['width', 'height'].some((attr) => img.hasAttribute(attr) && Number(img.getAttribute(attr)) <= ICON_SIZE);

/**
 * Collapse the same image twice in a row, which is how a page's separate phone and desktop copies look once its
 * CSS is gone. Defuddle keeps these as deliberate repeats. Icons and longer runs are left alone.
 */
function collapseRepeatedImages(container: Element): void {
  for (const run of imageRuns(container)) {
    for (let start = 0, end = 0; start < run.length; start = end) {
      const src = run[start]?.getAttribute('src');
      while (end < run.length && run[end]?.getAttribute('src') === src) end++;
      const [first, second] = run.slice(start, end);
      if (end - start !== 2 || !first || !second || isIcon(first) || isIcon(second)) continue;
      const captioned = (img: Element) => img.closest('figure')?.querySelector('figcaption') != null;
      const [keep, extra] = captioned(second) && !captioned(first) ? [second, first] : [first, second];
      const alt = extra.getAttribute('alt');
      if (alt && !keep.getAttribute('alt')) keep.setAttribute('alt', alt);
      // Take the wrappers that held only this image with it, so no empty link or figure is left behind.
      let target = extra;
      for (let parent = target.parentElement; parent && parent !== container; parent = target.parentElement) {
        if (parent.textContent?.trim() || parent.querySelectorAll('img, video, audio, iframe').length > 1) break;
        target = parent;
      }
      target.remove();
    }
  }
}

/** §4.4 step 2: lazy-load attributes, the largest srcset/<picture> candidate, <noscript> fallbacks, absolute src. */
export function preprocessImages(doc: Document, base: string): void {
  const fallbacks = new Set<Element>();
  for (const noscript of Array.from(doc.querySelectorAll('noscript'))) {
    const images = noscriptImages(doc, noscript);
    if (images.length === 0) continue;
    const previous = noscript.previousElementSibling;
    const placeholder = previous?.nodeName === 'IMG' ? previous : previous?.querySelector('img');
    const [first] = images;
    if (placeholder && first && images.length === 1 && isPlaceholder(placeholder.getAttribute('src'))) {
      for (const attr of ['src', 'srcset', 'alt']) {
        const value = first.getAttribute(attr);
        if (value && (attr !== 'alt' || !placeholder.getAttribute('alt'))) placeholder.setAttribute(attr, value);
      }
      for (const attr of LAZY_SRC) placeholder.removeAttribute(attr);
    } else {
      for (const img of images) {
        noscript.parentNode?.insertBefore(img, noscript);
        fallbacks.add(img);
      }
    }
    noscript.remove();
  }
  if (fallbacks.size > 0 && doc.body) dropRepeatedFallbacks(doc.body, fallbacks, base);

  for (const el of Array.from(doc.querySelectorAll('img, source'))) {
    for (const attr of LAZY_SRC) {
      const value = el.getAttribute(attr);
      if (value) el.setAttribute('src', value);
    }
    const lazySrcset = el.getAttribute('data-srcset');
    if (lazySrcset) el.setAttribute('srcset', lazySrcset);
  }

  for (const img of Array.from(doc.querySelectorAll('img'))) {
    const list = candidates(img.getAttribute('srcset'));
    const picture = img.parentNode?.nodeName === 'PICTURE' ? (img.parentNode as Element) : undefined;
    if (picture) {
      for (const source of Array.from(picture.querySelectorAll('source'))) {
        list.push(...candidates(source.getAttribute('srcset') ?? source.getAttribute('src')));
        source.remove();
      }
    }
    const best = largest(list);
    if (best) img.setAttribute('src', best);
    img.removeAttribute('srcset');
    img.removeAttribute('sizes');
    const src = absolutize(img.getAttribute('src'), base);
    if (src) img.setAttribute('src', src);
    else img.removeAttribute('src');
  }
}

/** §4.4 step 4, on extracted content HTML: absolute links, no tracking pixels, small `data:` images only, no
 * image twice in a row. */
export function postprocessContent(doc: Document, html: string, base: string, warnings: string[]): string {
  const container = doc.createElement('div');
  container.innerHTML = html;

  for (const a of Array.from(container.querySelectorAll('a[href]'))) {
    const href = a.getAttribute('href')?.trim() ?? '';
    if (/^(?:mailto|tel):/i.test(href)) continue;
    const absolute = isDangerousUrl(href) ? undefined : absolutize(href, base);
    if (absolute && !absolute.startsWith('data:')) a.setAttribute('href', absolute);
    else a.removeAttribute('href');
  }

  let droppedDataImages = 0;
  for (const img of Array.from(container.querySelectorAll('img'))) {
    const src = absolutize(img.getAttribute('src'), base);
    const width = Number(img.getAttribute('width'));
    const height = Number(img.getAttribute('height'));
    const isPixel = (img.hasAttribute('width') && width <= 2) || (img.hasAttribute('height') && height <= 2);
    if (!src || isPixel || isDangerousUrl(src)) {
      img.remove();
    } else if (src.startsWith('data:') && src.length > (DATA_IMAGE_LIMIT * 4) / 3 + 64) {
      img.remove();
      droppedDataImages++;
    } else {
      img.setAttribute('src', src);
    }
  }
  collapseRepeatedImages(container);
  if (droppedDataImages > 0) warnings.push('dropped-large-data-image');

  return container.innerHTML;
}
