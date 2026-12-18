defmodule LiveSearchSelect do
  @moduledoc """
  A searchable, infinitely scrolling, form-integrated select for Phoenix LiveView.

  `import LiveSearchSelect` and use `search_select/1` inside a form:

      <.search_select
        field={@form[:customer_id]}
        label="Customer"
        search={&MyApp.Customers.search_options/2}
        lookup={&MyApp.Customers.options_for_values/1}
      />

  `search` is called as `search.(term, %{page: page, page_size: page_size, params: params})`
  and returns `{options, more?}`. `lookup` receives the saved values (strings) and returns
  their options. An option is `{label, value}` or a map with `:label`, `:value`, and optional
  `:hint` and `:disabled`.

  See the [README](readme.html) for setup (the hook import and the optional theme) and more
  examples, and the [styling guide](styling.html) for classes, state attributes and variables.
  """
  use Phoenix.Component

  alias LiveSearchSelect.Component

  attr(:id, :string, default: nil, doc: ~s(DOM id; defaults to `"\#{field.id}-lss"`.))
  attr(:field, Phoenix.HTML.FormField, default: nil, doc: "A form field, e.g. `@form[:user_id]`.")
  attr(:name, :string, default: nil, doc: "Input name, when there is no `field`.")
  attr(:value, :any, default: nil, doc: "Selected value(s), when there is no `field`.")
  attr(:label, :string, default: nil, doc: "Text of the `<label>` above the select.")
  attr(:placeholder, :string, default: nil, doc: "Placeholder of the empty search box.")

  attr(:search, :any,
    default: nil,
    doc: "`fn term, %{page:, page_size:, params:} -> {options, more?}`"
  )

  attr(:lookup, :any, default: nil, doc: "`fn values -> options` (or arity 2 with `params`).")
  attr(:options, :list, default: nil, doc: "A static list, instead of `search`/`lookup`.")

  attr(:params, :any,
    default: nil,
    doc: "Passed through to `search` and `lookup`; a change reloads the list."
  )

  attr(:multiple, :boolean, default: false, doc: "Allow several choices (shown as chips).")
  attr(:required, :boolean, default: false, doc: "Hides the clear button.")
  attr(:disabled, :boolean, default: false, doc: "Disables the whole select.")
  attr(:page_size, :integer, default: 20, doc: "Options per page.")
  attr(:debounce, :integer, default: 300, doc: "Milliseconds after typing before searching.")
  attr(:min_chars, :integer, default: 0, doc: "Characters needed before a search runs.")
  attr(:class, :any, default: nil, doc: "Added to the root, next to `lss-root`.")
  attr(:control_class, :any, default: nil, doc: "Added to the control, next to `lss-control`.")
  attr(:input_class, :any, default: nil, doc: "Added to the search box, next to `lss-input`.")
  attr(:chip_class, :any, default: nil, doc: "Added to each chip, next to `lss-chip`.")
  attr(:dropdown_class, :any, default: nil, doc: "Added to the list, next to `lss-dropdown`.")
  attr(:option_class, :any, default: nil, doc: "Added to each option, next to `lss-option`.")

  slot(:error, doc: "Custom error markup; receives the message via `:let`.")

  @doc """
  Renders the searchable select. Either `field` or `name` is required, and
  exactly one of `search` or `options`.
  """
  def search_select(assigns) do
    assigns = resolve_field(assigns)

    ~H"""
    <.live_component
      module={Component}
      id={@id}
      name={@name}
      value={@value}
      errors={@errors}
      error={@error}
      label={@label}
      placeholder={@placeholder}
      search={@search}
      lookup={@lookup}
      options={@options}
      params={@params}
      multiple={@multiple}
      required={@required}
      disabled={@disabled}
      page_size={@page_size}
      debounce={@debounce}
      min_chars={@min_chars}
      class={@class}
      control_class={@control_class}
      input_class={@input_class}
      chip_class={@chip_class}
      dropdown_class={@dropdown_class}
      option_class={@option_class}
    />
    """
  end

  defp resolve_field(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors =
      if Phoenix.Component.used_input?(field), do: Enum.map(field.errors, &message/1), else: []

    assigns
    |> assign(:id, assigns.id || "#{field.id}-lss")
    |> assign(:name, field.name)
    |> assign(:value, field.value)
    |> assign(:errors, errors)
  end

  defp resolve_field(%{name: name} = assigns) when is_binary(name) do
    assigns
    |> assign(:id, assigns.id || name_id(name))
    |> assign(:errors, [])
  end

  defp resolve_field(_assigns) do
    raise ArgumentError, "search_select requires either `field` or `name`"
  end

  defp name_id(name) do
    safe = String.replace(name, ~r/[^A-Za-z0-9_-]/, "_")
    if safe =~ ~r/^[A-Za-z]/, do: safe <> "-lss", else: "lss-" <> safe <> "-lss"
  end

  defp message({msg, opts}) do
    Enum.reduce(opts, msg, fn {key, value}, acc ->
      String.replace(acc, "%{#{key}}", fn _ -> to_string(value) end)
    end)
  end

  defp message(msg) when is_binary(msg), do: msg
end
