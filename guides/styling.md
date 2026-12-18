# Styling

LiveSearchSelect can be styled three ways, and they combine:

1. **The default theme**: an optional CSS file, tuned with `--lss-*` variables.
2. **Your own CSS** against the fixed `lss-*` classes and `data-*` state attributes.
3. **Your own classes** (for example Tailwind utilities) passed to each part through attributes.

## Without any CSS

The select works with no CSS at all: the list is hidden with the HTML `hidden` attribute until it
opens, the single-choice label sits in the search box, and the buttons are plain buttons with
inline SVG icons. Style it from scratch, or import the theme.

## The default theme

```css
/* Plain CSS */
@import "../../deps/live_search_select/priv/static/live_search_select.css";

/* Tailwind v4 */
@import "../../deps/live_search_select/priv/static/live_search_select.css" layer(components);
```

Every theme selector is wrapped in `:where()`, so it has zero specificity: any rule of yours wins
without `!important`. With Tailwind, import it into the `components` layer: Tailwind utilities live
in the later `utilities` layer, so they win over the theme. Unlayered CSS beats every layer, so
importing the theme without `layer(...)` in a Tailwind app would beat your utility classes.

The theme follows `prefers-color-scheme`. An ancestor with `data-theme="dark"` or
`data-theme="light"` (for example `<html data-theme="dark">`, as daisyUI uses) overrides it.

### Variables

Set them on `.lss-root`, on any ancestor, or per select with your own class:

```css
.lss-root {
  --lss-accent: #0f766e;
  --lss-radius: 0.25rem;
}

.compact .lss-root,
.lss-root.compact {
  --lss-font-size: 0.8125rem;
  --lss-option-padding-y: 0.25rem;
}
```

| Variable | Used for |
|---|---|
| `--lss-bg` | Control and list background |
| `--lss-fg` | Text |
| `--lss-muted` | Placeholder, hints, status text, icon buttons |
| `--lss-border` | Control and list border |
| `--lss-accent` | Focus ring, chosen-option bar |
| `--lss-active-bg` | Keyboard or mouse highlight |
| `--lss-selected-bg` | Options already chosen |
| `--lss-chip-bg` | Chips (multiple choice) |
| `--lss-hover-bg` | Icon buttons on hover |
| `--lss-error` | Errors, missing values, failed search |
| `--lss-shadow` | List shadow |
| `--lss-radius` | Corner radius |
| `--lss-font-size` | Base font size |
| `--lss-dropdown-max-height` | Height of the list before it scrolls |
| `--lss-z-index` | Stacking of the open list |
| `--lss-gap` | Space between chips and the search box |
| `--lss-padding-x`, `--lss-padding-y` | Control padding |
| `--lss-option-padding-x`, `--lss-option-padding-y` | Option and status padding |

## Classes

Every part has a fixed class. Your classes are added next to them, never instead of them.

| Class | Part | Your class attribute |
|---|---|---|
| `lss-root` | Outer wrapper | `class` |
| `lss-label` | The `<label>` | |
| `lss-control` | The box around chips, search box and buttons | `control_class` |
| `lss-chip` | One chosen option (multiple) | `chip_class` |
| `lss-chip-label` | Text inside a chip | |
| `lss-chip-remove` | A chip's × button | |
| `lss-value` | Chosen label (single); hidden once the hook runs, as the label shows in the search box | |
| `lss-input` | The search box | `input_class` |
| `lss-clear` | The clear × button | |
| `lss-toggle` | The open/close button | |
| `lss-icon` | The inline SVG inside the buttons | |
| `lss-dropdown` | The list panel (`hidden` while closed) | `dropdown_class` |
| `lss-option` | One option (`<li role="option">`) | `option_class` |
| `lss-option-hint` | An option's hint text | |
| `lss-status` | Result count, "Loading…", "No results", "Search failed" | |
| `lss-error` | A validation message (default error markup) | |

## State attributes

| Attribute | On | Meaning |
|---|---|---|
| `data-open` | `.lss-root` | The list is open |
| `data-loading` | `.lss-root` | A search or next page is loading |
| `data-invalid` | `.lss-root` | The field has errors to show |
| `data-disabled` | `.lss-root`, `.lss-option` | Disabled select, or an option that can't be picked |
| `data-active` | `.lss-option` | Highlighted by keyboard or mouse |
| `data-selected` | `.lss-option` | Already chosen |
| `data-missing` | `.lss-chip`, `.lss-value`, `.lss-input` | A saved value the lookup couldn't find |
| `data-status` | `.lss-status` | `idle`, `loading`, `loading_more`, `ready`, `error` or `too_short` |

```css
.lss-option[data-active] { background: #fef3c7; }
.lss-root[data-loading] .lss-status::before { content: "⏳ "; }
```

## Tailwind

Pass utilities through the class attributes. With the theme in the `components` layer, they win
over it:

```heex
<.search_select
  field={@form[:customer_id]}
  search={&search/2}
  class="w-80"
  control_class="rounded-none border-2 border-slate-900"
  option_class="data-[active]:bg-amber-100 data-[selected]:font-bold"
  chip_class="bg-sky-100 text-sky-900"
/>
```

Without the theme, style every part with utilities instead. A starting point:

```heex
<.search_select
  field={@form[:tag_ids]}
  multiple
  search={&search/2}
  class="relative"
  control_class="flex flex-wrap items-center gap-1 rounded-md border border-gray-300 px-2 py-1 focus-within:ring-2 focus-within:ring-indigo-500"
  input_class="min-w-24 flex-1 border-0 bg-transparent p-1 outline-none"
  chip_class="inline-flex items-center gap-1 rounded bg-gray-100 px-2 text-sm"
  dropdown_class="absolute inset-x-0 z-50 mt-1 max-h-64 overflow-y-auto rounded-md border border-gray-200 bg-white shadow-lg"
  option_class="flex cursor-pointer justify-between px-3 py-2 data-[active]:bg-indigo-50 data-[selected]:font-semibold data-[disabled]:cursor-not-allowed data-[disabled]:opacity-50"
/>
```

Parts without a class attribute (clear and toggle buttons, status, hint) can be styled from your
CSS with their `lss-*` class, for example `.lss-status { @apply px-3 py-2 text-sm text-gray-500; }`.
