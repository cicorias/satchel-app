// The `.md` export (FR-7), named as the iPhone app names it (LibraryModel.fileName).

import { type Item, markdownFile } from '@satchel/model';

/** The title, kept to characters that are safe in a file name, at most 80 of them. */
export function fileName(item: Item): string {
  const name = Array.from(item.title.replace(/[^\p{L}\p{M}\p{N}\s\-_.,()]/gu, '').replace(/\s+/g, ' '))
    .slice(0, 80)
    .join('')
    .replace(/^[ .]+|[ .]+$/g, '');
  return `${name || item.id}.md`;
}

/** Downloads the item as a Markdown file. */
export function exportFile(item: Item, body: string | undefined): void {
  const url = URL.createObjectURL(new Blob([markdownFile(item, body)], { type: 'text/markdown;charset=utf-8' }));
  const link = Object.assign(document.createElement('a'), { href: url, download: fileName(item) });
  document.body.append(link);
  link.click();
  link.remove();
  // The download may still be reading the blob when click() returns.
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}
