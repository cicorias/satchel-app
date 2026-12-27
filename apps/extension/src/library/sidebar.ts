// The filters (idea 2's chip bar and sheet, side by side with the list): facets, then tags, then sites. Each choice
// shows how many saves it would leave, and one that would leave none is disabled. Picking the current choice clears it.

import type { FacetCount } from '@satchel/model';
import { el } from './dom.ts';
import {
  isNarrowed,
  type LibraryView,
  PERIODS,
  type Period,
  type Selection,
  toggleFacet,
  toggleTag,
} from './selection.ts';

export const PERIOD_TITLES: Record<Period, string> = {
  thisWeek: 'This week',
  thisMonth: 'This month',
  custom: 'Between dates',
};

/** How many tags and sites show before "Show all". */
const TAG_LIMIT = 40;
const SITE_LIMIT = 8;

export class Sidebar {
  private readonly expanded = new Set<string>();

  constructor(
    private readonly root: HTMLElement,
    private readonly onSelect: (selection: Selection) => void,
  ) {}

  render(view: LibraryView, selection: Selection, today: string): void {
    // Rebuilding would drop the keyboard focus, so put it back on the same choice.
    const focused = this.root.contains(document.activeElement)
      ? (document.activeElement as HTMLElement).dataset.key
      : undefined;
    const { facets } = view;
    const choice = (key: string, title: string, count: number, isOn: boolean, next: () => Selection, keep = false) =>
      el(
        'button',
        {
          type: 'button',
          className: 'choice',
          disabled: count === 0 && !isOn && !keep,
          data: { key },
          aria: { pressed: String(isOn) },
          onclick: () => this.onSelect(next()),
        },
        el('span', { className: 'name' }, title),
        el('span', { className: 'number' }, count.toLocaleString()),
      );
    const counted = (values: FacetCount[], chosen: readonly string[]) => [
      // The chosen ones first, so they can be cleared even when nothing is left under them.
      ...chosen.map((value) => ({
        value,
        count: values.find((each) => each.value === value)?.count ?? view.items.length,
      })),
      ...values.filter(({ value }) => !chosen.includes(value)),
    ];

    const tags = counted(facets.tags, selection.tags).map(({ value, count }) =>
      choice(`tag:${value}`, value, count, selection.tags.includes(value), () => toggleTag(selection, value)),
    );
    const sites = counted(facets.sites, selection.site === undefined ? [] : [selection.site]).map(({ value, count }) =>
      choice(`site:${value}`, value, count, selection.site === value, () => toggleFacet(selection, 'site', value)),
    );
    const periods = PERIODS.map((period) =>
      choice(
        `saved:${period}`,
        PERIOD_TITLES[period],
        facets.saved[period] ?? 0,
        selection.period === period,
        () =>
          period === 'custom' && !selection.from && !selection.to
            ? { ...toggleFacet(selection, 'period', period), to: today }
            : toggleFacet(selection, 'period', period),
        // Other days can change the count, so picking dates stays possible.
        period === 'custom',
      ),
    );

    this.root.replaceChildren(
      el(
        'div',
        { className: 'group' },
        choice('all', 'All saves', view.found, !isNarrowed(selection), () => ({ tags: [] }), true),
        choice('kind:page', 'Pages', facets.kinds.page, selection.kind === 'page', () =>
          toggleFacet(selection, 'kind', 'page'),
        ),
        choice('kind:link', 'Links', facets.kinds.link, selection.kind === 'link', () =>
          toggleFacet(selection, 'kind', 'link'),
        ),
        choice('untagged', 'Untagged', facets.untagged, selection.untagged === true, () =>
          toggleFacet(selection, 'untagged', true),
        ),
      ),
      this.group('Tags', tags, Math.max(TAG_LIMIT, selection.tags.length)),
      this.group('Saved', [...periods, ...(selection.period === 'custom' ? [this.dates(selection)] : [])]),
      this.group('Sites', sites, SITE_LIMIT),
    );
    if (focused) this.root.querySelector<HTMLElement>(`[data-key="${CSS.escape(focused)}"]`)?.focus();
  }

  private group(title: string, choices: HTMLElement[], limit = Number.POSITIVE_INFINITY): HTMLElement | string {
    if (choices.length === 0) return '';
    const shown = this.expanded.has(title) ? choices : choices.slice(0, limit);
    const more = el(
      'button',
      {
        type: 'button',
        className: 'more',
        data: { key: `more:${title}` },
        onclick: () => {
          this.expanded.add(title);
          more.replaceWith(...choices.slice(limit));
          choices[limit]?.focus();
        },
      },
      `Show all ${choices.length}`,
    );
    return el('div', { className: 'group' }, el('h2', {}, title), ...shown, shown.length < choices.length && more);
  }

  private dates(selection: Selection): HTMLElement {
    const field = (key: 'from' | 'to', title: string) => {
      const input = el('input', { type: 'date', value: selection[key] ?? '', data: { key: `date:${key}` } });
      input.addEventListener('change', () => {
        const { [key]: _, ...rest } = selection;
        this.onSelect(input.value ? { ...rest, [key]: input.value } : rest);
      });
      return el('label', {}, title, input);
    };
    return el('div', { className: 'dates' }, field('from', 'From'), field('to', 'To'));
  }
}
