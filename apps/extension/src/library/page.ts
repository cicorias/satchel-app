// The library page: loads the library, runs the search, and keeps the filters, the list, and the open save in step.
// Everything browser-specific is behind LibraryAccess, so tests run it with a fake one.

import type { Item, ItemEdit, ItemId } from '@satchel/model';
import type { LibraryAccess, UnsentState } from '../platform/index.ts';
import { Detail } from './detail.ts';
import { byId, el } from './dom.ts';
import { List } from './list.ts';
import { readHash, writeHash } from './location.ts';
import {
  dayString,
  isNarrowed,
  type LibraryView,
  type Selection,
  toggleFacet,
  toggleTag,
  viewOf,
} from './selection.ts';
import { PERIOD_TITLES, Sidebar } from './sidebar.ts';

const SEARCH_PAUSE = 150;
/** How often a page in view looks for changes from other devices and the popup. */
const REFRESH_EVERY = 10_000;

const saves = (count: number) => (count === 1 ? '1 save' : `${count.toLocaleString()} saves`);

const messageOf = (error: unknown) => (error instanceof Error ? error.message : String(error));

export class LibraryPage {
  private items: Item[] = [];
  private unsent: Record<ItemId, UnsentState> = {};
  private revision: string | undefined;
  private query = '';
  private selection: Selection = { tags: [] };
  /** What the text search found, or undefined without a search. */
  private found: ItemId[] | undefined;
  private view: LibraryView | undefined;
  private problem: string | undefined;

  private readonly sidebar: Sidebar;
  private readonly list: List;
  private readonly detail: Detail;
  private readonly search = byId<HTMLInputElement>('search');
  /** Counts searches, so a slow one can't replace a newer one's results. */
  private searches = 0;
  /** Edits run one after another, so replies can't arrive out of order. */
  private editing: Promise<unknown> = Promise.resolve();

  constructor(
    private readonly access: LibraryAccess | null,
    private readonly now: () => Date = () => new Date(),
    private readonly locale: string = navigator.language,
  ) {
    this.sidebar = new Sidebar(byId('filters'), (selection) => this.select(selection));
    this.list = new List(
      byId('list'),
      locale,
      (id) => this.open(id),
      (selection) => this.select(selection),
    );
    this.detail = new Detail(byId('detail'), locale, {
      edit: (id, edit) => this.edit(id, edit),
      delete: (item) => void this.confirmDelete(item),
      filterTag: (tag) => {
        if (!this.selection.tags.includes(tag)) this.select(toggleTag(this.selection, tag));
        this.close();
      },
      filterSite: (site) => {
        if (this.selection.site !== site) this.select(toggleFacet(this.selection, 'site', site));
        this.close();
      },
      close: () => this.close(true),
    });
  }

  async start(): Promise<void> {
    const state = readHash(location.hash);
    this.query = state.query;
    this.selection = state.selection;
    this.search.value = this.query;
    this.detail.showEmpty('');
    if (!this.access) {
      this.problem = 'The library isn’t available in this browser yet.';
      this.render();
      return;
    }
    this.listen();
    await this.reload();
    if (state.open && this.item(state.open)) this.open(state.open);
    else if (this.problem === undefined) this.detail.showEmpty(this.items.length > 0 ? 'Pick a save to read it.' : '');
  }

