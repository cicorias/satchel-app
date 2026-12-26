// One save: its title, tags, and note to edit, what can be done with it, and the saved page (FR-7, FR-16).
//
// Edits save by themselves: a tag at once, the title and note when typing pauses or the field loses focus.

import { type Item, type ItemEdit, type ItemId, markdownFile, siteOf } from '@satchel/model';
import { render } from '@satchel/render';
import type { UnsentState } from '../platform/index.ts';
import { el } from './dom.ts';
import { exportFile } from './file.ts';
import { savedOn, siteName, syncNote } from './list.ts';
import readerStyles from './reader.css?inline';

const TYPING_PAUSE = 800;
/** Tags are separated by commas or periods, as in the popup. */
const TAG_SEPARATOR = /[,.]/;

export interface DetailActions {
  edit(id: ItemId, edit: ItemEdit): Promise<void>;
  delete(item: Item): void;
  filterTag(tag: string): void;
  filterSite(site: string): void;
  close(): void;
}

export class Detail {
  private item: Item | undefined;
  private body: string | undefined;
  private knownTags: string[] = [];
  /** Saves the title and note now if they have unsaved typing. */
  private flushFields: () => void = () => {};
  /** Bring the fields up to date with an item that changed elsewhere. */
  private refreshFields: (item: Item) => void = () => {};
  private readonly tags = el('div', { className: 'edit-tags' });
  private readonly status = el('p', { className: 'status', role: 'status' });

  constructor(
    private readonly root: HTMLElement,
    private readonly locale: string,
    private readonly actions: DetailActions,
  ) {}

  get openId(): ItemId | undefined {
    return this.item?.id;
  }

  /** Saves any unsaved typing: before another item opens, and when the page is hidden. */
  flush(): void {
    this.flushFields();
  }

  showEmpty(text: string): void {
    this.flush();
    this.item = undefined;
    this.root.replaceChildren(el('p', { className: 'empty' }, text));
  }

  /** Opens an item. `body` arrives later, through `showBody`. */
  open(item: Item, state: UnsentState | undefined, knownTags: string[]): void {
    this.flush();
    this.item = item;
    this.body = undefined;
    this.knownTags = knownTags;
    this.root.scrollTop = 0;
    const { title, note } = this.fields(item);
    this.root.replaceChildren(
      this.toolbar(item),
      el(
        'article',
        {},
        title,
        el(
          'p',
          { className: 'byline' },
          el(
            'button',
            {
              type: 'button',
              className: 'link',
              title: 'Show only this site',
              onclick: () => this.actions.filterSite(siteOf(item.normalizedUrl)),
            },
            siteName(item),
          ),
          item.author && el('span', {}, item.author),
          el('span', {}, `Saved ${savedOn(item, this.locale)}`),
          item.page && el('span', {}, `${item.page.readingMinutes} min read`),
        ),
        this.tags,
        note,
        this.status,
        el('div', { className: 'reader' }, ...this.placeholder(item)),
      ),
    );
    this.showTags(item);
    this.showState(state);
  }

  /** The same item after an edit or a reload. Fields being typed in keep their text. */
  update(item: Item, state: UnsentState | undefined, knownTags: string[]): void {
    if (item.id !== this.item?.id) return;
    this.item = item;
    this.knownTags = knownTags;
    this.refreshFields(item);
    this.showTags(item);
    this.showState(state);
  }

  showBody(id: ItemId, body: string | undefined): void {
    if (id !== this.item?.id) return;
    this.body = body;
    for (const button of this.root.querySelectorAll<HTMLButtonElement>('[data-needs-body]')) button.disabled = false;
    if (body !== undefined) this.renderBody(false);
    else if (this.item.kind === 'page') {
      this.reader()?.replaceChildren(
        el(
          'p',
          { className: 'hint' },
          'The text of this page isn’t on this device yet. It arrives with the next sync.',
        ),
      );
    }
  }

