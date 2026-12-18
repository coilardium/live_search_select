defmodule LiveSearchSelect.Selection do
  @moduledoc false
  # Pure helpers: normalise a field value into string values and build the
  # hidden inputs that submit with the parent form.

  @spec values(term) :: [String.t()]
  def values(nil), do: []
  def values(""), do: []

  def values(list) when is_list(list) do
    list
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.map(&stringify/1)
    |> Enum.uniq()
  end

  def values(value), do: [stringify(value)]

  @spec hidden_inputs(String.t(), [String.t()], boolean) :: [{String.t(), String.t()}]
  def hidden_inputs(name, [], _multiple?), do: [{name, ""}]
  def hidden_inputs(name, values, false), do: Enum.map(values, &{name, &1})
  def hidden_inputs(name, values, true), do: Enum.map(values, &{name <> "[]", &1})

  defp stringify(%_{}), do: raise_unsupported()
  defp stringify(map) when is_map(map), do: raise_unsupported()
  defp stringify(value), do: to_string(value)

  defp raise_unsupported do
    raise ArgumentError,
          "search_select cannot derive a value from a struct or map; pass `value=` explicitly"
  end
end
