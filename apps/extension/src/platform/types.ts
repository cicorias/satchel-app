// The browser-specific operations the popup needs (spec §9.1.3). Each browser implements them in this folder;
// nothing outside it (and the entry points) may call chrome.* or browser.*.

import type { CapturedItem } from '@satchel/capture';
import type { ClientId, Item, ItemEdit, ItemId, ItemKind } from '@satchel/model';

/** What to do when a page is saved over a saved page (FR-6). */
export type ExistingPage = 'ask' | 'replace' | 'keep';

export type SaveResult =
  | { status: 'saved'; item: Item; synced: boolean; syncError?: string }
  /** A page is already saved for this URL: ask "Replace saved copy?", then save again with `replace` or `keep`. */
  | { status: 'confirm-replace' }
  | { status: 'error'; message: string; code?: string };

/** A tag suggested for a page. `isNew`: no saved item has it yet. */
export interface TagSuggestion {
  tag: string;
  isNew: boolean;
}

/** What tags are suggested from. */
export type PageSummary = Pick<Item, 'url' | 'title' | 'description' | 'siteName'>;

/** Why an item isn't in iCloud yet: its change is waiting, or the last try failed. */
export type UnsentState = 'pending' | 'failed';

/** Every item, newest first, and the ones not synced yet. `page.images` is left empty. */
export interface LibrarySnapshot {
  items: Item[];
  unsent: Record<ItemId, UnsentState>;
  /** Names these contents. It changes whenever they do. */
  revision: string;
}

/** What the library page needs (spec §9.1.3). Each method throws an `Error` whose message is for the user. */
export interface LibraryAccess {
  /** The library, or undefined if it's still at the revision the page already has. */
  load(known?: string): Promise<LibrarySnapshot | undefined>;
  /** The items matching a text search over title, description, site, tags, and body, best first. */
  search(text: string): Promise<ItemId[]>;
  /** A page's Markdown, or undefined for a link or a page whose text isn't on this device. */
  body(id: ItemId): Promise<string | undefined>;
  edit(id: ItemId, edit: ItemEdit): Promise<{ item: Item; synced: boolean }>;
  delete(id: ItemId): Promise<void>;
}

export interface PlatformAdapter {
  /** The client ID saves from this browser carry. */
  readonly client: ClientId;
  /** Wakes the native side up before a save (Safari; ADR-0007 addendum). */
  warmUp(): Promise<void>;
  save(captured: CapturedItem, existingPage?: ExistingPage): Promise<SaveResult>;
  /** Known tags, most used first, for autocomplete. */
  tags(prefix?: string): Promise<string[]>;
  /** Tags that suit this page, best first (ADR-0021). */
  suggestTags(page: PageSummary): Promise<TagSuggestion[]>;
  /** Whether this URL is already saved. */
  status(url: string): Promise<{ saved: boolean; kind?: ItemKind }>;
  /** The library page's data, or null where the page isn't available (iPhone and iPad: the app is the library). */
  readonly library: LibraryAccess | null;
}
