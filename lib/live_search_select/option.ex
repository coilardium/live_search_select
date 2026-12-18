defmodule LiveSearchSelect.Option do
  @moduledoc """
  A normalised select option. Labels and values are always strings.
  """

  @enforce_keys [:label, :value]
  defstruct [:label, :value, hint: nil, disabled: false, missing: false]

  @type t :: %__MODULE__{
          label: String.t(),
          value: String.t(),
          hint: String.t() | nil,
          disabled: boolean(),
          missing: boolean()
        }

  @doc """
  Normalises a `{label, value}` tuple or a map with `:label` and `:value`
  (plus optional `:hint` and `:disabled`).
  """
  @spec normalize(term()) :: {:ok, t()} | :error
  def normalize({label, value}), do: build(label, value, nil, false)

  def normalize(%{label: label, value: value} = map),
    do: build(label, value, Map.get(map, :hint), Map.get(map, :disabled, false))

  def normalize(_other), do: :error

  @doc "Placeholder for a saved value that no longer resolves to an option."
  @spec missing(String.t()) :: t()
  def missing(value) when is_binary(value),
    do: %__MODULE__{label: value, value: value, missing: true}

  defp build(label, value, hint, disabled) do
    with {:ok, label} <- stringify(label),
         {:ok, value} <- stringify(value) do
      {:ok,
       %__MODULE__{
         label: label,
         value: value,
         hint: if(is_nil(hint), do: nil, else: to_string(hint)),
         disabled: disabled == true
       }}
    end
  end

  defp stringify(term) do
    {:ok, to_string(term)}
  rescue
    Protocol.UndefinedError -> :error
  end
end
