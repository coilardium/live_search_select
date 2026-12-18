# Changelog

## 0.1.0 – 2026-12-18

First version.

- `search_select/1`: a searchable select for LiveView forms, single or multiple choice.
- Options from a paged `search` function (with `lookup` for saved values) or a static list.
- Infinite scroll, debounced search, out-of-order results discarded, `params` scoping.
- Hidden inputs that submit and validate with the parent form; changeset errors and a custom
  `:error` slot.
- Saved values that can't be found are kept and marked `data-missing`, never dropped.
- Keyboard support (arrows, Home/End, Enter, Escape, Tab, Backspace), ARIA combobox and listbox
  roles, and a live result count.
- Colocated JavaScript hook: no npm step.
- Optional default theme with CSS variables, light and dark modes, and zero specificity; fixed
  `lss-*` classes and `data-*` state attributes; your own classes on each part.
