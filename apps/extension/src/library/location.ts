// The library page's state in its address (`library.html#tag=swift&item=u_…`), so a reload or a restored tab shows the
// same thing.

import type { ItemId } from '@satchel/model';
import { PERIODS, type Period, type Selection } from './selection.ts';

export interface PageState {
  query: string;
  selection: Selection;
  open?: ItemId;
}

export function writeHash({ query, selection, open }: PageState): string {
  const params = new URLSearchParams();
  if (query.trim()) params.set('q', query.trim());
  for (const tag of selection.tags) params.append('tag', tag);
  if (selection.kind) params.set('kind', selection.kind);
  if (selection.site !== undefined) params.set('site', selection.site);
  if (selection.untagged) params.set('untagged', '1');
  if (selection.period) params.set('saved', selection.period);
  if (selection.period === 'custom') {
    if (selection.from) params.set('from', selection.from);
    if (selection.to) params.set('to', selection.to);
  }
  if (open) params.set('item', open);
  return params.toString();
}

export function readHash(hash: string): PageState {
  const params = new URLSearchParams(hash.replace(/^#/, ''));
  const selection: Selection = { tags: [...new Set(params.getAll('tag'))] };
  const kind = params.get('kind');
  if (kind === 'link' || kind === 'page') selection.kind = kind;
  const site = params.get('site');
  if (site !== null) selection.site = site;
  if (params.get('untagged') === '1') selection.untagged = true;
  const period = params.get('saved');
  if ((PERIODS as readonly (string | null)[]).includes(period)) selection.period = period as Period;
  for (const key of ['from', 'to'] as const) {
    const day = params.get(key);
    if (day && /^\d{4}-\d\d-\d\d$/.test(day)) selection[key] = day;
  }
  const open = params.get('item');
  return { query: params.get('q') ?? '', selection, ...(open && { open }) };
}
