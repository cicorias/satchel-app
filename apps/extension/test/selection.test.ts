import { describe, expect, test } from 'vitest';
import { fileName } from '../src/library/file.ts';
import { readHash, writeHash } from '../src/library/location.ts';
import { rangeOf, type Selection, toggleFacet, toggleTag, viewOf } from '../src/library/selection.ts';
import { item } from './fake-library.ts';

const local = (year: number, month: number, day: number) => new Date(year, month - 1, day).toISOString();
// A Saturday.
const now = new Date(2026, 11, 26, 15, 30);

describe('date ranges', () => {
  test('weeks start on the locale’s first day', () => {
    expect(rangeOf('thisWeek', { tags: [] }, now, 'en-GB')).toEqual({
      from: local(2026, 12, 21),
      before: local(2026, 12, 28),
    });
    expect(rangeOf('thisWeek', { tags: [] }, now, 'en-US')).toEqual({
      from: local(2026, 12, 20),
      before: local(2026, 12, 27),
    });
  });

  test('a month runs into the next year', () => {
    expect(rangeOf('thisMonth', { tags: [] }, now, 'en-US')).toEqual({
      from: local(2026, 12, 1),
      before: local(2027, 1, 1),
    });
  });

  test('picked days are both included, in either order, and either can be missing', () => {
    const range = { from: local(2026, 10, 1), before: local(2026, 10, 4) };
    expect(rangeOf('custom', { tags: [], from: '2026-10-01', to: '2026-10-03' }, now, 'en-US')).toEqual(range);
    expect(rangeOf('custom', { tags: [], from: '2026-10-03', to: '2026-10-01' }, now, 'en-US')).toEqual(range);
    expect(rangeOf('custom', { tags: [], to: '2026-10-03' }, now, 'en-US')).toEqual({ before: range.before });
    expect(rangeOf('custom', { tags: [] }, now, 'en-US')).toEqual({});
  });
});

describe('selection', () => {
  test('a tag replaces “untagged”, and picking it again removes it', () => {
    const picked = toggleTag({ tags: ['ios'], untagged: true }, 'swift');
    expect(picked).toEqual({ tags: ['ios', 'swift'] });
    expect(toggleTag(picked, 'ios')).toEqual({ tags: ['swift'] });
  });

  test('a facet’s current value clears it, and another replaces it', () => {
    expect(toggleFacet({ tags: [], kind: 'page' }, 'kind', 'page')).toEqual({ tags: [] });
    expect(toggleFacet({ tags: [], kind: 'page' }, 'kind', 'link')).toEqual({ tags: [], kind: 'link' });
  });

  test('the view keeps the search’s order and skips items it doesn’t have', () => {
    const library = [item('a', { tags: ['x'] }), item('b'), item('c', { tags: ['x'] })];
    const view = viewOf(library, ['u_c', 'u_gone', 'u_b', 'u_a'], { tags: ['x'] }, now, 'en-US');
    expect(view.items.map(({ id }) => id)).toEqual(['u_c', 'u_a']);
    expect(view.found).toBe(3);
  });
});

describe('address', () => {
  test('round-trips every choice', () => {
    const selection: Selection = {
      tags: ['c++', 'a&b'],
      kind: 'page',
      site: 'example.com',
      period: 'custom',
      from: '2026-10-01',
      to: '2026-10-03',
    };
    const state = { query: 'sync engine', selection, open: 'u_1' };
    expect(readHash(`#${writeHash(state)}`)).toEqual(state);
    expect(writeHash({ query: ' ', selection: { tags: [] } })).toBe('');
  });

  test('ignores what it doesn’t understand', () => {
    expect(readHash('#kind=video&saved=never&from=x&tag=a&tag=a')).toEqual({ query: '', selection: { tags: ['a'] } });
  });
});

test('export file names keep letters from any script and drop the rest', () => {
  expect(fileName(item('a', { title: 'CI/CD: “Größe” 日本語?  v1.0.' }))).toBe('CICD Größe 日本語 v1.0.md');
  expect(fileName(item('a', { title: '???' }))).toBe('u_a.md');
});
