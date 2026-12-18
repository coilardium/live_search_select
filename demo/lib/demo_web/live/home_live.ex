defmodule DemoWeb.HomeLive do
  use DemoWeb, :live_view

  import LiveSearchSelect

  alias Demo.Data

  @initial %{
    "customer_id" => "1",
    "wallet_id" => "1-main",
    "tag_ids" => ["vip"],
    "country" => "",
    "payer_id" => "",
    "payee_id" => "",
    "label_ids" => []
  }

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       form: to_form(@initial, as: :payment),
       change_count: 0,
       last_target: nil,
       submitted: nil
     )}
  end

  @impl true
  def handle_event("validate", %{"payment" => params} = event, socket) do
    params = reset_wallet_on_customer_change(params, socket.assigns.form.params)

    {:noreply,
     assign(socket,
       form: to_form(params, as: :payment),
       change_count: socket.assigns.change_count + 1,
       last_target: Enum.join(event["_target"] || [], ".")
     )}
  end

  def handle_event("save", %{"payment" => params}, socket) do
    {:noreply, assign(socket, form: to_form(params, as: :payment), submitted: params)}
  end

  # A wallet belongs to one customer: a different (or no) customer means
  # picking the wallet again. This is the demo app's rule, not the library's;
  # the library itself never drops a value.
  defp reset_wallet_on_customer_change(params, previous) do
    if params["customer_id"] == previous["customer_id"],
      do: params,
      else: Map.put(params, "wallet_id", "")
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <h1 class="text-xl font-semibold">live_search_select demo</h1>

      <.form for={@form} id="payment-form" phx-change="validate" phx-submit="save" class="space-y-6">
        <section id="single" class="space-y-2">
          <h2 class="font-semibold">Single, function source (500 customers)</h2>
          <.search_select
            field={@form[:customer_id]}
            label="Customer"
            placeholder="Search customers…"
            search={&Data.search_customers/2}
            lookup={&Data.lookup_customers/1}
          />
        </section>

        <section id="dependent" class="space-y-2">
          <h2 class="font-semibold">Dependent: wallets of the chosen customer (via params)</h2>
          <.search_select
            field={@form[:wallet_id]}
            label="Wallet"
            placeholder="Search wallets…"
            search={&Data.search_wallets/2}
            lookup={&Data.lookup_wallets/2}
            params={@form[:customer_id].value}
          />
        </section>

        <section id="multiple" class="space-y-2">
          <h2 class="font-semibold">Multiple (tags)</h2>
          <.search_select
            field={@form[:tag_ids]}
            label="Tags"
            placeholder="Add tags…"
            multiple
            search={&Data.search_tags/2}
            lookup={&Data.lookup_tags/1}
          />
        </section>

        <section id="static" class="space-y-2">
          <h2 class="font-semibold">Static list (countries)</h2>
          <.search_select
            field={@form[:country]}
            label="Country"
            placeholder="Pick a country…"
            options={Data.countries()}
          />
        </section>

        <section id="pair" class="space-y-2">
          <h2 class="font-semibold">Two selects on one form</h2>
          <.search_select
            field={@form[:payer_id]}
            label="Payer"
            search={&Data.search_customers/2}
            lookup={&Data.lookup_customers/1}
          />
          <.search_select
            field={@form[:payee_id]}
            label="Payee"
            search={&Data.search_customers/2}
            lookup={&Data.lookup_customers/1}
          />
        </section>

        <section id="custom-styling" class="space-y-2">
          <h2 class="font-semibold">Custom styling (your own classes)</h2>
          <.search_select
            field={@form[:label_ids]}
            label="Labels"
            placeholder="Add labels…"
            multiple
            search={&Data.search_tags/2}
            lookup={&Data.lookup_tags/1}
            class="brand"
            control_class="rounded-none"
            chip_class="brand-chip"
            option_class="brand-option"
          />
        </section>

        <button type="submit" class="btn btn-primary">Submit</button>
      </.form>

      <dl class="text-sm space-y-1">
        <dt>phx-change count</dt>
        <dd id="change-count">{@change_count}</dd>
        <dt>Last _target</dt>
        <dd id="last-target">{@last_target}</dd>
        <dt>Form params</dt>
        <dd><pre id="form-params">{Jason.encode!(@form.params)}</pre></dd>
        <dt>Submitted</dt>
        <dd><pre id="submitted">{@submitted && Jason.encode!(@submitted)}</pre></dd>
      </dl>
    </Layouts.app>
    """
  end
end
