// @vitest-environment jsdom
// The library page in a DOM, over an in-memory library.

import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import html from '../src/entrypoints/library/index.html?raw';
import { LibraryPage } from '../src/library/page.ts';
import { FakeLibrary, item } from './fake-library.ts';

const now = () => new Date(2026, 9, 12);

let library: FakeLibrary;

const $ = <T extends HTMLElement>(selector: string) => {
  const node = document.querySelector<T>(selector);
  if (!node) throw new Error(`nothing matches ${selector}`);
  return node;
};
const titles = () => [...document.querySelectorAll('#list .title')].map((node) => node.textContent);
const settle = () => vi.advanceTimersByTimeAsync(1000);
const openRow = async (id: string) => {
  $(`li[data-id="u_${id}"] .open`).click();
  await settle();
};
const type = async (field: HTMLInputElement | HTMLTextAreaElement, text: string) => {
  field.focus();
  field.value = text;
  field.dispatchEvent(new Event('input', { bubbles: true }));
  await settle();
};
const start = async () => {
  await new LibraryPage(library, now, 'en-US').start();
  await settle();
};

beforeEach(() => {
  vi.useFakeTimers();
  vi.stubGlobal(
    'IntersectionObserver',
    class {
      observe() {}
      disconnect() {}
    },
  );
  document.body.innerHTML = /<body>([\s\S]*)<script/.exec(html)?.[1] ?? '';
  for (const key of Object.keys(document.body.dataset)) delete document.body.dataset[key];
  history.replaceState(null, '', '/library.html');
  library = new FakeLibrary(
    [
      item('sync', { kind: 'page', title: 'How sync works', tags: ['swift', 'ios'], note: 'Read twice' }),
      item('lists', { kind: 'page', title: 'Lists', tags: ['swift'] }),
      item('bread', { title: 'Bread', tags: ['baking'], description: 'Flour and time.' }),
      item('later', { title: 'Later' }),
    ],
    {
      u_sync:
        '# How sync works\n\nTokens and zones.\n\n![A diagram](https://example.com/d.png)\n\n<script>evil()</script>\n',
      u_lists: '# Lists\n\nRows.\n',
    },
  );
});

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

test('lists every save, and tags narrow it', async () => {
  await start();
  expect(titles()).toEqual(['How sync works', 'Lists', 'Bread', 'Later']);
  $('[data-key="tag:swift"]').click();
  expect(titles()).toEqual(['How sync works', 'Lists']);
  $('[data-key="tag:ios"]').click();
  expect(titles()).toEqual(['How sync works']);
  expect($('#count').textContent).toBe('1 save');
  expect($<HTMLButtonElement>('[data-key="kind:link"]').disabled).toBe(true);
  expect(location.hash).toBe('#tag=swift&tag=ios');
  $('[data-key="all"]').click();
  expect(titles()).toHaveLength(4);
});

test('a search combines with the filters and offers a way out when nothing is left', async () => {
  await start();
  $('[data-key="tag:baking"]').click();
  await type($('#search'), 'tokens');
  expect(titles()).toEqual([]);
  expect($('#placeholder').textContent).toContain('Nothing with these filters matches “tokens”.');
  $('#placeholder button').click();
  expect(titles()).toEqual(['How sync works']);
});

test('an older, slower search can’t replace a newer one', async () => {
  await start();
  const search = library.search.bind(library);
  let finishFirst = () => {};
  vi.spyOn(library, 'search').mockImplementationOnce(async (text) => {
    await new Promise<void>((resolve) => {
      finishFirst = resolve;
    });
    return search(text);
  });
  await type($('#search'), 'bread');
  await type($('#search'), 'lists');
  finishFirst();
  await settle();
  expect(titles()).toEqual(['Lists']);
});

test('opens a page: sanitized text, no remote images until asked', async () => {
  await start();
  await openRow('sync');
  const shadow = () => $('.reader .page').shadowRoot as ShadowRoot;
  expect($<HTMLTextAreaElement>('.edit-title').value).toBe('How sync works');
  expect(shadow().textContent).toContain('Tokens and zones.');
  expect(shadow().querySelector('h1, script, img')).toBeNull();
  $('.images button').click();
  expect(shadow().querySelector('img')?.getAttribute('src')).toBe('https://example.com/d.png');
  expect($('li[data-id="u_sync"] .open').getAttribute('aria-current')).toBe('true');
});

