// A few helpers for building the library page. Text always goes in as text nodes, never as HTML.

type Child = Node | string | undefined | false;

/** An element with properties and children. `data` sets data attributes, and `aria` ARIA ones. */
export function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: Partial<Omit<HTMLElementTagNameMap[K], 'children' | 'style'>> & {
    data?: Record<string, string>;
    aria?: Record<string, string>;
    onclick?: (event: MouseEvent) => void;
  } = {},
  ...children: Child[]
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  const { data, aria, ...rest } = props;
  Object.assign(node, rest);
  Object.assign(node.dataset, data);
  for (const [name, value] of Object.entries(aria ?? {})) node.setAttribute(`aria-${name}`, value);
  node.append(...children.filter((child): child is Node | string => child !== undefined && child !== false));
  return node;
}

/** The element with this ID, which the page's HTML always has. */
export function byId<T extends HTMLElement>(id: string): T {
  const node = document.getElementById(id);
  if (!node) throw new Error(`the library page has no #${id}`);
  return node as T;
}
