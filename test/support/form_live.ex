defmodule LiveSearchSelect.Test.Person do
  @moduledoc false
  use Ecto.Schema
  import Ecto.Changeset

  embedded_schema do
    field(:customer_id, :id)
    field(:tag_ids, {:array, :id}, default: [])
  end

  def changeset(person, params, required? \\ false) do
    person
    |> cast(params, [:customer_id, :tag_ids])
    |> then(&if(required?, do: validate_required(&1, [:customer_id]), else: &1))
  end
end

defmodule LiveSearchSelect.Test.FormLive do
  @moduledoc false
  use Phoenix.LiveView

  alias LiveSearchSelect.Test.{People, Person}

  @impl true
  def mount(_params, session, socket) do
    person = %Person{
      customer_id: session["customer_id"],
      tag_ids: session["tag_ids"] || []
    }

    {:ok,
     socket
     |> assign(:person, person)
     |> assign(:last_params, nil)
     |> assign(:saved, nil)
     |> assign(:tick, 0)
     |> assign(:save_result, nil)
     |> assign(:required, session["required"] == true)
     |> assign(:disabled, session["disabled"] == true)
     |> assign(:custom_error, session["custom_error"] == true)
     |> assign(:label, session["label"])
     |> assign(:class, session["class"])
     |> assign(:input_class, session["input_class"])
     |> assign(:option_class, session["option_class"])
     |> assign(:min_chars, session["min_chars"] || 0)
     |> assign(:scope, session["scope"])
     |> assign_source(session["customer_search"] || "function", session["test_pid"])
     |> assign_form(Person.changeset(person, %{}, session["required"] == true))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.form for={@form} id="person-form" phx-change="validate" phx-submit="save">
      <LiveSearchSelect.search_select
        id="customer-lss"
        field={@form[:customer_id]}
        label={@label}
        placeholder="Search customers"
        search={@customer_search}
        lookup={@customer_lookup}
        options={@customer_options}
        required={@required}
        disabled={@disabled}
        class={@class}
        input_class={@input_class}
        option_class={@option_class}
        min_chars={@min_chars}
        params={@scope}
      >
        <:error :let={msg} :if={@custom_error}>
          <span class="custom-error">Oops: {msg}</span>
        </:error>
      </LiveSearchSelect.search_select>
      <LiveSearchSelect.search_select
        id="tags-lss"
        field={@form[:tag_ids]}
        multiple
        search={&People.search/2}
        lookup={&People.lookup/1}
        disabled={@disabled}
      />
      <button type="submit">Save</button>
    </.form>
    <span id="tick">{@tick}</span>
    <pre id="saved">{inspect(@saved)}</pre>
    <pre id="params">{inspect(@last_params)}</pre>
    <pre id="result">{inspect(@save_result)}</pre>
    """
  end

  @impl true
  def handle_event("validate", params, socket) do
    params = Map.get(params, "person", %{})
    changeset = socket |> build_changeset(params) |> Map.put(:action, :validate)

    {:noreply, socket |> assign(:last_params, params) |> assign_form(changeset)}
  end

  def handle_event("save", params, socket) do
    params = Map.get(params, "person", %{})
    changeset = build_changeset(socket, params)

    {:noreply,
     socket
     |> assign(:last_params, params)
     |> assign(:saved, Ecto.Changeset.apply_changes(changeset))
     |> assign(:save_result, %{valid?: changeset.valid?, errors: changeset.errors})
     |> assign_form(changeset)}
  end

  def handle_event("set_scope", %{"scope" => scope}, socket),
    do: {:noreply, assign(socket, :scope, scope)}

  # Fresh, empty form (parent reset).
  def handle_event("reset", _params, socket) do
    person = %Person{}

    {:noreply,
     socket |> assign(:person, person) |> assign_form(Person.changeset(person, %{}, false))}
  end

  def handle_event("set_customer", %{"id" => id}, socket) do
    person = %{socket.assigns.person | customer_id: id}

    {:noreply,
     socket |> assign(:person, person) |> assign_form(Person.changeset(person, %{}, false))}
  end

  # Unrelated re-render: bumps an assign and changes the label, so the select
  # component gets `update/2` again while the form value is unchanged.
  def handle_event("rerender", _params, socket) do
    tick = socket.assigns.tick + 1
    {:noreply, socket |> assign(:tick, tick) |> assign(:label, "Rerender #{tick}")}
  end

  defp build_changeset(socket, params),
    do: Person.changeset(socket.assigns.person, params, socket.assigns.required)

  # "function" (default) uses People.search/2 + lookup/1; "static" uses a plain options list;
  # "slow" / "failing" use the slow / raising search functions. With a test pid, every
  # search call sends `{:lss_search, term, opts}` to it before delegating.
  defp assign_source(socket, "static", _pid) do
    options = Enum.map(People.all(), &{&1.name, &1.id})

    assign(socket, customer_search: nil, customer_lookup: nil, customer_options: options)
  end

  defp assign_source(socket, kind, pid) do
    base =
      case kind do
        "slow" -> &People.slow_search/2
        "failing" -> &People.failing_search/2
        _ -> &People.search/2
      end

    search =
      if is_pid(pid) do
        fn term, opts ->
          send(pid, {:lss_search, term, opts})
          base.(term, opts)
        end
      else
        base
      end

    assign(socket,
      customer_search: search,
      customer_lookup: &People.lookup/1,
      customer_options: nil
    )
  end

  defp assign_form(socket, changeset) do
    assign(socket, :form, to_form(changeset, as: :person))
  end
end
