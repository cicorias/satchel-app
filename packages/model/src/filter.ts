// Library filters (FR-7): which items a set of tags and facets matches, and what each further choice would leave.
// Every client runs these rules, iOS through JavaScriptCore (ADR-0020). Free-text search is each client's own (SQLite
// FTS5, MiniSearch): search first, then filter what it found, so the counts cover both.

import type { Item, ItemId, ItemKind } from './item.ts';

/** The fields a filter reads. An `Item` is one. */
export type FilterEntry = Pick<Item, 'id' | 'kind' | 'normalizedUrl' | 'tags' | 'createdAt'>;

/** When an item was first saved: `from` ≤ `createdAt` < `before`. ISO 8601; the client works out "this week". */
export interface SavedRange {
  from?: string;
  before?: string;
}

/** Everything set must match (AND). Leaving a field out matches everything. */
export interface LibraryFilter {
  tags?: string[];
  kind?: ItemKind;
  /** A `siteOf` value. */
  site?: string;
  untagged?: boolean;
  saved?: SavedRange;
}

export interface FacetCount {
  value: string;
  count: number;
}

export interface FilterResult {
  /** The matching items, in the order given. */
  ids: ItemId[];
  /** Tags on the matching items that aren't selected yet, most used first. Adding one never leaves nothing. */
  tags: FacetCount[];
  // The rest count the items left if that value were chosen, replacing the facet's current choice. A client disables
  // the choices that would leave nothing, which is also what keeps "untagged" and tags apart.
  kinds: Record<ItemKind, number>;
  /** Sites with at least one item left, most used first. */
  sites: FacetCount[];
  untagged: number;
  /** One count for each range in `ranges`, by the same key. */
  saved: Record<string, number>;
}

/** The site an item is filtered by: the host of its `normalizedUrl`, which never has `www.` (§7.2). */
export function siteOf(normalizedUrl: string): string {
  return /^https?:\/\/(\[[^\]]*\]|[^/:?#]*)/.exec(normalizedUrl)?.[1] ?? '';
}

const normalizeTag = (tag: string) => tag.trim().toLowerCase();

function inRange(createdAt: number, range: SavedRange | undefined): boolean {
  if (range?.from !== undefined && !(createdAt >= Date.parse(range.from))) return false;
  if (range?.before !== undefined && !(createdAt < Date.parse(range.before))) return false;
  return true;
}

function mostUsedFirst(counts: Map<string, number>): FacetCount[] {
  return [...counts]
    .map(([value, count]) => ({ value, count }))
    .sort((a, b) => b.count - a.count || (a.value < b.value ? -1 : 1));
}

const increment = (counts: Map<string, number>, value: string) => counts.set(value, (counts.get(value) ?? 0) + 1);

export function filterLibrary(
  items: readonly FilterEntry[],
  filter: LibraryFilter = {},
  ranges: Record<string, SavedRange> = {},
): FilterResult {
  const selected = new Set((filter.tags ?? []).map(normalizeTag).filter((tag) => tag !== ''));
  const ids: ItemId[] = [];
  const tagCounts = new Map<string, number>();
  const siteCounts = new Map<string, number>();
  const kinds: Record<ItemKind, number> = { link: 0, page: 0 };
  const saved: Record<string, number> = Object.fromEntries(Object.keys(ranges).map((key) => [key, 0]));
  let untagged = 0;

  for (const item of items) {
    const tags = new Set(item.tags.map(normalizeTag).filter((tag) => tag !== ''));
    if (![...selected].every((tag) => tags.has(tag))) continue;
    const createdAt = Date.parse(item.createdAt);
    const site = siteOf(item.normalizedUrl);
    const kindMatches = filter.kind === undefined || item.kind === filter.kind;
    const siteMatches = filter.site === undefined || site === filter.site;
    const untaggedMatches = !filter.untagged || tags.size === 0;
    const savedMatches = inRange(createdAt, filter.saved);

    if (siteMatches && untaggedMatches && savedMatches) kinds[item.kind] += 1;
    if (kindMatches && untaggedMatches && savedMatches) increment(siteCounts, site);
    if (kindMatches && siteMatches && savedMatches && tags.size === 0) untagged += 1;
    if (kindMatches && siteMatches && untaggedMatches) {
      for (const [key, range] of Object.entries(ranges)) {
        if (inRange(createdAt, range)) saved[key] = (saved[key] ?? 0) + 1;
      }
    }
    if (kindMatches && siteMatches && untaggedMatches && savedMatches) {
      ids.push(item.id);
      for (const tag of tags) if (!selected.has(tag)) increment(tagCounts, tag);
    }
  }

  return { ids, tags: mostUsedFirst(tagCounts), kinds, sites: mostUsedFirst(siteCounts), untagged, saved };
}
