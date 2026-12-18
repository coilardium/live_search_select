defmodule LiveSearchSelect.SearchTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias LiveSearchSelect.Test.{FormLive, People}

  @endpoint LiveSearchSelect.Test.Endpoint

  defp mount_form(session \\ %{}) do
    session = Map.put_new(session, "test_pid", self())
    {:ok, view, _html} = live_isolated(build_conn(), FormLive, session: session)
    view
  end

  defp fire(view, event, payload \\ %{}) do
    view |> element("#customer-lss") |> render_hook(event, payload)
  end

  defp doc(view), do: view |> render() |> LazyHTML.from_fragment()
  defp one(view, selector), do: view |> doc() |> LazyHTML.query(selector)
  defp count(view, selector), do: view |> one(selector) |> Enum.count()
  defp text(view, selector), do: view |> one(selector) |> LazyHTML.text() |> String.trim()

  defp labels(view),
    do: view |> one("#customer-lss .lss-option") |> LazyHTML.attribute("data-label")

  defp pages(acc \\ []) do
    receive do
      {:lss_search, term, %{page: page}} -> pages([{term, page} | acc])
    after
      50 -> Enum.reverse(acc)
    end
  end

  describe "open" do
    test "loads the first page with a sentinel and a count announcement" do
      view = mount_form()
      fire(view, "open")
      render_async(view)

      assert count(view, "#customer-lss .lss-option") == 20
      assert count(view, "#customer-lss [data-lss-sentinel]") == 1
      assert text(view, "#customer-lss-status") == "20 results"
    end

    test "renders hint, disabled state, data-value and data-label" do
      view = mount_form()
      fire(view, "open")
      render_async(view)

      options = one(view, "#customer-lss .lss-option")
      assert Enum.all?(LazyHTML.attribute(options, "data-value"), &(&1 != ""))
      assert Enum.all?(LazyHTML.attribute(options, "data-label"), &(&1 != ""))
    end

    test "hint and disabled options" do
      html =
        Phoenix.LiveViewTest.render_component(
          &LiveSearchSelect.Component.render_option/1,
          dom_id: "x",
          option: %LiveSearchSelect.Option{value: "1", label: "One", hint: "h", disabled: true}
        )

      doc = LazyHTML.from_fragment(html)
      assert LazyHTML.query(doc, ".lss-option-hint") |> LazyHTML.text() == "h"
      assert doc |> LazyHTML.query("li") |> LazyHTML.attribute("aria-disabled") == ["true"]
      assert doc |> LazyHTML.query("li") |> LazyHTML.attribute("data-disabled") != []
    end

    test "opening twice does not reload" do
      view = mount_form()
      fire(view, "open")
      render_async(view)
      fire(view, "open")
      render_async(view)

      assert pages() == [{"", 1}]
    end
  end

  describe "search" do
    test "replaces the list with matches only" do
      view = mount_form()
      fire(view, "open")
      render_async(view)
      fire(view, "search", %{"term" => "jo"})
      render_async(view)

      {expected, _} = People.search("jo", %{page: 1, page_size: 20})
      assert labels(view) == Enum.map(expected, & &1.label)
    end

    test "whitespace-only behaves like an empty term" do
      view = mount_form()
      fire(view, "search", %{"term" => "   "})
      render_async(view)

      assert count(view, "#customer-lss .lss-option") == 20
      assert [{"", 1}] = pages()
    end

    test "unicode and regex-like terms do not crash" do
      view = mount_form()

      fire(view, "search", %{"term" => "Ñ"})
      render_async(view)
      assert labels(view) == ["Ñandú Banda"]

      fire(view, "search", %{"term" => ".*("})
      render_async(view)
      assert count(view, "#customer-lss .lss-option") == 0
      assert text(view, "#customer-lss-status") == "No results"
    end

    test "a slow earlier search never replaces a newer one" do
      view = mount_form(%{"customer_search" => "slow"})
      fire(view, "search", %{"term" => "a"})
      fire(view, "search", %{"term" => "an"})
      render_async(view, 2000)

      {expected, _} = People.search("an", %{page: 1, page_size: 20})
      assert labels(view) == Enum.map(expected, & &1.label)
    end
  end

  describe "load_more" do
    test "appends pages until there is no more" do
      view = mount_form()
      fire(view, "open")
      render_async(view)

      fire(view, "load_more")
      render_async(view)
      assert count(view, "#customer-lss .lss-option") == 40
      assert count(view, "#customer-lss [data-lss-sentinel]") == 1

      fire(view, "load_more")
      render_async(view)
      assert count(view, "#customer-lss .lss-option") == 55
      assert count(view, "#customer-lss [data-lss-sentinel]") == 0

      fire(view, "load_more")
      render_async(view)
      assert count(view, "#customer-lss .lss-option") == 55
      assert pages() == [{"", 1}, {"", 2}, {"", 3}]
    end

    test "two load_more events fetch the next page once" do
      view = mount_form(%{"customer_search" => "slow"})
      fire(view, "open")
      render_async(view, 2000)

      fire(view, "load_more")
      fire(view, "load_more")
      render_async(view, 2000)

      assert count(view, "#customer-lss .lss-option") == 40
      assert pages() == [{"", 1}, {"", 2}]
    end
  end

  describe "min_chars" do
    test "a short term does not search and asks for more characters" do
      view = mount_form(%{"min_chars" => 2})
      fire(view, "search", %{"term" => "a"})
      render_async(view)

      refute_receive {:lss_search, _, _}, 100
      assert count(view, "#customer-lss .lss-option") == 0
      assert text(view, "#customer-lss-status") == "Type at least 2 characters"

      fire(view, "search", %{"term" => "an"})
      render_async(view)
      assert_receive {:lss_search, "an", _}
    end
  end

  describe "failures" do
    test "shows an error line, stops loading, logs, and accepts a new search" do
      view = mount_form(%{"customer_search" => "failing"})

      log =
        capture_log(fn ->
          fire(view, "search", %{"term" => "x"})
          render_async(view)
        end)

      assert log =~ "search failed"
      assert text(view, "#customer-lss-status") == "Search failed"
      assert doc(view) |> LazyHTML.query("#customer-lss[data-loading]") |> Enum.count() == 0

      capture_log(fn ->
        fire(view, "search", %{"term" => "y"})
        render_async(view)
        assert_receive {:lss_search, "y", _}
      end)

      assert text(view, "#customer-lss-status") == "Search failed"
    end
  end

  describe "params" do
    test "a params change resets the list; the next open reloads with the new params" do
      view = mount_form(%{"scope" => "a", "customer_id" => 2})
      fire(view, "open")
      render_async(view)
      assert_receive {:lss_search, "", %{page: 1, params: "a"}}
      assert count(view, "#customer-lss .lss-option") == 20

      render_hook(view, "set_scope", %{"scope" => "b"})
      assert count(view, "#customer-lss .lss-option") == 0
      assert one(view, "#customer-lss .lss-value") |> LazyHTML.text() =~ "Chola"

      fire(view, "open")
      render_async(view)
      assert_receive {:lss_search, "", %{page: 1, params: "b"}}
      assert count(view, "#customer-lss .lss-option") == 20
    end
  end

  describe "stale result guard" do
    alias LiveSearchSelect.{Component, Option}

    defp socket(term, page) do
      %Phoenix.LiveView.Socket{
        assigns: %{
          __changed__: %{},
          term: term,
          page: page,
          status: :loading,
          more?: false,
          result_count: 0
        }
      }
    end

    @opt %Option{value: "1", label: "One"}

    test "a result for a stale term is dropped" do
      socket = socket("ab", 0)
      result = {"a", 1, {:ok, [@opt], false}}

      assert {:noreply, ^socket} = Component.handle_async(:search, {:ok, result}, socket)
    end

    test "a result for the wrong page is dropped" do
      socket = socket("ab", 1)
      result = {"ab", 3, {:ok, [@opt], false}}

      assert {:noreply, ^socket} = Component.handle_async(:search, {:ok, result}, socket)
    end

    test "positive control: a matching term and page is applied" do
      socket = socket("ab", 1)
      result = {"ab", 2, {:error, :boom}}

      capture_log(fn ->
        assert {:noreply, applied} = Component.handle_async(:search, {:ok, result}, socket)
        assert applied.assigns.status == :error
      end)
    end
  end
end
