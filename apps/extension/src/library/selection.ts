// What the library page is narrowed to, and what that leaves. The rules are filterLibrary's (packages/model), the same
// as the iPhone app's; this turns "this week" and picked days into its terms, as SatchelKit's LibrarySelection does.

import {
  type FilterResult,
  filterLibrary,
  type Item,
  type ItemId,
  type ItemKind,
  type LibraryFilter,
  type SavedRange,
} from '@satchel/model';

export const PERIODS = ['thisWeek', 'thisMonth', 'custom'] as const;
export type Period = (typeof PERIODS)[number];

export interface Selection {
  /** In the order they were picked. */
  tags: string[];
  kind?: ItemKind;
  site?: string;
  untagged?: boolean;
  period?: Period;
  /** Days as `YYYY-MM-DD` in local time, both included, for the `custom` period. */
  from?: string;
  to?: string;
}

export const isNarrowed = ({ tags, kind, site, untagged, period }: Selection) =>
  tags.length > 0 || kind !== undefined || site !== undefined || untagged === true || period !== undefined;

/** Adds the tag, or takes it out. An item can't have a tag and be untagged, so adding one drops that choice. */
export function toggleTag(selection: Selection, tag: string): Selection {
  if (selection.tags.includes(tag)) return { ...selection, tags: selection.tags.filter((other) => other !== tag) };
  const { untagged: _, ...rest } = selection;
  return { ...rest, tags: [...selection.tags, tag] };
}

/** Sets a facet, or clears it when it already has that value. */
export function toggleFacet<K extends 'kind' | 'site' | 'untagged' | 'period'>(
  selection: Selection,
  facet: K,
  value: NonNullable<Selection[K]>,
): Selection {
  const { [facet]: current, ...rest } = selection;
  return current === value ? (rest as Selection) : { ...selection, [facet]: value };
}

/** 1 (Monday) through 7 (Sunday), as `Intl.Locale` counts. */
function firstDayOfWeek(locale: string): number {
  type WeekInfo = { firstDay: number };
  const info = new Intl.Locale(locale) as Intl.Locale & { getWeekInfo?: () => WeekInfo; weekInfo?: WeekInfo };
  return (info.getWeekInfo?.() ?? info.weekInfo)?.firstDay ?? 7;
}

const startOfDay = (date: Date, days = 0) => new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);

/** `YYYY-MM-DD` in local time, for date inputs. */
export const dayString = (date: Date) =>
  [date.getFullYear(), String(date.getMonth() + 1).padStart(2, '0'), String(date.getDate()).padStart(2, '0')].join('-');

/** Local midnight at the start of a `YYYY-MM-DD` day. (`new Date('2026-10-01')` would be UTC midnight.) */
function parseDay(day: string | undefined): Date | undefined {
  const match = /^(\d{4})-(\d\d)-(\d\d)$/.exec(day ?? '');
  return match ? new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3])) : undefined;
}

export function rangeOf(period: Period, selection: Selection, now: Date, locale: string): SavedRange {
  const range = (from?: Date, before?: Date): SavedRange => ({
    ...(from && { from: from.toISOString() }),
    ...(before && { before: before.toISOString() }),
  });
  switch (period) {
    case 'thisWeek': {
      const daysIn = ((now.getDay() || 7) - firstDayOfWeek(locale) + 7) % 7;
      return range(startOfDay(now, -daysIn), startOfDay(now, 7 - daysIn));
    }
    case 'thisMonth':
      return range(new Date(now.getFullYear(), now.getMonth(), 1), new Date(now.getFullYear(), now.getMonth() + 1, 1));
    case 'custom': {
      const days = [parseDay(selection.from), parseDay(selection.to)];
      // The days can be picked in either order.
      if (days[0] && days[1] && days[0] > days[1]) days.reverse();
      return range(days[0], days[1] && startOfDay(days[1], 1));
    }
  }
}

export interface LibraryView {
  /** The items to list, in the order they were found. */
  items: Item[];
  /** How many items the text search alone finds. */
  found: number;
  facets: FilterResult;
}

/** `found` is the text search's result, best first, or undefined when there's no search. */
export function viewOf(
  library: readonly Item[],
  found: readonly ItemId[] | undefined,
  selection: Selection,
  now: Date,
  locale: string,
): LibraryView {
  const byId = new Map(library.map((item) => [item.id, item]));
  const searched = found ? found.flatMap((id) => byId.get(id) ?? []) : library;
  const { tags, kind, site, untagged, period } = selection;
  const filter: LibraryFilter = {
    tags,
    ...(kind && { kind }),
    ...(site !== undefined && { site }),
    ...(untagged && { untagged }),
    ...(period && { saved: rangeOf(period, selection, now, locale) }),
  };
  const ranges = Object.fromEntries(PERIODS.map((each) => [each, rangeOf(each, selection, now, locale)]));
  const facets = filterLibrary(searched, filter, ranges);
  return { items: facets.ids.flatMap((id) => byId.get(id) ?? []), found: searched.length, facets };
}
