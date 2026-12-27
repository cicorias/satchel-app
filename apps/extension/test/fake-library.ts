// An in-memory LibraryAccess with the shared edit rules, for the page's tests and prototypes.

import { applyEdit, type Item, type ItemEdit, type ItemId, normalizedUrlFor } from '@satchel/model';
import type { LibraryAccess, UnsentState } from '../src/platform/types.ts';

export function item(id: string, overrides: Partial<Item> = {}): Item {
  const url = overrides.url ?? `https://example.com/${id}`;
  return {
    schemaVersion: 1,
    id: `u_${id}`,
    kind: 'link',
    url,
    canonicalUrl: url,
    normalizedUrl: normalizedUrlFor(url),
    title: `Title of ${id}`,
    tags: [],
    createdAt: '2026-10-10T10:00:00.000Z',
    updatedAt: '2026-10-10T10:00:00.000Z',
    metadataStatus: 'complete',
    source: { client: 'safari-macos', version: '2026.12.0' },
    ...overrides,
  };
}

export class FakeLibrary implements LibraryAccess {
  /** Set to make every call fail with this message. */
  failure: string | undefined;
  unsent: Record<ItemId, UnsentState> = {};
  readonly edits: [ItemId, ItemEdit][] = [];

  constructor(
    public items: Item[],
    readonly bodies: Record<ItemId, string> = {},
  ) {}

  private async ready() {
    if (this.failure !== undefined) throw new Error(this.failure);
  }

  async load(known?: string) {
    await this.ready();
    const revision = JSON.stringify([this.items, this.unsent]);
    return revision === known ? undefined : { items: [...this.items], unsent: { ...this.unsent }, revision };
  }

  async search(text: string) {
    await this.ready();
    const words = text.toLowerCase().split(/\s+/);
    return this.items
      .filter((each) => {
        const all = [
          each.title,
          each.description,
          each.siteName,
          each.normalizedUrl,
          ...each.tags,
          this.bodies[each.id],
        ];
        const haystack = all.join(' ').toLowerCase();
        return words.every((word) => haystack.includes(word));
      })
      .map(({ id }) => id);
  }

  async body(id: ItemId) {
    await this.ready();
    return this.bodies[id];
  }

  async edit(id: ItemId, edit: ItemEdit) {
    await this.ready();
    const current = this.items.find((each) => each.id === id);
    if (!current) throw new Error('This save was deleted.');
    this.edits.push([id, edit]);
    const edited = applyEdit(current, edit, new Date().toISOString());
    this.items = this.items.map((each) => (each.id === id ? edited : each));
    return { item: edited, synced: true };
  }

  async delete(id: ItemId) {
    await this.ready();
    this.items = this.items.filter((each) => each.id !== id);
  }
}
