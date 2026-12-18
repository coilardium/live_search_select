defmodule Demo.Data do
  @moduledoc """
  In-memory demo data for the search select page: 500 customers, three
  wallets per customer, and a short tag list.
  """

  @first ~w(Chola Mwila Bwalya Mutale Chanda Mulenga Zulu Banda Phiri Tembo
            Lungu Mumba Kabwe Ngoma Sakala Daka Musonda Kunda Nyirenda Mbewe)
  @last ~w(Agnes Brian Cathy David Esther Felix Grace Henry Irene John
           Kelvin Lillian Moses Naomi Oscar Patience Queen Ruth Simon Tamara Victor
           Wendy Yvonne Zondwa Aaron)

  @customers (for i <- 1..500 do
                first = Enum.at(@first, rem(i - 1, length(@first)))
                last = Enum.at(@last, div(i - 1, length(@first)))
                %{value: Integer.to_string(i), label: "#{first} #{last}", hint: "##{i}"}
              end)

  @wallet_kinds ~w(Main Savings Business)

  @tags ~w(urgent vip new-customer refund disputed recurring merchant agent
           corporate personal flagged reviewed pending archived)

  @doc "Search customers. A one-letter term is slowed down, and `!fail` raises."
  def search_customers(term, %{page: page, page_size: size}) do
    if term == "!fail", do: raise("demo search failure")
    # Make short (older) terms slower so fast typing exercises out-of-order replies.
    if String.length(term) == 1, do: Process.sleep(400)
    paginate(filter(@customers, term), page, size)
  end

  def lookup_customers(values), do: Enum.filter(@customers, &(&1.value in values))

  @doc "Search the wallets of the customer given in `params` (nil: none)."
  def search_wallets(term, %{page: page, page_size: size, params: customer_id}) do
    paginate(filter(wallets(customer_id), term), page, size)
  end

  def lookup_wallets(values, customer_id) do
    Enum.filter(wallets(customer_id), &(&1.value in values))
  end

  def search_tags(term, %{page: page, page_size: size}) do
    paginate(filter(tag_options(), term), page, size)
  end

  def lookup_tags(values), do: Enum.filter(tag_options(), &(&1.value in values))

  def countries do
    [
      {"Zambia", "ZM"},
      {"Zimbabwe", "ZW"},
      {"Malawi", "MW"},
      {"Botswana", "BW"},
      {"Tanzania", "TZ"},
      {"Kenya", "KE"},
      {"South Africa", "ZA"},
      {"Namibia", "NA"},
      %{label: "Mozambique", value: "MZ", disabled: true}
    ]
  end

  defp tag_options, do: Enum.map(@tags, &%{value: &1, label: &1})

  defp wallets(customer_id) when customer_id in [nil, ""], do: []

  defp wallets(customer_id) do
    Enum.map(@wallet_kinds, fn kind ->
      %{
        value: "#{customer_id}-#{String.downcase(kind)}",
        label: "#{kind} wallet (customer #{customer_id})"
      }
    end)
  end

  defp filter(options, ""), do: options

  defp filter(options, term) do
    needle = String.downcase(term)
    Enum.filter(options, &String.contains?(String.downcase(&1.label), needle))
  end

  defp paginate(options, page, size) do
    {Enum.slice(options, (page - 1) * size, size), length(options) > page * size}
  end
end
