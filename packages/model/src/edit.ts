// Edits made in a library view (FR-16): title, tags, and note. Every client applies them with these rules, Safari's
// native side through JavaScriptCore (ADR-0020).

import type { Item } from './item.ts';

/**
 * What to change. A field left out stays as it is. Tags are changes rather than a whole list, so an edit made from an
 * out-of-date view never undoes tags that another device added.
 */
export interface ItemEdit {
  /** Not blank. */
  title?: string;
  /** Blank clears the note. */
  note?: string;
  addTags?: string[];
  removeTags?: string[];
}

const normalizeTag = (tag: string) => tag.trim().toLowerCase();

/** The item with `edit` applied, updated at `now` (ISO 8601). The same item if the edit changes nothing. */
export function applyEdit(item: Item, edit: ItemEdit, now: string): Item {
  const edited: Item = { ...item };

  if (edit.title !== undefined) {
    const title = edit.title.trim().replace(/\s+/g, ' ');
    if (title === '') throw new Error('a title cannot be blank');
    edited.title = title;
  }

  if (edit.note !== undefined) {
    const note = edit.note.trim();
    // An empty note is an explicit clear, which a merge respects; a missing one would let the old note back (§7.3).
    if (note !== '' || item.note !== undefined) edited.note = note;
  }

  if (edit.addTags || edit.removeTags) {
    const removed = new Set((edit.removeTags ?? []).map(normalizeTag));
    const kept = item.tags.filter((tag) => !removed.has(normalizeTag(tag)));
    const added = (edit.addTags ?? []).map(normalizeTag).filter((tag) => tag !== '');
    edited.tags = [...new Set([...kept, ...added])];
  }

  const changed =
    edited.title !== item.title ||
    edited.note !== item.note ||
    edited.tags.length !== item.tags.length ||
    edited.tags.some((tag, index) => tag !== item.tags[index]);
  if (!changed) return item;
  edited.updatedAt = now;
  return edited;
}
