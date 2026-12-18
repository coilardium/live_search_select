defmodule LiveSearchSelect.Component do
  @moduledoc false
  use Phoenix.LiveComponent

  require Logger

  alias LiveSearchSelect.{Option, Selection, Source}

  @impl true
  def mount(socket) do
    {:ok,
     assign(socket,
       source: nil,
       parent_values: [],
       values: [],
       selected: [],
       term: "",
       page: 0,
       more?: false,
       status: :idle,
       result_count: 0
     )}
  end

  @impl true
  def update(assigns, socket) do
    previous = socket.assigns
    first? = is_nil(previous.source)

    socket =
      socket
      |> configure_stream(first?, assigns.id)
      |> assign(assigns)

    a = socket.assigns

    source =
      Source.new(search: a.search, lookup: a.lookup, options: a.options, params: a.params)

    parent_values = Selection.values(a.value)
    params_changed? = not first? and a.params != previous.params

    # Reconcile only when the parent's value changed since the last render it
    # sent (or params changed), so unrelated parent re-renders never undo a pick.
    {values, selected} =
      if first? or params_changed? or parent_values != previous.parent_values do
        known = if params_changed?, do: [], else: Enum.reject(previous.selected, & &1.missing)
        {parent_values, resolve_selected(source, parent_values, known)}
      else
        {previous.values, previous.selected}
      end

    socket =
      if params_changed?, do: reset_results(cancel_async(socket, :search)), else: socket

    {:ok,
     assign(socket,
       source: source,
       parent_values: parent_values,
       values: values,
       selected: selected
     )}
  end

  @impl true
  def handle_event("open", _params, socket) do
    a = socket.assigns

    cond do
      a.status in [:loading, :loading_more] ->
        {:noreply, socket}

      a.status == :error ->
        {:noreply, start_search(socket, a.term, a.page + 1)}

      a.page == 0 and not too_short?(a.term, a.min_chars) ->
        {:noreply, start_search(socket, a.term, 1)}

      true ->
        {:noreply, socket}
    end
  end

  def handle_event("search", %{"term" => term}, socket) do
    term = String.trim(term)
    socket = socket |> cancel_async(:search) |> reset_results() |> assign(term: term)

    if too_short?(term, socket.assigns.min_chars) do
      {:noreply, assign(socket, status: :too_short)}
    else
      {:noreply, start_search(socket, term, 1)}
    end
  end

  def handle_event("load_more", _params, socket) do
    a = socket.assigns

    if a.more? and a.status == :ready do
      {:noreply, start_search(socket, a.term, a.page + 1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("select", %{"value" => value, "label" => label}, socket)
      when is_binary(value) and value != "" and not socket.assigns.disabled do
    a = socket.assigns

    selected =
      cond do
        not a.multiple -> [%Option{value: value, label: to_string(label)}]
        value in a.values -> a.selected
        true -> a.selected ++ [%Option{value: value, label: to_string(label)}]
      end

    {:noreply, set_selected(socket, selected)}
  end

  def handle_event("select", _params, socket), do: {:noreply, socket}

  def handle_event("remove", %{"value" => value}, socket) when not socket.assigns.disabled do
    {:noreply, set_selected(socket, Enum.reject(socket.assigns.selected, &(&1.value == value)))}
  end

  def handle_event("remove", _params, socket), do: {:noreply, socket}

  def handle_event("clear", _params, socket) when not socket.assigns.disabled,
    do: {:noreply, set_selected(socket, [])}

  def handle_event("clear", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:search, {:ok, {term, page, result}}, socket) do
    a = socket.assigns

    if term == a.term and page == a.page + 1 do
      {:noreply, apply_result(socket, page, result)}
    else
      {:noreply, socket}
    end
  end

  def handle_async(:search, {:exit, {:shutdown, :cancel}}, socket), do: {:noreply, socket}

  def handle_async(:search, {:exit, reason}, socket),
    do: {:noreply, search_failed(socket, reason)}

  # The hook listens for this to fire the form's `input` event after the patch.
  defp set_selected(socket, selected) do
    values = Enum.map(selected, & &1.value)

    if values == socket.assigns.values do
      socket
    else
      socket
      |> assign(selected: selected, values: values)
      |> push_event("lss:changed:#{socket.assigns.id}", %{})
    end
  end

  defp apply_result(socket, _page, {:error, reason}), do: search_failed(socket, reason)

  defp apply_result(socket, page, {:ok, options, more?}) do
    count = if page == 1, do: 0, else: socket.assigns.result_count

    socket
    |> stream(:options, options, reset: page == 1)
    |> assign(page: page, more?: more?, status: :ready, result_count: count + length(options))
  end

  defp search_failed(socket, reason) do
    Logger.error("live_search_select: search failed: " <> inspect(reason, limit: 10))
    assign(socket, status: :error)
  end

  defp start_search(socket, term, page) do
    source = socket.assigns.source
    page_size = socket.assigns.page_size

    socket
    |> cancel_async(:search)
    |> assign(status: if(page == 1, do: :loading, else: :loading_more))
    |> start_async(:search, fn -> {term, page, Source.search(source, term, page, page_size)} end)
  end

  defp reset_results(socket) do
    socket
    |> stream(:options, [], reset: true)
    |> assign(page: 0, more?: false, status: :idle, result_count: 0)
  end

  defp too_short?(term, min_chars), do: term != "" and String.length(term) < min_chars

  defp configure_stream(socket, false, _id), do: socket

  defp configure_stream(socket, true, id) do
    socket
    |> stream_configure(:options, dom_id: &option_dom_id(id, &1.value))
    |> stream(:options, [])
  end

  defp resolve_selected(source, values, known) do
    known = Map.new(known, &{&1.value, &1})
    unknown = Enum.reject(values, &Map.has_key?(known, &1))
    found = if unknown == [], do: [], else: Source.lookup(source, unknown)
    all = Map.merge(known, Map.new(found, &{&1.value, &1}))

    Enum.map(values, &Map.get(all, &1, Option.missing(&1)))
  end

  @doc false
  def option_dom_id(id, value), do: "#{id}-opt-#{Base.url_encode64(value, padding: false)}"

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:selected_values, Enum.map(assigns.selected, & &1.value))
      |> assign(:loading?, assigns.status in [:loading, :loading_more])

    ~H"""
    <div
      id={@id}
      class={["lss-root", @class]}
      phx-target={@myself}
      phx-hook=".SearchSelect"
      data-debounce={@debounce}
      data-min-chars={@min_chars}
      data-multiple={to_string(@multiple)}
      data-selected-values={Phoenix.json_library().encode!(@selected_values)}
      data-loading={@loading?}
      data-invalid={@errors != []}
      data-disabled={@disabled}
    >
      <script :type={Phoenix.LiveView.ColocatedHook} name=".SearchSelect">
        // Client side of LiveSearchSelect. The server owns options and the
        // selection; this hook owns open/closed state, the active option,
        // debounce, keyboard, infinite-scroll detection and telling the
        // parent form that the selection changed.
        export default {
          mounted() {
            this.input = this.el.querySelector(".lss-input")
            this.dropdown = this.el.querySelector(".lss-dropdown")
            this.timer = null
            this.blurTimer = null
            // True from focusing the search box until focus really leaves it.
            this.inBox = document.activeElement === this.input
            this.activeId = null
            this.lastTerm = ""
            this.resetOnOpen = false
            this.dirty = false
            this.sentinel = null
            this.sentinelVisible = false
            this.retryPending = false
            this.cleanups = []

            const on = (target, type, fun, opts) => {
              target.addEventListener(type, fun, opts)
              this.cleanups.push(() => target.removeEventListener(type, fun, opts))
            }

            on(this.input, "input", e => this.onInput(e))
            // The search box is not a form field: keep its events from the form.
            on(this.input, "change", e => e.stopPropagation())
            on(this.input, "focus", () => this.onFocus())
            on(this.input, "click", () => this.isOpen() || this.open())
            on(this.input, "keydown", e => this.onKeydown(e))
            on(this.el, "mousedown", e => this.onMousedown(e))
            on(this.el, "click", e => this.onClick(e))
            on(this.el, "mousemove", e => this.onMousemove(e))
            on(this.el, "focusout", e => this.onFocusout(e))
            on(this.el, "scroll", e => this.onScroll(e), true)
            on(document, "mousedown", e => this.el.contains(e.target) || this.close())
            // Backstop for a focus loss that fired no focusout (see onFocus).
            on(document, "focusin", e => {
              if (!this.inBox || this.el.contains(e.target)) return
              this.inBox = false
              this.close()
              this.restoreLabel()
            })

            this.handleEvent(`lss:changed:${this.el.id}`, () => this.notifyForm())

            this.observer = null
            this.observerRoot = undefined
            this.lockObserver = null

            this.refresh()
          },

          updated() {
            this.refresh()
          },

          destroyed() {
            clearTimeout(this.timer)
            clearTimeout(this.blurTimer)
            if (this.observer) this.observer.disconnect()
            if (this.lockObserver) this.lockObserver.disconnect()
            this.cleanups.forEach(fun => fun())
          },

          // ---- state helpers ----

          push(event, payload) {
            this.pushEventTo(this.el, event, payload || {})
          },

          isOpen() {
            return this.el.hasAttribute("data-open")
          },

          isDisabled() {
            return this.el.hasAttribute("data-disabled")
          },

          isMultiple() {
            return this.el.dataset.multiple === "true"
          },

          debounce() {
            const ms = parseInt(this.el.dataset.debounce, 10)
            return isNaN(ms) ? 300 : ms
          },

          statusIs(status) {
            const el = this.el.querySelector(".lss-status")
            return !!el && el.dataset.status === status
          },

          options() {
            return Array.from(this.el.querySelectorAll(".lss-option:not([data-disabled])"))
          },

          activeOption() {
            return this.activeId ? document.getElementById(this.activeId) : null
          },

          selectedLabel() {
            const span = this.el.querySelector(".lss-value")
            return span ? span.textContent.trim() : ""
          },

          // ---- open / close ----

          open(load = true) {
            if (this.isOpen() || this.isDisabled()) return
            this.js().setAttribute(this.el, "data-open", "")
            this.js().setAttribute(this.input, "aria-expanded", "true")
            this.js().removeAttribute(this.dropdown, "hidden")

            if (!load) return
            if (this.resetOnOpen) {
              this.resetOnOpen = false
              this.search("")
            } else {
              this.push("open")
              if (this.sentinelVisible) this.push("load_more")
            }
          },

          close() {
            if (!this.isOpen()) return
            this.js().removeAttribute(this.el, "data-open")
            this.js().setAttribute(this.input, "aria-expanded", "false")
            this.js().setAttribute(this.dropdown, "hidden", "")
            this.clearActive()
          },

          // ---- searching / paging ----

          search(text) {
            clearTimeout(this.timer)
            this.timer = null
            this.lastTerm = text.trim()
            this.clearActive()
            this.push("search", {term: text})
          },

          // Text to retry with: in single mode the box shows the chosen label
          // until the user types, so fall back to the last term sent.
          currentText() {
            return !this.isMultiple() && !this.dirty ? this.lastTerm : this.input.value
          },

          retry() {
            if (this.retryPending) return
            this.retryPending = true
            this.search(this.currentText())
          },

          loadMoreOrRetry() {
            if (this.statusIs("error")) {
              this.retry()
            } else if (this.el.querySelector("[data-lss-sentinel]")) {
              this.push("load_more")
            }
          },

          // ---- active option ----

          setActive(opt, scroll = true) {
            const prev = this.activeOption()
            if (prev && prev !== opt) prev.removeAttribute("data-active")
            opt.setAttribute("data-active", "")
            this.activeId = opt.id
            this.js().setAttribute(this.input, "aria-activedescendant", opt.id)
            if (scroll) opt.scrollIntoView({block: "nearest"})
          },

          clearActive() {
            const prev = this.activeOption()
            if (prev) prev.removeAttribute("data-active")
            if (this.activeId !== null) {
              this.activeId = null
              this.js().removeAttribute(this.input, "aria-activedescendant")
            }
          },

          move(delta) {
            const opts = this.options()
            if (opts.length === 0) return this.loadMoreOrRetry()

            const idx = opts.indexOf(this.activeOption())
            if (idx === -1) return this.setActive(delta > 0 ? opts[0] : opts[opts.length - 1])

            const next = idx + delta
            if (next >= opts.length) return this.loadMoreOrRetry()
            this.setActive(opts[Math.max(next, 0)])
          },

          // ---- picking ----

          pick(opt) {
            if (!opt || opt.hasAttribute("data-disabled") || this.isDisabled()) return
            this.push("select", {value: opt.dataset.value, label: opt.dataset.label})

            if (this.isMultiple()) {
              this.dirty = false
              this.input.value = ""
              if (this.lastTerm !== "" || this.timer) this.search("")
            } else {
              clearTimeout(this.timer)
              this.timer = null
              this.dirty = false
              this.input.value = opt.dataset.label
              this.resetOnOpen = this.lastTerm !== ""
              this.close()
            }
          },

          // Single mode: put the chosen label back after typing without a pick.
          restoreLabel() {
            if (this.isMultiple() || !this.dirty) return
            clearTimeout(this.timer)
            this.timer = null
            this.dirty = false
            this.input.value = this.selectedLabel()
            this.resetOnOpen = this.lastTerm !== ""
          },

          removeLastChip() {
            const chips = this.el.querySelectorAll(".lss-chip")
            const last = chips[chips.length - 1]
            if (last) this.push("remove", {value: last.dataset.value})
          },

          // Fire the form's phx-change from the hidden input. While another
          // push from this hook is in flight LiveView holds the patch back
          // (the root carries data-phx-ref-lock), so wait for it to land or
          // the form would serialize the old hidden inputs.
          notifyForm() {
            const fire = () => {
              const hidden = this.el.querySelector('input[type="hidden"]')
              if (hidden) hidden.dispatchEvent(new Event("input", {bubbles: true}))
            }
            if (!this.el.hasAttribute("data-phx-ref-lock")) return fire()
            if (this.lockObserver) this.lockObserver.disconnect()
            this.lockObserver = new MutationObserver(() => {
              if (this.el.hasAttribute("data-phx-ref-lock")) return
              this.lockObserver.disconnect()
              this.lockObserver = null
              fire()
            })
            this.lockObserver.observe(this.el, {
              attributes: true,
              attributeFilter: ["data-phx-ref-lock"]
            })
          },

          // ---- DOM events ----

          onInput(e) {
            e.stopPropagation()
            if (this.isDisabled()) return
            this.dirty = true
            this.open(false)
            clearTimeout(this.timer)
            this.timer = setTimeout(() => {
              this.timer = null
              this.search(this.input.value)
            }, this.debounce())
          },

          onFocus() {
            if (this.blurTimer) {
              // Focus restored by a patch, not a new visit: keep the state.
              clearTimeout(this.blurTimer)
              this.blurTimer = null
              return
            }
            // Firefox moves a focused input during a patch without any
            // blur/focusout, then LiveView focuses it again: that is still
            // the same visit, so keep the state (e.g. closed after a pick).
            if (this.inBox) return
            this.inBox = true
            if (this.isDisabled()) return
            if (!this.isMultiple() && !this.dirty) this.input.select()
            this.open()
          },

          onKeydown(e) {
            if (this.isDisabled()) return

            switch (e.key) {
              case "ArrowDown":
                e.preventDefault()
                return this.isOpen() ? this.move(1) : this.open()
              case "ArrowUp":
                e.preventDefault()
                return this.isOpen() ? this.move(-1) : this.open()
              case "Home":
              case "End": {
                const opts = this.options()
                if (!this.isOpen() || opts.length === 0) return
                e.preventDefault()
                return this.setActive(e.key === "Home" ? opts[0] : opts[opts.length - 1])
              }
              case "Enter":
                // Keep Enter from submitting the form while the list is open.
                if (!this.isOpen()) return
                e.preventDefault()
                return this.pick(this.activeOption())
              case "Escape":
                if (!this.isOpen()) return
                e.preventDefault()
                return this.close()
              case "Tab":
                return this.close()
              case "Backspace":
                if (this.isMultiple() && this.input.value === "") this.removeLastChip()
                return
            }
          },

          // Keep focus in the search box when clicking the list or the toggle.
          onMousedown(e) {
            if (e.target.closest(".lss-dropdown, .lss-toggle")) e.preventDefault()
          },

          onClick(e) {
            if (this.isDisabled()) return

            if (e.target.closest(".lss-toggle")) {
              if (this.isOpen()) {
                this.close()
                this.restoreLabel()
              } else if (document.activeElement === this.input) {
                this.open()
              } else {
                this.input.focus()
              }
              return
            }

            const opt = e.target.closest(".lss-option")
            if (opt && this.el.contains(opt)) this.pick(opt)
          },

          onMousemove(e) {
            const opt = e.target.closest(".lss-option:not([data-disabled])")
            if (opt && opt.id !== this.activeId) this.setActive(opt, false)
          },

          // A LiveView patch that moves the input (e.g. inserting the value
          // before it) blurs and refocuses it in the same task, so decide
          // after the task whether focus really left.
          onFocusout(e) {
            if (e.relatedTarget && this.el.contains(e.relatedTarget)) return
            clearTimeout(this.blurTimer)
            this.blurTimer = setTimeout(() => {
              this.blurTimer = null
              if (this.el.contains(document.activeElement)) return
              this.inBox = false
              this.close()
              this.restoreLabel()
            }, 0)
          },

          // A failed page can be retried by scrolling to the end of the list.
          onScroll(e) {
            const box = e.target
            if (!(box instanceof Element) || !this.el.contains(box)) return
            const atEnd = box.scrollTop + box.clientHeight >= box.scrollHeight - 4
            if (!atEnd || !this.isOpen()) return
            if (this.statusIs("error")) {
              this.retry()
            } else if (this.el.querySelector("[data-lss-sentinel]")) {
              this.push("load_more")
            }
          },

          // The sentinel's nearest scrolling ancestor inside the component
          // (the dropdown under the default theme); null means the viewport.
          scrollParent(el) {
            for (let node = el.parentElement; node && node !== this.el; node = node.parentElement) {
              const overflow = getComputedStyle(node).overflowY
              if (overflow === "auto" || overflow === "scroll") return node
            }
            return null
          },

          observe(sentinel) {
            const root = this.scrollParent(sentinel)
            if (!this.observer || root !== this.observerRoot) {
              if (this.observer) this.observer.disconnect()
              this.observerRoot = root
              this.observer = new IntersectionObserver(entries => {
                entries.forEach(entry => {
                  if (entry.target !== this.sentinel) return
                  this.sentinelVisible = entry.isIntersecting
                  if (this.sentinelVisible && this.isOpen()) this.push("load_more")
                })
              }, {root})
            }
            this.observer.observe(sentinel)
          },

          // ---- after every server patch ----

          refresh() {
            const selected = new Set(JSON.parse(this.el.dataset.selectedValues || "[]"))

            // Streamed options keep the selection they were rendered with.
            this.el.querySelectorAll(".lss-option").forEach(opt => {
              const isSelected = selected.has(opt.dataset.value)
              opt.setAttribute("aria-selected", String(isSelected))
              opt.toggleAttribute("data-selected", isSelected)
            })

            const active = this.activeOption()
            if (active) {
              active.setAttribute("data-active", "")
            } else if (this.activeId !== null) {
              this.clearActive()
            }

            // Single mode shows the chosen label in the search box itself.
            if (!this.isMultiple()) {
              this.el.querySelectorAll(".lss-value").forEach(span => (span.hidden = true))
              if (this.el.querySelector(".lss-value[data-missing]")) {
                this.js().setAttribute(this.input, "data-missing", "")
              } else {
                this.js().removeAttribute(this.input, "data-missing")
              }
              const label = this.selectedLabel()
              if (!this.dirty && this.input.value !== label) this.input.value = label
            }

            const sentinel = this.el.querySelector("[data-lss-sentinel]")
            if (sentinel !== this.sentinel) {
              if (this.sentinel && this.observer) this.observer.unobserve(this.sentinel)
              this.sentinel = sentinel
              this.sentinelVisible = false
              if (sentinel) this.observe(sentinel)
            }

            if (!this.statusIs("error")) this.retryPending = false
            if (this.isDisabled()) this.close()
          }
        }
      </script>
      <label :if={@label} for={"#{@id}-input"} class="lss-label">{@label}</label>
      <div class={["lss-control", @control_class]}>
        <span
          :for={opt <- @selected}
          :if={@multiple}
          class={["lss-chip", @chip_class]}
          data-value={opt.value}
          data-missing={opt.missing}
        >
          <span class="lss-chip-label">{opt.label}</span>
          <button
            type="button"
            class="lss-chip-remove"
            phx-click="remove"
            phx-target={@myself}
            value={opt.value}
            aria-label={"Remove #{opt.label}"}
            disabled={@disabled}
          >
            <.icon name={:x} />
          </button>
        </span>
        <span
          :for={opt <- @selected}
          :if={not @multiple}
          class="lss-value"
          data-value={opt.value}
          data-missing={opt.missing}
        >
          {opt.label}
        </span>
        <input
          type="text"
          id={"#{@id}-input"}
          class={["lss-input", @input_class]}
          role="combobox"
          aria-expanded="false"
          aria-controls={"#{@id}-listbox"}
          aria-autocomplete="list"
          aria-required={to_string(@required)}
          aria-invalid={to_string(@errors != [])}
          autocomplete="off"
          placeholder={@placeholder}
          disabled={@disabled}
        />
        <button
          :if={@selected != [] and not @required and not @disabled}
          type="button"
          class="lss-clear"
          phx-click="clear"
          phx-target={@myself}
          aria-label="Clear"
        >
          <.icon name={:x} />
        </button>
        <button
          type="button"
          class="lss-toggle"
          tabindex="-1"
          aria-label="Toggle options"
          disabled={@disabled}
        >
          <.icon name={:chevron} />
        </button>
        <input
          :for={{name, value} <- Selection.hidden_inputs(@name, @selected_values, @multiple)}
          type="hidden"
          name={name}
          value={value}
          disabled={@disabled}
        />
      </div>
      <%!-- Hidden until opened, so the field works with no CSS at all; the hook
           toggles `hidden` with sticky JS commands. --%>
      <div class={["lss-dropdown", @dropdown_class]} hidden>
        <ul
          id={"#{@id}-listbox"}
          role="listbox"
          aria-multiselectable={@multiple && "true"}
          aria-busy={to_string(@loading?)}
          phx-update="stream"
        >
          <.render_option
            :for={{dom_id, option} <- @streams.options}
            dom_id={dom_id}
            option={option}
            option_class={@option_class}
            selected_values={@selected_values}
          />
        </ul>
        <div
          :if={@more? and @status == :ready}
          id={"#{@id}-sentinel"}
          data-lss-sentinel
          aria-hidden="true"
        >
        </div>
        <div
          id={"#{@id}-status"}
          class="lss-status"
          role="status"
          aria-live="polite"
          data-status={@status}
        >
          {status_text(@status, @result_count, @min_chars)}
        </div>
      </div>
      <%= for msg <- @errors do %>
        <p :if={@error == []} class="lss-error">{msg}</p>
        {render_slot(@error, msg)}
      <% end %>
    </div>
    """
  end

  @doc false
  attr(:dom_id, :string, required: true)
  attr(:option, Option, required: true)
  attr(:option_class, :any, default: nil)
  attr(:selected_values, :list, default: [])

  def render_option(assigns) do
    assigns = assign(assigns, :selected?, assigns.option.value in assigns.selected_values)

    ~H"""
    <li
      id={@dom_id}
      role="option"
      class={["lss-option", @option_class]}
      aria-selected={to_string(@selected?)}
      aria-disabled={@option.disabled && "true"}
      data-value={@option.value}
      data-label={@option.label}
      data-selected={@selected?}
      data-disabled={@option.disabled}
    >
      {@option.label}
      <span :if={@option.hint} class="lss-option-hint">{@option.hint}</span>
    </li>
    """
  end

  # Inline SVG icons: no icon dependency, and they follow `color` and font size.
  attr(:name, :atom, values: [:x, :chevron])

  defp icon(%{name: :x} = assigns) do
    ~H"""
    <svg
      class="lss-icon"
      viewBox="0 0 16 16"
      width="1em"
      height="1em"
      aria-hidden="true"
      focusable="false"
    >
      <path
        d="M4 4l8 8M12 4l-8 8"
        fill="none"
        stroke="currentColor"
        stroke-width="1.75"
        stroke-linecap="round"
      />
    </svg>
    """
  end

  defp icon(%{name: :chevron} = assigns) do
    ~H"""
    <svg
      class="lss-icon"
      viewBox="0 0 16 16"
      width="1em"
      height="1em"
      aria-hidden="true"
      focusable="false"
    >
      <path
        d="M4 6l4 4 4-4"
        fill="none"
        stroke="currentColor"
        stroke-width="1.75"
        stroke-linecap="round"
        stroke-linejoin="round"
      />
    </svg>
    """
  end

  defp status_text(:loading, _, _), do: "Loading…"
  defp status_text(:loading_more, _, _), do: "Loading more…"
  defp status_text(:error, _, _), do: "Search failed"
  defp status_text(:too_short, _, n), do: "Type at least #{n} characters"
  defp status_text(:ready, 0, _), do: "No results"
  defp status_text(:ready, n, _), do: "#{n} results"
  defp status_text(:idle, _, _), do: ""
end