  private listen(): void {
    let timer: ReturnType<typeof setTimeout> | undefined;
    this.search.addEventListener('input', () => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        this.query = this.search.value;
        void this.runSearch();
      }, SEARCH_PAUSE);
    });
    document.addEventListener('keydown', (event) => {
      const typing = (event.target as Element).closest?.('input, textarea');
      if (event.key === '/' && !typing && !event.metaKey && !event.ctrlKey) {
        event.preventDefault();
        this.search.focus();
      } else if (event.key === 'Escape' && document.body.dataset.filters === 'open') {
        this.showFilters(false);
      }
    });
    // Where the filters slide over the list, a click beside them closes them.
    document.addEventListener('pointerdown', (event) => {
      const inside = (event.target as Element).closest('#sidebar, #show-filters');
      if (document.body.dataset.filters === 'open' && !inside) this.showFilters(false);
    });
    byId('show-filters').addEventListener('click', () => this.showFilters(document.body.dataset.filters !== 'open'));
    // Saves made elsewhere show up when the tab comes back; typing is kept when it goes away.
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') void this.refresh();
      else this.detail.flush();
    });
    setInterval(() => {
      if (document.visibilityState === 'visible') void this.refresh();
    }, REFRESH_EVERY);
    window.addEventListener('pagehide', () => this.detail.flush());
  }

  private item(id: ItemId): Item | undefined {
    return this.items.find((item) => item.id === id);
  }

  // MARK: Loading and searching

  private async reload(): Promise<void> {
    try {
      await this.load();
    } catch (error) {
      this.problem = messageOf(error);
      await this.runSearch();
    }
  }

  /** Shows what changed since the last load. If that fails, what's on screen stays, and the next try catches up. */
  private async refresh(): Promise<void> {
    await this.editing;
    await this.load(this.revision).catch(() => undefined);
  }

  private async load(known?: string): Promise<void> {
    const library = await this.access?.load(known);
    if (!library) return;
    this.items = library.items;
    this.unsent = library.unsent;
    this.revision = library.revision;
    this.problem = undefined;
    await this.runSearch(known !== undefined);
    const openId = this.detail.openId;
    if (openId === undefined || this.problem !== undefined) return;
    const open = this.item(openId);
    if (open) this.detail.update(open, this.unsent[openId], this.knownTags());
    else this.detail.showEmpty('This save was deleted on another device.');
  }

  private async runSearch(keepPlace = false): Promise<void> {
    const search = ++this.searches;
    const text = this.query.trim();
    let found: ItemId[] | undefined;
    if (text && this.access && this.problem === undefined) {
      try {
        found = await this.access.search(text);
      } catch (error) {
        if (search === this.searches) this.problem = messageOf(error);
      }
    }
    if (search !== this.searches) return;
    this.found = found;
    this.render(keepPlace);
  }

  private select(selection: Selection): void {
    this.selection = selection;
    this.render();
  }

  /** Every tag in the library, most used first, for autocomplete. */
  private knownTags(): string[] {
    const counts = new Map<string, number>();
    for (const item of this.items) for (const tag of item.tags) counts.set(tag, (counts.get(tag) ?? 0) + 1);
    return [...counts].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1)).map(([tag]) => tag);
  }

  // MARK: The open save

  private open(id: ItemId): void {
    const item = this.item(id);
    if (!item || !this.access) return;
    document.body.dataset.pane = 'detail';
    if (this.detail.openId === id) return;
    this.detail.open(item, this.unsent[id], this.knownTags());
    this.list.setOpen(id);
    this.remember();
    this.access.body(id).then(
      (body) => this.detail.showBody(id, body),
      (error) => this.detail.showProblem(messageOf(error)),
    );
  }

  /** Back to the list, where only one pane fits. The save stays open beside it where both do. */
  private close(focusRow = false): void {
    delete document.body.dataset.pane;
    if (focusRow) byId('list').querySelector<HTMLElement>('[aria-current]')?.focus();
  }

  private edit(id: ItemId, edit: ItemEdit): Promise<void> {
    const run = async () => {
      try {
        const saved = await this.access?.edit(id, edit);
        if (!saved) return;
        this.items = this.items.map((item) => (item.id === id ? saved.item : item));
        this.setUnsent(id, saved.synced ? undefined : 'pending');
        this.render();
        this.detail.update(saved.item, this.unsent[id], this.knownTags());
      } catch (error) {
        if (this.detail.openId === id) this.detail.showProblem(`That change wasn’t saved. ${messageOf(error)}`);
      }
    };
    const next = this.editing.then(run);
    this.editing = next;
    return next;
  }

  private setUnsent(id: ItemId, state: UnsentState | undefined): void {
    const { [id]: _, ...rest } = this.unsent;
    this.unsent = state ? { ...rest, [id]: state } : rest;
  }

  private async confirmDelete(item: Item): Promise<void> {
    const dialog = byId<HTMLDialogElement>('confirm-delete');
    byId('confirm-name').textContent = item.title;
    dialog.returnValue = '';
    dialog.showModal();
    await new Promise((resolve) => dialog.addEventListener('close', resolve, { once: true }));
    if (dialog.returnValue !== 'delete' || !this.access) return;
    this.detail.flush();
    try {
      await this.editing;
      await this.access.delete(item.id);
    } catch (error) {
      this.detail.showProblem(`This save wasn’t deleted. ${messageOf(error)}`);
      return;
    }
    // Open what takes its place in the list, to keep going through it.
    const shown = this.view?.items ?? [];
    const index = shown.findIndex(({ id }) => id === item.id);
    const next = index < 0 ? undefined : (shown[index + 1] ?? shown[index - 1]);
    this.items = this.items.filter(({ id }) => id !== item.id);
    this.setUnsent(item.id, undefined);
    this.detail.showEmpty('Pick a save to read it.');
    const oneWide = getComputedStyle(byId('results')).display === 'none';
    this.close();
    this.render();
    if (next && !oneWide) this.open(next.id);
  }

  // MARK: Showing

  private render(keepPlace = false): void {
    const view = viewOf(this.items, this.found, this.selection, this.now(), this.locale);
    this.view = view;
    const failed = this.problem !== undefined;
    this.sidebar.render(view, this.selection, dayString(this.now()));
    this.list.render(failed ? [] : view.items, this.unsent, this.detail.openId, this.selection, keepPlace);
    this.showActive();
    byId('count').textContent = failed || view.items.length === 0 ? '' : saves(view.items.length);
    const placeholder = byId('placeholder');
    placeholder.replaceChildren(...(failed || view.items.length === 0 ? this.explain(view) : []));
    placeholder.hidden = placeholder.childElementCount === 0;
    this.remember();
  }

  /** The filters in use, above the list, where the sidebar may be out of sight. */
  private showActive(): void {
    const { selection } = this;
    const chip = (label: string, next: () => Selection) =>
      el(
        'button',
        { type: 'button', aria: { label: `Remove filter ${label}` }, onclick: () => this.select(next()) },
        label,
      );
    const { kind, site, period } = selection;
    const chips = [
      kind && chip(kind === 'page' ? 'Pages' : 'Links', () => toggleFacet(selection, 'kind', kind)),
      period && chip(PERIOD_TITLES[period], () => toggleFacet(selection, 'period', period)),
      site !== undefined && chip(site, () => toggleFacet(selection, 'site', site)),
      selection.untagged && chip('Untagged', () => toggleFacet(selection, 'untagged', true)),
      ...selection.tags.map((tag) => chip(tag, () => toggleTag(selection, tag))),
    ].filter((node) => node instanceof HTMLElement);
    const active = byId('active');
    active.replaceChildren(...chips);
    active.hidden = chips.length === 0;
  }

  /** What to say, and what to do, when there are no rows. */
  private explain(view: LibraryView): HTMLElement[] {
    if (this.problem !== undefined) {
      const retry = el(
        'button',
        { type: 'button', className: 'button', onclick: () => void this.reload() },
        'Try again',
      );
      return [
        el('h2', {}, 'The library couldn’t be opened'),
        el('p', {}, this.problem),
        ...(this.access ? [retry] : []),
      ];
    }
    if (this.items.length === 0) {
      return [
        el('h2', {}, 'Nothing saved yet'),
        el('p', {}, 'Open a page and choose Satchel in the toolbar to save it here.'),
      ];
    }
    const text = this.query.trim();
    const narrowed = isNarrowed(this.selection);
    const clear = el(
      'button',
      { type: 'button', className: 'button', onclick: () => this.select({ tags: [] }) },
      `Show ${saves(view.found)} without filters`,
    );
    return [
      el('h2', {}, 'No matches'),
      el(
        'p',
        {},
        text
          ? `Nothing${narrowed ? ' with these filters' : ''} matches “${text}”.`
          : 'Nothing in your library matches these filters.',
      ),
      ...(narrowed && view.found > 0 ? [clear] : []),
    ];
  }

  private showFilters(open: boolean): void {
    if (open) document.body.dataset.filters = 'open';
    else delete document.body.dataset.filters;
    const button = byId('show-filters');
    button.setAttribute('aria-expanded', String(open));
    button.textContent = open ? 'Done' : 'Filters';
  }

  private remember(): void {
    const open = this.detail.openId;
    const hash = writeHash({ query: this.query, selection: this.selection, ...(open && { open }) });
    history.replaceState(null, '', hash ? `#${hash}` : location.pathname + location.search);
  }
}
