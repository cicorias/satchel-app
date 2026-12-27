// Serves the built Safari extension's library page with a made-up library, for the Mac App Store screenshots
// (mac-captures.sh). The page is the one that ships: only Safari's native messages are answered here, in the page.
// Nothing is personal data, and the first six saves are the iPhone screenshots' (DemoLibrary in UITestSeed.swift).
//   node scripts/art/library-demo.mjs   prints the address, for a look in any browser
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';

const site = join(import.meta.dirname, '../../apps/extension/.output/safari-mv3');

const plainText = `Every few years a new notes app promises to organize your life. Every few years, its format becomes a museum piece. The notes that survive are the ones written as **plain text**: readable today, readable in twenty years, and readable in any editor you'll ever own.

## Formats outlive apps

A Markdown file is just characters. There is nothing to export, no database to migrate, and no company that has to stay in business.

> The best file format is the one you never have to think about again.

## Structure without ceremony

- **Headings** to outline an idea.
- **Lists** for steps and checklists.
- **Links** that still work when you move the file.
- **Code blocks** that keep their spacing.

## A small habit

Save what you read as plain text, tag it, and keep it somewhere you control.
`;

const syncEngines = `Two devices, one record, no network. Each of them changes the same save, and an hour later both come back online. Which one is right?

## Last writer wins, until it doesn't

The simplest rule keeps the newest copy and throws the other one away. It's easy to explain, and it quietly loses work: a tag added on the train disappears because a title was fixed at the desk.

## Send the change, not the copy

- **Tags** are added or removed one at a time, so two lists never fight.
- **Titles and notes** go field by field.
- **Everything else** stays as the server has it.

\`\`\`swift
let edit = ItemEdit(addTags: ["sync"], removeTags: ["later"])
\`\`\`

## Change tags keep it honest

Every record carries a tag that changes with each write. If yours is out of date, fetch the record again and apply the change to what's there now.
`;

/** [slug, title, site, description, tags, reading minutes (none for a link), note, body], newest first. */
const saves = [
  [
    'plain-text',
    'The Quiet Revolution of Plain Text',
    'Satchel Notes',
    'Why notes written in plain Markdown outlast every app they were written in.',
    ['writing', 'markdown'],
    3,
    'Good opening for the talk on file formats.',
    plainText,
  ],
  [
    'sourdough',
    'A Field Guide to Sourdough Starters',
    'Example Kitchen',
    'Feeding schedules, flour choices, and how to rescue a sluggish starter.',
    ['baking'],
    7,
  ],
  [
    'coast-path',
    'Three Days on the Coast Path',
    'Trail Notes',
    'Cliffs, tide tables, and the best bakery on the whole route.',
    ['travel', 'hiking'],
    9,
  ],
  [
    'sync-engines',
    'How Sync Engines Resolve Conflicts',
    'Example Engineering',
    "Change tags, merges, and why the last writer shouldn't always win.",
    ['engineering', 'swift'],
    12,
    'Compare with what we do for tags.',
    syncEngines,
  ],
  [
    'keyboards',
    'Choosing a Mechanical Keyboard',
    'Example Reviews',
    'Switches, layouts, and what actually matters for long writing sessions.',
    ['gear', 'writing'],
  ],
  [
    'reading-list',
    'Weekly Reading List: Slow Software',
    'Example Letters',
    'Seven essays on tools that respect your attention.',
    ['reading'],
  ],
  [
    'actors',
    'Actors, Explained With a Post Office',
    'Example Engineering',
    'One clerk, one window, and why the queue is the whole point.',
    ['swift', 'engineering'],
    8,
  ],
  [
    'rye',
    'Danish Rye in a Cold Kitchen',
    'Example Kitchen',
    'A dense loaf that likes to be left alone overnight.',
    ['baking'],
    6,
  ],
  [
    'footnotes',
    'In Defense of the Footnote',
    'Satchel Notes',
    'The oldest hyperlink still does its job.',
    ['writing', 'reading'],
    5,
  ],
  [
    'night-trains',
    'A Beginner’s Guide to Night Trains',
    'Trail Notes',
    'What to book, what to pack, and which side to sleep on.',
    ['travel'],
    11,
  ],
  [
    'sqlite',
    'Small Databases, Long Lives',
    'Example Engineering',
    'Why a single file on disk is often all the server you need.',
    ['engineering'],
    10,
  ],
  ['boots', 'Resoling Boots at Home', 'Example Reviews', 'Glue, patience, and a very sharp knife.', ['gear', 'hiking']],
];

const HOUR = 3_600_000;
const items = saves.map(([slug, title, siteName, description, tags, minutes, note], index) => {
  const url = `https://${siteName.toLowerCase().replaceAll(' ', '-')}.example/${slug}`;
  // The first few today, the rest over the last two weeks.
  const saved = new Date(Date.now() - (index < 3 ? index * 0.4 : index * index * 2.4) * HOUR).toISOString();
  return {
    schemaVersion: 1,
    id: `u_${slug}`,
    kind: minutes ? 'page' : 'link',
    url,
    canonicalUrl: url,
    normalizedUrl: url,
    title,
    siteName,
    description,
    tags,
    ...(note && { note }),
    createdAt: saved,
    updatedAt: saved,
    metadataStatus: 'complete',
    source: { client: 'safari-macos', version: '2026.12.0' },
    ...(minutes && {
      capturedAt: saved,
      page: { wordCount: minutes * 230, readingMinutes: minutes, engine: 'demo', images: [] },
    }),
  };
});
const bodies = Object.fromEntries(
  saves.map(([slug, title, , description, , minutes, , body]) => [
    `u_${slug}`,
    minutes && `# ${title}\n\n${body ?? `${description}\n`}`,
  ]),
);

/** Runs in the page: answers its native messages the way SatchelKit's ExtensionMessageHandler does. */
function answer(library, texts) {
  const replies = {
    library: ({ revision }) => (revision ? { revision } : { items: library, unsent: {}, revision: '1' }),
    search: ({ query }) => {
      const words = query.split(/\s+/).map((word) => new RegExp(`\\b${word}`, 'i'));
      const text = (item) => JSON.stringify([item.title, item.description, item.siteName, item.tags, texts[item.id]]);
      return {
        ids: library.filter((item) => words.every((word) => word.test(text(item)))).map(({ id }) => id),
      };
    },
    body: ({ id }) => ({ body: texts[id] }),
  };
  const sendNativeMessage = async (_, message) => ({ ok: true, ...replies[message.type]?.(message) });
  globalThis.browser = { runtime: { id: 'demo', sendNativeMessage } };
}
// "<" is escaped so that no text can end the script element.
const json = (value) => JSON.stringify(value).replaceAll('<', '\\u003c');
const script = `<script>(${answer})(${json(items)}, ${json(bodies)})</script>`;

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png' };
const server = createServer((request, response) => {
  const path = normalize(new URL(request.url, 'http://localhost').pathname);
  try {
    let file = readFileSync(join(site, path));
    if (path === '/library.html') file = file.toString().replace('<head>', () => `<head>${script}`);
    response.writeHead(200, { 'content-type': `${types[extname(path)] ?? 'application/octet-stream'}; charset=utf-8` });
    response.end(file);
  } catch {
    response.writeHead(404).end();
  }
});
server.listen(Number(process.env.PORT ?? 0), '127.0.0.1', () => {
  console.log(`http://127.0.0.1:${server.address().port}/library.html`);
});
