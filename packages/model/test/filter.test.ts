import { describe, expect, test } from 'vitest';
import { type FilterEntry, type FilterResult, filterLibrary, type LibraryFilter, siteOf } from '../src/index.ts';

const entry = (id: string, tags: string[], overrides: Partial<FilterEntry> = {}): FilterEntry => ({
  id: `u_${id}`,
  kind: 'page',
  normalizedUrl: `https://example.com/${id}`,
  tags,
  createdAt: '2026-10-10T10:00:00.000Z',
  ...overrides,
});

const library = [
  entry('sync', ['swift', 'ios', 'sync'], { createdAt: '2026-10-20T10:00:00.000Z' }),
  entry('lists', ['swift', 'ios'], { normalizedUrl: 'https://swift.example/lists' }),
  entry('actors', ['swift'], { kind: 'link', createdAt: '2026-09-30T23:59:59.999Z' }),
  entry('bread', ['baking'], { kind: 'link', normalizedUrl: 'https://kitchen.example/bread' }),
  entry('later', [], { kind: 'link', normalizedUrl: 'https://kitchen.example/later' }),
];
const october = { from: '2026-10-01T00:00:00.000Z', before: '2026-11-01T00:00:00.000Z' };
const ids = (filter: LibraryFilter) => filterLibrary(library, filter).ids;

describe('filterLibrary (FR-7)', () => {
  test('no filter keeps everything, in the order given', () => {
    expect(ids({})).toEqual(library.map(({ id }) => id));
  });

  test('tags are ANDed, whatever their case', () => {
    expect(ids({ tags: ['swift'] })).toEqual(['u_sync', 'u_lists', 'u_actors']);
    expect(ids({ tags: ['swift', ' IOS '] })).toEqual(['u_sync', 'u_lists']);
    expect(ids({ tags: ['swift', 'baking'] })).toEqual([]);
  });

  test('facets narrow the tags further', () => {
    expect(ids({ tags: ['swift'], kind: 'link' })).toEqual(['u_actors']);
    expect(ids({ tags: ['swift'], site: 'swift.example' })).toEqual(['u_lists']);
    expect(ids({ tags: ['swift'], saved: october })).toEqual(['u_sync', 'u_lists']);
    expect(ids({ untagged: true })).toEqual(['u_later']);
  });

  test('a range includes its start and excludes its end', () => {
    const at = [entry('a', [], { createdAt: october.from }), entry('b', [], { createdAt: october.before })];
    expect(filterLibrary(at, { saved: october }).ids).toEqual(['u_a']);
  });

  test('offers the other tags on the matches, most used first, then by name', () => {
    expect(filterLibrary(library).tags).toEqual([
      { value: 'swift', count: 3 },
      { value: 'ios', count: 2 },
      { value: 'baking', count: 1 },
      { value: 'sync', count: 1 },
    ]);
    expect(filterLibrary(library, { tags: ['swift'] }).tags).toEqual([
      { value: 'ios', count: 2 },
      { value: 'sync', count: 1 },
    ]);
  });

  test('a facet counts its other values as if they replaced the current one', () => {
    const result = filterLibrary(library, { kind: 'page', site: 'example.com' });
    expect(result.ids).toEqual(['u_sync']);
    expect(result.kinds).toEqual({ link: 1, page: 1 });
    expect(result.sites).toEqual([
      { value: 'example.com', count: 1 },
      { value: 'swift.example', count: 1 },
    ]);
  });

  test('tags leave nothing untagged, and untagged leaves no tags', () => {
    expect(filterLibrary(library, { tags: ['swift'] }).untagged).toBe(0);
    expect(filterLibrary(library, { untagged: true }).tags).toEqual([]);
  });

  test('every count is what choosing that value leaves', () => {
    const ranges = { october, before: { before: october.from } };
    const start: LibraryFilter[] = [{}, { tags: ['swift'] }, { kind: 'link' }, { untagged: true }, { saved: october }];
    for (const filter of start) {
      const result: FilterResult = filterLibrary(library, filter, ranges);
      const left = (patch: LibraryFilter) => ids({ ...filter, ...patch }).length;
      for (const { value, count } of result.tags) expect(left({ tags: [...(filter.tags ?? []), value] })).toBe(count);
      for (const { value, count } of result.sites) expect(left({ site: value })).toBe(count);
      expect(left({ kind: 'link' })).toBe(result.kinds.link);
      expect(left({ kind: 'page' })).toBe(result.kinds.page);
      expect(left({ untagged: true })).toBe(result.untagged);
      expect(left({ saved: ranges.october })).toBe(result.saved.october);
      expect(left({ saved: ranges.before })).toBe(result.saved.before);
    }
  });
});

test.each([
  ['https://example.com/a?b#!c', 'example.com'],
  ['http://localhost:8080/a', 'localhost'],
  ['https://[::1]:8080/a', '[::1]'],
  ['https://example.com', 'example.com'],
])('siteOf %s', (normalizedUrl, site) => {
  expect(siteOf(normalizedUrl)).toBe(site);
});
