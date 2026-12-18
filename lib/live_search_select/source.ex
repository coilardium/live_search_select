defmodule LiveSearchSelect.Source do
  @moduledoc """
  Where options come from: a paged search function or a static list.
  """

  require Logger

  alias LiveSearchSelect.Option

  defstruct search: nil, lookup: nil, options: nil, params: nil

  @type t :: %__MODULE__{
          search: (String.t(), map() -> {list(), boolean()}) | nil,
          lookup: (list() -> list()) | (list(), term() -> list()) | nil,
          options: [Option.t()] | nil,
          params: term()
        }

  @doc """
  Builds a source from `:search` (fun) or `:options` (static list), exactly one
  of them. Optional `:lookup` and `:params`.
  """
  @spec new(keyword()) :: t()
  def new(opts) do
    search = Keyword.get(opts, :search)
    options = Keyword.get(opts, :options)

    if is_nil(search) == is_nil(options) do
      raise ArgumentError, "expected exactly one of :search or :options"
    end

    %__MODULE__{
      search: search,
      lookup: Keyword.get(opts, :lookup),
      options: options && normalize_all!(options),
      params: Keyword.get(opts, :params)
    }
  end

  @doc "Fetches one page of options matching `term`."
  @spec search(t(), String.t(), pos_integer(), pos_integer()) ::
          {:ok, [Option.t()], boolean()} | {:error, term()}
  def search(%__MODULE__{options: options}, term, page, page_size) when is_list(options) do
    needle = String.downcase(term)

    matches =
      Enum.filter(options, fn o -> String.contains?(String.downcase(o.label), needle) end)

    chunk = matches |> Enum.drop((page - 1) * page_size) |> Enum.take(page_size)
    {:ok, chunk, length(matches) > page * page_size}
  end

  def search(%__MODULE__{search: search, params: params}, term, page, page_size) do
    result = search.(term, %{page: page, page_size: page_size, params: params})

    with {raw, more?} when is_list(raw) and is_boolean(more?) <- result,
         {:ok, options} <- normalize_list(raw) do
      {:ok, options, more?}
    else
      _ -> {:error, {:invalid_result, result}}
    end
  end

  @doc """
  Resolves saved values to options. Values that cannot be resolved come back
  as `Option.missing/1`, in the order requested, after the resolved ones.

  Never raises: if the lookup function raises, throws, exits or returns
  something invalid, the failure is logged and every requested value comes
  back as a missing option.
  """
  @spec lookup(t(), [String.t()]) :: [Option.t()]
  def lookup(%__MODULE__{} = source, values) do
    values = Enum.uniq(values)
    found = safe_resolve(source, values)
    found_values = MapSet.new(found, & &1.value)

    missing =
      for v <- values, not MapSet.member?(found_values, v), do: Option.missing(v)

    found ++ missing
  end

  defp safe_resolve(source, values) do
    case resolve(source, values) do
      raw when is_list(raw) ->
        case normalize_list(raw) do
          {:ok, options} ->
            options

          :error ->
            log_failure({:invalid_result, raw})
        end

      other ->
        log_failure({:invalid_result, other})
    end
  rescue
    e -> log_failure({:raised, e})
  catch
    kind, reason -> log_failure({kind, reason})
  end

  defp log_failure(reason) do
    Logger.error(
      "live_search_select: lookup failed: " <> inspect(reason, limit: 10, printable_limit: 200)
    )

    []
  end

  defp resolve(%__MODULE__{options: options}, values) when is_list(options),
    do: Enum.filter(options, &(&1.value in values))

  defp resolve(%__MODULE__{lookup: nil}, _values), do: []

  defp resolve(%__MODULE__{lookup: fun}, values) when is_function(fun, 1),
    do: fun.(values)

  defp resolve(%__MODULE__{lookup: fun, params: params}, values) when is_function(fun, 2),
    do: fun.(values, params)

  defp normalize_list(raw) do
    Enum.reduce_while(raw, {:ok, []}, fn term, {:ok, acc} ->
      case Option.normalize(term) do
        {:ok, option} -> {:cont, {:ok, [option | acc]}}
        :error -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      :error -> :error
    end
  end

  defp normalize_all!(raw) do
    case normalize_list(raw) do
      {:ok, options} -> options
      :error -> raise ArgumentError, "invalid option in #{inspect(raw)}"
    end
  end
end
