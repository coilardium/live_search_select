defmodule LiveSearchSelect.Test.People do
  @moduledoc false

  @first ~w(Ada Ben Chola Dan Eve Fay Gus Hana Ian Joy)
  @last ~w(Banda Phiri Mwale Zulu Tembo Chanda)

  @people (for id <- 1..55 do
             name =
               case id do
                 7 -> "Ñandú Banda"
                 _ -> "#{Enum.at(@first, rem(id, 10))} #{Enum.at(@last, rem(id, 6))} #{id}"
               end

             %{id: id, name: name}
           end)

  @doc "All fixture people."
  def all, do: @people

  @doc "Spec contract: `search(text, %{page: n, page_size: m})` -> `{options, has_more?}`."
  def search(text, %{page: page, page_size: page_size}) do
    needle = text |> String.trim() |> String.downcase()

    matches =
      Enum.filter(@people, fn p ->
        needle == "" or String.contains?(String.downcase(p.name), needle)
      end)

    chunk = matches |> Enum.drop((page - 1) * page_size) |> Enum.take(page_size)
    {Enum.map(chunk, &option/1), length(matches) > page * page_size}
  end

  @doc "Resolves values to options; unknown values are omitted."
  def lookup(values) do
    ids = Enum.map(values, &to_string/1)

    for p <- @people, to_string(p.id) in ids, do: option(p)
  end

  def slow_search(text, params) do
    Process.sleep(200)
    search(text, params)
  end

  def failing_search(_text, _params), do: raise("search failed")

  defp option(p), do: %{value: p.id, label: p.name}
end