test('tags are saved as changes and show everywhere', async () => {
  await start();
  await openRow('bread');
  const input = $<HTMLInputElement>('.edit-tags input');
  input.focus();
  input.value = ' Sourdough ';
  input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  await settle();
  $('.chip [aria-label="Remove tag baking"]').click();
  await settle();
  expect(library.edits).toEqual([
    ['u_bread', { addTags: ['sourdough'] }],
    ['u_bread', { removeTags: ['baking'] }],
  ]);
  expect($('[data-key="tag:sourdough"]').textContent).toBe('sourdough1');
  expect(document.querySelector('[data-key="tag:baking"]')).toBeNull();
});

test('the title and note save when typing pauses, and a blank title comes back', async () => {
  await start();
  await openRow('sync');
  await type($('.edit-title'), 'Sync, explained');
  expect(titles()[0]).toBe('Sync, explained');
  await type($('.edit-note'), '');
  await type($('.edit-title'), '  ');
  $('.edit-title').blur();
  expect($<HTMLTextAreaElement>('.edit-title').value).toBe('Sync, explained');
  expect(library.edits).toEqual([
    ['u_sync', { title: 'Sync, explained' }],
    ['u_sync', { note: '' }],
  ]);
});

test('unsaved typing is saved when another save opens', async () => {
  await start();
  await openRow('later');
  const note = $<HTMLTextAreaElement>('.edit-note');
  note.value = 'Half a thought';
  note.dispatchEvent(new Event('input'));
  await openRow('bread');
  expect(library.edits).toEqual([['u_later', { note: 'Half a thought' }]]);
  expect($<HTMLTextAreaElement>('.edit-note').value).toBe('');
});

test('a failed edit says so', async () => {
  await start();
  await openRow('bread');
  library.failure = 'The library is locked.';
  await type($('.edit-note'), 'x');
  expect($('.status').textContent).toBe('That change wasn’t saved. The library is locked.');
});

test('delete asks first, then opens the next save', async () => {
  const dialog = $<HTMLDialogElement>('#confirm-delete');
  dialog.showModal = () => {};
  const answer = async (value: string) => {
    $('.toolbar .delete').click();
    dialog.returnValue = value;
    dialog.dispatchEvent(new Event('close'));
    await settle();
  };
  await start();
  await openRow('lists');
  await answer('cancel');
  expect(titles()).toHaveLength(4);
  await answer('delete');
  expect(titles()).toEqual(['How sync works', 'Bread', 'Later']);
  expect($<HTMLTextAreaElement>('.edit-title').value).toBe('Bread');
});

test('coming back to the tab shows what changed elsewhere, but keeps unsaved typing', async () => {
  await start();
  await openRow('later');
  const note = $<HTMLTextAreaElement>('.edit-note');
  note.focus();
  note.value = 'typing';
  library.items = [
    item('new', { title: 'New' }),
    ...library.items.map((each) => (each.id === 'u_later' ? { ...each, title: 'Renamed', note: 'elsewhere' } : each)),
  ];
  document.dispatchEvent(new Event('visibilitychange'));
  await vi.advanceTimersByTimeAsync(10);
  expect(titles()[0]).toBe('New');
  expect($<HTMLTextAreaElement>('.edit-title').value).toBe('Renamed');
  expect(note.value).toBe('typing');
});

test('a page left open picks up changes by itself, and a failed look keeps the list', async () => {
  await start();
  library.failure = 'Busy';
  await vi.advanceTimersByTimeAsync(10_000);
  expect(titles()).toHaveLength(4);
  library.failure = undefined;
  library.items = [item('new', { title: 'New' }), ...library.items];
  const load = vi.spyOn(library, 'load');
  await vi.advanceTimersByTimeAsync(10_000);
  expect(titles()[0]).toBe('New');
  await vi.advanceTimersByTimeAsync(10_000);
  expect(await load.mock.results[1]?.value).toBeUndefined();
});

test('says why the library can’t be shown', async () => {
  library.failure = 'Satchel’s library couldn’t be opened.';
  await start();
  expect($('#placeholder').textContent).toContain('Satchel’s library couldn’t be opened.');
  library.failure = undefined;
  $('#placeholder button').click();
  await settle();
  expect(titles()).toHaveLength(4);
  await new LibraryPage(null).start();
  expect($('#placeholder').textContent).toContain('isn’t available in this browser yet');
});

test('a reload keeps the filters, the search, and the open save', async () => {
  history.replaceState(null, '', '/library.html#q=rows&tag=swift&item=u_lists');
  await start();
  expect(titles()).toEqual(['Lists']);
  expect($<HTMLInputElement>('#search').value).toBe('rows');
  expect($<HTMLTextAreaElement>('.edit-title').value).toBe('Lists');
});
