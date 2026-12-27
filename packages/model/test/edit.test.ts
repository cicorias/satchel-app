import { describe, expect, test } from 'vitest';
import { applyEdit, type Item, mergeItems } from '../src/index.ts';

const item: Item = {
  schemaVersion: 1,
  id: 'u_1',
  kind: 'link',
  url: 'https://example.com/a',
  canonicalUrl: 'https://example.com/a',
  normalizedUrl: 'https://example.com/a',
  title: 'A title',
  tags: ['swift', 'ios'],
  note: 'Read later',
  createdAt: '2026-10-01T10:00:00.000Z',
  updatedAt: '2026-10-01T10:00:00.000Z',
  metadataStatus: 'complete',
  source: { client: 'safari-macos', version: '2026.12.0' },
};
const now = '2026-10-02T10:00:00.000Z';

describe('applyEdit (FR-16)', () => {
  test('changes only what the edit names', () => {
    expect(applyEdit(item, { title: '  New\n title ' }, now)).toEqual({ ...item, title: 'New title', updatedAt: now });
    expect(applyEdit(item, { note: ' Done ' }, now)).toEqual({ ...item, note: 'Done', updatedAt: now });
  });

  test('tags are changes, so tags the editor never saw are kept', () => {
    const elsewhere = { ...item, tags: ['swift', 'ios', 'sync'] };
    expect(applyEdit(elsewhere, { addTags: [' CloudKit ', 'swift', ''], removeTags: ['IOS'] }, now).tags).toEqual([
      'swift',
      'sync',
      'cloudkit',
    ]);
  });

  test('an edit that changes nothing returns the same item', () => {
    expect(applyEdit(item, {}, now)).toBe(item);
    expect(applyEdit(item, { title: 'A title', note: 'Read later ', addTags: ['ios'], removeTags: ['x'] }, now)).toBe(
      item,
    );
    const { note: _, ...bare } = item;
    expect(applyEdit(bare, { note: ' ' }, now)).toBe(bare);
  });

  test('a cleared note stays cleared after a merge with the old copy', () => {
    const cleared = applyEdit(item, { note: '' }, now);
    expect(cleared.note).toBe('');
    expect(mergeItems(item, cleared).item.note).toBe('');
  });

  test('a blank title is refused', () => {
    expect(() => applyEdit(item, { title: ' ' }, now)).toThrow('blank');
  });
});
