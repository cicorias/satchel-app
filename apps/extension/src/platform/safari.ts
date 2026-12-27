// Safari: every operation is a native message to SafariWebExtensionHandler, which saves through the App Group
// outbox and CloudKit (ADR-0007). Messages and replies are documented on SatchelKit's ExtensionMessageHandler.

import type { CapturedItem } from '@satchel/capture';
import type { Item, ItemId, ItemKind } from '@satchel/model';
import type {
  ExistingPage,
  LibraryAccess,
  PageSummary,
  PlatformAdapter,
  SaveResult,
  TagSuggestion,
  UnsentState,
} from './types.ts';

interface NativeReply {
  ok: boolean;
  item?: Item;
  synced?: boolean;
  syncError?: string;
  confirm?: string;
  tags?: string[];
  suggestions?: TagSuggestion[];
  saved?: boolean;
  kind?: ItemKind;
  items?: Item[];
  unsent?: Record<ItemId, UnsentState>;
  revision?: string;
  ids?: ItemId[];
  body?: string;
  error?: string;
  code?: string;
}

// Safari ignores the application ID and talks to the extension's own app.
const send = async (message: Record<string, unknown>): Promise<NativeReply> =>
  (await browser.runtime.sendNativeMessage('application.id', message)) as NativeReply;

const isIOS = () => /iPhone|iPad|iPod/.test(navigator.userAgent) || navigator.maxTouchPoints > 1;

/** Sends a library message, and throws what the user should read if it fails. */
async function ask(message: Record<string, unknown>): Promise<NativeReply> {
  let reply: NativeReply;
  try {
    reply = await send(message);
  } catch (error) {
    throw new Error(`Satchel didn’t answer: ${String(error)}`);
  }
  if (!reply.ok) throw new Error(reply.error ?? 'Satchel couldn’t do that.');
  return reply;
}

const library: LibraryAccess = {
  async load(known) {
    const { items, unsent = {}, revision = '' } = await ask({ type: 'library', ...(known && { revision: known }) });
    return items && { items, unsent, revision };
  },
  search: async (query) => (await ask({ type: 'search', query })).ids ?? [],
  body: async (id) => (await ask({ type: 'body', id })).body,
  async edit(id, edit) {
    const { item, synced } = await ask({ type: 'edit', id, edit });
    if (!item) throw new Error('Satchel didn’t return the item.');
    return { item, synced: synced === true };
  },
  async delete(id) {
    await ask({ type: 'delete', id });
  },
};

export const safari: PlatformAdapter = {
  get client() {
    return isIOS() ? 'safari-ios' : 'safari-macos';
  },

  async warmUp() {
    await send({ type: 'ping' }).catch(() => undefined);
  },

  async save(captured: CapturedItem, existingPage: ExistingPage = 'ask'): Promise<SaveResult> {
    let reply: NativeReply;
    try {
      reply = await send({ type: 'save', item: captured.item, body: captured.body, existingPage });
    } catch (error) {
      return { status: 'error', message: `Satchel didn't answer: ${String(error)}` };
    }
    if (reply.confirm === 'replace') return { status: 'confirm-replace' };
    if (!reply.ok || !reply.item) {
      return { status: 'error', message: reply.error ?? 'The save failed.', ...(reply.code && { code: reply.code }) };
    }
    return {
      status: 'saved',
      item: reply.item,
      synced: reply.synced === true,
      ...(reply.syncError && { syncError: reply.syncError }),
    };
  },

  async tags(prefix?: string) {
    const reply = await send({ type: 'tags', ...(prefix && { prefix }) }).catch(() => undefined);
    return reply?.tags ?? [];
  },

  async suggestTags({ url, title, description, siteName }: PageSummary) {
    const page = { url, title, ...(description && { description }), ...(siteName && { siteName }) };
    const reply = await send({ type: 'suggest', ...page }).catch(() => undefined);
    return reply?.suggestions ?? [];
  },

  async status(url: string) {
    const reply = await send({ type: 'status', url }).catch(() => undefined);
    return { saved: reply?.saved === true, ...(reply?.kind && { kind: reply.kind }) };
  },

  get library() {
    return isIOS() ? null : library;
  },
};
