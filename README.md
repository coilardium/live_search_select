# LiveSearchSelect

A searchable select for Phoenix LiveView that works with long lists. It searches as you type,
loads more results as you scroll, takes part in your form like any other input, and can be
restyled entirely with CSS.

- **Search on the server**: give it a function and it calls it with the typed text and a page
  number. Or give it a short static list.
- **Infinite scroll**: the next page loads when the user scrolls (or arrows) to the end.
- **Forms**: it renders hidden inputs, so values submit and validate with the rest of the form,
  and changeset errors show under the field.
- **Single or multiple choice**, keyboard support, screen-reader labels and live result counts.
- **No npm step**: the JavaScript ships inside the package as a colocated hook.
- **Style it your way**: an optional default theme (light and dark), fixed `lss-*` classes on
  every part, state as `data-*` attributes, and your own classes on each part.

Requires Elixir 1.15+ and Phoenix LiveView 1.1+.

## Setup

**1. Add the dependency** in `mix.exs`:

```elixir
def deps do
  [
    {:live_search_select, "~> 0.1"}
  ]
end
```

> Not on Hex yet. Until it is, use `{:live_search_select, github: "coilardium/live_search_select"}` or a `path:`.

Your project must compile colocated hooks. A Phoenix 1.8 app already does: check that
`mix.exs` has `compilers: [:phoenix_live_view] ++ Mix.compilers()`, and that the esbuild config
has `NODE_PATH` including `Mix.Project.build_path()`.

**2. Import the component**, in the `html_helpers` of `lib/my_app_web.ex`:

```elixir
defp html_helpers do
  quote do
    # ...
    import LiveSearchSelect
  end
end
```

**3. Register the hook** in `assets/js/app.js`:

```javascript
import {hooks as colocatedHooks} from "phoenix-colocated/my_app"
import {hooks as lssHooks} from "phoenix-colocated/live_search_select"

const liveSocket = new LiveSocket("/live", Socket, {
  // ...
  hooks: {...colocatedHooks, ...lssHooks},
})
```

**4. (Optional) Add the default theme** to `assets/css/app.css`:

```css
/* Plain CSS */
@import "../../deps/live_search_select/priv/static/live_search_select.css";

/* Tailwind v4: put it in the components layer so utility classes still win */
@import "../../deps/live_search_select/priv/static/live_search_select.css" layer(components);
```

Without the theme the select still works, unstyled. See the [styling guide](guides/styling.md).

## Usage

### Single choice

```heex
<.form for={@form} phx-change="validate" phx-submit="save">
  <.search_select
    field={@form[:customer_id]}
    label="Customer"
    placeholder="Search customers…"
    search={&MyApp.Customers.search_options/2}
    lookup={&MyApp.Customers.options_for_values/1}
  />
</.form>
```

- `search` is called as `search.(term, %{page: page, page_size: page_size, params: params})`
  and returns `{options, more?}`: one page of options and whether another page exists.
- `lookup` is called with the saved values (strings) and returns their options, so a saved
  value shows its label when the form opens.
- An option is `{label, value}` or a map with `:label`, `:value`, and optional `:hint` (small
  text on the right) and `:disabled`. Values are compared as strings, so `42` and `"42"` match.

### Multiple choice

```heex
<.search_select
  field={@form[:tag_ids]}
  label="Tags"
  multiple
  search={&MyApp.Tags.search_options/2}
  lookup={&MyApp.Tags.options_for_values/1}
/>
```

Choices show as removable chips; Backspace in the empty search box removes the last one. The
field submits as a list (`tag_ids[]`). With nothing chosen it submits one empty value, so the
field is still sent and `{:array, :id}` casts it to an empty list.

### A static list

For short lists, pass `options` instead of `search`/`lookup`. Searching then matches labels
(case-insensitive, plain text):

```heex
<.search_select
  field={@form[:country]}
  label="Country"
  options={[{"Malawi", "MW"}, {"Zambia", "ZM"}, %{label: "Mozambique", value: "MZ", disabled: true}]}
/>
```

### Searching with Ecto, scoped by `params`

`params` is passed through to both functions. Use it for whatever narrows the search, such as the
current organisation or a parent field. When it changes, the select reloads its list and looks up
its saved values again.

```heex
<.search_select
  field={@form[:customer_id]}
  label="Customer"
  search={&MyApp.Customers.search_options/2}
  lookup={&MyApp.Customers.options_for_values/2}
  params={@current_org.id}
/>
```

```elixir
defmodule MyApp.Customers do
  import Ecto.Query
  alias MyApp.{Customer, Repo}

  def search_options(term, %{page: page, page_size: size, params: org_id}) do
    like = "%" <> String.replace(term, ["\\", "%", "_"], &("\\" <> &1)) <> "%"

    rows =
      from(c in Customer,
        where: c.org_id == ^org_id and ilike(c.name, ^like),
        order_by: [asc: c.name, asc: c.id],
        offset: ^((page - 1) * size),
        # One extra row tells us whether there is another page.
        limit: ^(size + 1),
        select: %{label: c.name, value: c.id, hint: c.code}
      )
      |> Repo.all()

    {Enum.take(rows, size), length(rows) > size}
  end

  def options_for_values(values, org_id) do
    ids = for v <- values, {id, ""} <- [Integer.parse(v)], do: id

    Repo.all(
      from c in Customer,
        where: c.org_id == ^org_id and c.id in ^ids,
        select: %{label: c.name, value: c.id}
    )
  end
end
```

The search function is your access check: return only what the user may pick. A saved value that
`lookup` can't find (deleted, or out of scope) is **kept and submitted**, shown by its raw value
and marked `data-missing`; your changeset decides whether it is still valid.

### Errors

With `field`, changeset errors show under the select once the field has been used, and the root
gets `data-invalid`. To use your own markup:

```heex
<.search_select field={@form[:customer_id]} search={&search/2}>
  <:error :let={message}><p class="mt-1 text-sm text-red-600">{message}</p></:error>
</.search_select>
```

### Without a form field

For filter bars and forms without a changeset, pass `name` and `value` instead of `field`:

```heex
<.search_select name="filter[status]" value={@status} options={@statuses} />
```

## Attributes

| Attribute | Default | Meaning |
|---|---|---|
| `field` | | A form field, `@form[:name]`. Either `field` or `name` is required. |
| `name`, `value` | | Input name and selected value(s), when there is no `field`. |
| `search` | | `fn term, %{page:, page_size:, params:} -> {options, more?}`. Exactly one of `search` or `options`. |
| `lookup` | | `fn values -> options`, or `fn values, params -> options`. |
| `options` | | A static list of options. |
| `params` | `nil` | Passed to `search` and `lookup`; a change reloads the list. |
| `multiple` | `false` | Allow several choices. |
| `required` | `false` | Hides the clear button. |
| `disabled` | `false` | Disables the whole select. |
| `label`, `placeholder` | | Text for the label and the empty search box. |
| `page_size` | `20` | Options per page. |
| `debounce` | `300` | Milliseconds to wait after typing before searching. |
| `min_chars` | `0` | Characters needed before a search runs. |
| `id` | from the field | DOM id of the root element. |
| `class`, `control_class`, `input_class`, `chip_class`, `dropdown_class`, `option_class` | | Your classes, added next to the fixed `lss-*` classes. |
| `:error` slot | | Custom error markup; receives the message via `:let`. |

## Licence

MIT. See the `LICENSE` file.