  showProblem(message: string): void {
    this.status.textContent = message;
    this.status.dataset.tone = 'error';
  }

  private showState(state: UnsentState | undefined): void {
    this.status.textContent = syncNote(state) ?? '';
    delete this.status.dataset.tone;
  }

  private reader() {
    return this.root.querySelector<HTMLElement>('.reader');
  }

  private placeholder(item: Item): HTMLElement[] {
    if (item.kind === 'page') return [el('p', { className: 'hint' }, 'Opening the saved page…')];
    return [
      ...(item.description ? [el('p', { className: 'description' }, item.description)] : []),
      el('p', { className: 'hint' }, 'This is a link. To keep a copy of the text, open it and choose Save page.'),
    ];
  }

  // MARK: Actions

  private toolbar(item: Item): HTMLElement {
    const copy = el(
      'button',
      { type: 'button', className: 'button', disabled: true, data: { needsBody: '' } },
      'Copy Markdown',
    );
    copy.addEventListener('click', async () => {
      if (!this.item) return;
      try {
        await navigator.clipboard.writeText(markdownFile(this.item, this.body));
        copy.textContent = 'Copied';
      } catch {
        this.showProblem('The browser didn’t allow copying. Try Export instead.');
      }
      setTimeout(() => {
        copy.textContent = 'Copy Markdown';
      }, 1500);
    });
    return el(
      'div',
      { className: 'toolbar' },
      el('button', { type: 'button', className: 'button back', onclick: () => this.actions.close() }, 'Back to list'),
      el('a', { href: item.url, target: '_blank', rel: 'noopener noreferrer', className: 'button' }, 'Open original'),
      copy,
      el(
        'button',
        {
          type: 'button',
          className: 'button',
          disabled: true,
          data: { needsBody: '' },
          onclick: () => this.item && exportFile(this.item, this.body),
        },
        'Export',
      ),
      el(
        'button',
        { type: 'button', className: 'button delete', onclick: () => this.item && this.actions.delete(this.item) },
        'Delete',
      ),
    );
  }

  // MARK: Title and note

  private fields(item: Item): { title: HTMLElement; note: HTMLElement } {
    const title = el('textarea', {
      className: 'edit-title',
      rows: 1,
      value: item.title,
      spellcheck: false,
      aria: { label: 'Title' },
    });
    title.addEventListener('keydown', (event) => {
      if (event.key === 'Enter') {
        event.preventDefault();
        title.blur();
      }
    });
    const note = el('textarea', {
      className: 'edit-note',
      rows: 1,
      value: item.note ?? '',
      placeholder: 'Add a note',
      aria: { label: 'Note' },
    });

    const saved = { title: item.title, note: item.note ?? '' };
    let timer: ReturnType<typeof setTimeout> | undefined;
    this.flushFields = () => {
      clearTimeout(timer);
      const edit: ItemEdit = {};
      if (title.value.trim() && title.value !== saved.title) edit.title = saved.title = title.value;
      if (note.value !== saved.note) edit.note = saved.note = note.value;
      if (Object.keys(edit).length > 0) void this.actions.edit(item.id, edit);
    };
    for (const field of [title, note]) {
      field.addEventListener('input', () => {
        clearTimeout(timer);
        timer = setTimeout(() => this.flushFields(), TYPING_PAUSE);
      });
      field.addEventListener('blur', () => {
        this.flushFields();
        // A title can't be blank, so an emptied one comes back.
        if (!title.value.trim()) title.value = saved.title;
      });
    }
    this.refreshFields = (latest) => {
      const next = { title: latest.title, note: latest.note ?? '' };
      for (const [key, field] of [
        ['title', title],
        ['note', note],
      ] as const) {
        // Typing that isn't saved yet wins over the change from elsewhere.
        if (field === document.activeElement || field.value !== saved[key]) continue;
        field.value = saved[key] = next[key];
      }
    };
    return { title, note };
  }

