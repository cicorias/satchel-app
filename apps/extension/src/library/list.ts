// The list of saves: newest first, or best match first when searching. Rows are added as the list scrolls, so a large
// library opens as fast as a small one.

import type { Item, ItemId } from '@satchel/model';
import { siteOf } from '@satchel/model';
import type { UnsentState } from '../platform/index.ts';
import { el } from './dom.ts';
import { type Selection, toggleTag } from './selection.ts';

const BATCH = 100;
/** A row has space for about this many tags; the detail pane shows them all. */
const ROW_TAGS = 4;

export const siteName = (item: Item) => item.siteName || siteOf(item.normalizedUrl) || item.url;

export const savedOn = (item: Item, locale: string) =>
  new Date(item.createdAt).toLocaleDateString(locale, { year: 'numeric', month: 'short', day: 'numeric' });

export const syncNote = (state: UnsentState | undefined) =>
  state === 'failed' ? 'Not synced yet' : state === 'pending' ? 'Waiting to sync' : undefined;

export class List {
  private items: Item[] = [];
  private shown = 0;
  private open: ItemId | undefined;
  private unsent: Record<ItemId, UnsentState> = {};
  private selection: Selection = { tags: [] };
  private readonly scrolled: IntersectionObserver;

  constructor(
    private readonly root: HTMLElement,
    private readonly locale: string,
    private readonly onOpen: (id: ItemId) => void,
    private readonly onSelect: (selection: Selection) => void,
  ) {
    this.scrolled = new IntersectionObserver((entries) => entries.some((entry) => entry.isIntersecting) && this.more());
    root.addEventListener('keydown', (event) => this.move(event));
  }

  /** `keepPlace` holds the scroll position though the list differs: something changed elsewhere, not the question. */
  render(
    items: Item[],
    unsent: Record<ItemId, UnsentState>,
    open: ItemId | undefined,
    selection: Selection,
    keepPlace: boolean,
  ): void {
    const focused = this.root.contains(document.activeElement)
      ? document.activeElement?.closest('li')?.dataset.id
      : undefined;
    // Keep as many rows as were showing when only an item changed.
    const sameList = items.length === this.items.length && items.every((item, i) => item.id === this.items[i]?.id);
    const stay = sameList || keepPlace;
    const count = stay ? Math.max(this.shown, BATCH) : BATCH;
    const { scrollTop } = this.root;
    Object.assign(this, { items, unsent, open, selection, shown: 0 });
    this.scrolled.disconnect();
    this.root.replaceChildren();
    this.more(count);
    this.root.scrollTop = stay ? scrollTop : 0;
    if (focused) this.row(focused)?.querySelector('button')?.focus({ preventScroll: true });
  }

  /** Marks the open item without rebuilding the rows. */
  setOpen(id: ItemId | undefined): void {
    this.open = id;
    for (const row of this.root.querySelectorAll('li')) this.mark(row);
  }

  private row(id: ItemId) {
    return this.root.querySelector<HTMLLIElement>(`li[data-id="${CSS.escape(id)}"]`);
  }

  private mark(row: HTMLLIElement): void {
    const button = row.querySelector('button');
    if (row.dataset.id === this.open) button?.setAttribute('aria-current', 'true');
    else button?.removeAttribute('aria-current');
  }

  private more(count = BATCH): void {
    const rows = this.items.slice(this.shown, this.shown + count).map((item) => this.build(item));
    this.shown += rows.length;
    this.root.append(...rows);
    this.scrolled.disconnect();
    const last = this.root.lastElementChild;
    if (last && this.shown < this.items.length) this.scrolled.observe(last);
  }

  private build(item: Item): HTMLLIElement {
    const note = syncNote(this.unsent[item.id]);
    const details = item.metadataStatus === 'pending' ? 'Details pending' : undefined;
    const row = el(
      'li',
      { data: { id: item.id, kind: item.kind } },
      el(
        'button',
        { type: 'button', className: 'open', onclick: () => this.onOpen(item.id) },
        el('span', { className: 'title' }, item.title),
        el(
          'span',
          { className: 'meta' },
          el('span', { className: 'site' }, siteName(item)),
          el('span', { className: 'date' }, savedOn(item, this.locale)),
        ),
      ),
      item.tags.length > 0 &&
        el(
          'div',
          { className: 'tags' },
          ...item.tags.slice(0, ROW_TAGS).map((tag) =>
            el(
              'button',
              {
                type: 'button',
                className: 'tag',
                title: `Filter by ${tag}`,
                aria: { pressed: String(this.selection.tags.includes(tag)) },
                onclick: () => this.onSelect(toggleTag(this.selection, tag)),
              },
              tag,
            ),
          ),
          item.tags.length > ROW_TAGS && el('span', { className: 'rest' }, `+${item.tags.length - ROW_TAGS}`),
        ),
      (note || details) && el('p', { className: 'sync' }, note ?? details),
    );
    this.mark(row);
    return row;
  }

  /** Up and Down open the previous and next save. */
  private move(event: KeyboardEvent): void {
    if (event.key !== 'ArrowDown' && event.key !== 'ArrowUp') return;
    event.preventDefault();
    const current = document.activeElement?.closest('li');
    if (event.key === 'ArrowDown' && current === this.root.lastElementChild) this.more();
    const next = event.key === 'ArrowDown' ? current?.nextElementSibling : current?.previousElementSibling;
    const button = next?.querySelector('button');
    if (!next || !button) return;
    button.focus({ preventScroll: true });
    next.scrollIntoView({ block: 'nearest' });
    this.onOpen((next as HTMLElement).dataset.id ?? '');
  }
}