  // MARK: Tags

  private showTags(item: Item): void {
    const typed = this.tags.querySelector('input');
    const text = typed?.value ?? '';
    const hadFocus = typed !== null && typed === document.activeElement;
    const input = el('input', {
      type: 'text',
      value: text,
      placeholder: 'Add a tag',
      autocomplete: 'off',
      autocapitalize: 'none',
      spellcheck: false,
      aria: { label: 'Add a tag' },
    });
    input.setAttribute('list', 'known-tags');
    const add = () => {
      const tags = input.value
        .split(TAG_SEPARATOR)
        .map((tag) => tag.trim().toLowerCase())
        .filter((tag) => tag && !this.item?.tags.includes(tag));
      input.value = '';
      if (tags.length > 0) void this.actions.edit(item.id, { addTags: tags });
    };
    input.addEventListener('keydown', (event) => {
      if (event.key === 'Enter' && !event.isComposing) {
        event.preventDefault();
        add();
      } else if (event.key === 'Backspace' && input.value === '' && item.tags.length > 0) {
        // Moves to the last tag's remove button rather than removing it, so holding the key can't clear every tag.
        this.tags.querySelector<HTMLButtonElement>('.chip:last-of-type .remove')?.focus();
      }
    });
    input.addEventListener('input', () => {
      if (TAG_SEPARATOR.test(input.value)) add();
    });
    input.addEventListener('blur', () => {
      // Only when the field really lost focus, not when it was replaced after an edit.
      if (input.isConnected) add();
    });
    this.tags.replaceChildren(
      ...item.tags.map((tag) =>
        el(
          'span',
          { className: 'chip' },
          el('button', { type: 'button', title: `Filter by ${tag}`, onclick: () => this.actions.filterTag(tag) }, tag),
          el('button', {
            type: 'button',
            className: 'remove',
            aria: { label: `Remove tag ${tag}` },
            onclick: () => {
              void this.actions.edit(item.id, { removeTags: [tag] });
              this.tags.querySelector('input')?.focus();
            },
          }),
        ),
      ),
      input,
      el(
        'datalist',
        { id: 'known-tags' },
        ...this.knownTags.filter((tag) => !item.tags.includes(tag)).map((value) => el('option', { value })),
      ),
    );
    if (hadFocus) input.focus();
  }

  // MARK: The saved page

  private renderBody(remoteImages: boolean): void {
    const reader = this.reader();
    if (!reader || this.body === undefined) return;
    const { html, blockedImages } = render(this.body, { remoteImages });
    const host = el('div', { className: 'page' });
    const shadow = host.attachShadow({ mode: 'open' });
    const content = el('div', { id: 'content' });
    // Sanitized by DOMPurify in @satchel/render (spec §11).
    content.innerHTML = html;
    // A saved page starts with "# title" (§5), and the title is above it, perhaps edited.
    if (content.firstElementChild?.tagName === 'H1') content.firstElementChild.remove();
    shadow.append(el('style', {}, readerStyles), content);
    // The browser doesn't follow "#" links into a shadow root.
    shadow.addEventListener('click', (event) => {
      const link = (event.target as Element).closest('a');
      const href = link?.getAttribute('href');
      if (!href?.startsWith('#')) return;
      event.preventDefault();
      shadow.getElementById(decodeURIComponent(href.slice(1)))?.scrollIntoView({ block: 'center' });
    });
    reader.replaceChildren(host);
    if (blockedImages > 0) {
      reader.prepend(
        el(
          'p',
          { className: 'images' },
          blockedImages === 1 ? 'One image isn’t loaded. ' : `${blockedImages} images aren’t loaded. `,
          el(
            'button',
            { type: 'button', className: 'link', onclick: () => this.renderBody(true) },
            'Load from the original site',
          ),
        ),
      );
    }
  }
}
