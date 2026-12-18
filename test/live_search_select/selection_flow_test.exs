defmodule LiveSearchSelect.SelectionFlowTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias LiveSearchSelect.Test.{FormLive, People}

  @endpoint LiveSearchSelect.Test.Endpoint

  defp mount_form(session \\ %{}) do
    {:ok, view, _html} = live_isolated(build_conn(), FormLive, session: session)
    view
  end

  defp pick(view, id, value, label \\ "x"),
    do: view |> element("##{id}") |> render_hook("select", %{"value" => value, "label" => label})

  defp fire(view, id, event, payload \\ %{}),
    do: view |> element("##{id}") |> render_hook(event, payload)

  defp doc(view), do: view |> render() |> LazyHTML.from_fragment()
  defp one(view, selector), do: view |> doc() |> LazyHTML.query(selector)

  defp hidden(view, id),
    do: view |> one("##{id} input[type=hidden]") |> LazyHTML.attribute("value")

  defp text(view, selector), do: view |> one(selector) |> LazyHTML.text() |> String.trim()
  defp saved(view), do: text(view, "#saved")
  defp submit(view), do: view |> form("#person-form") |> render_submit()
  defp name(id), do: People.lookup([id]) |> hd() |> Map.fetch!(:label)

  describe "single select" do
    test "sets the hidden input, shows the label and round-trips through submit" do
      view = mount_form()
      pick(view, "customer-lss", "5", name(5))
      assert_push_event(view, "lss:changed:customer-lss", %{})

      assert hidden(view, "customer-lss") == ["5"]
      assert text(view, "#customer-lss .lss-value") == name(5)

      submit(view)
      assert saved(view) =~ "customer_id: 5"
    end

    test "choosing another value replaces the selection" do
      view = mount_form(%{"customer_id" => 3})
      pick(view, "customer-lss", "5")
      assert hidden(view, "customer-lss") == ["5"]
      assert one(view, "#customer-lss .lss-value") |> Enum.count() == 1
    end

    test "empty value is ignored" do
      view = mount_form(%{"customer_id" => 3})
      pick(view, "customer-lss", "")
      assert hidden(view, "customer-lss") == ["3"]
    end

    test "clear empties the selection and pushes the change event" do
      view = mount_form(%{"customer_id" => 3})
      fire(view, "customer-lss", "clear")
      assert_push_event(view, "lss:changed:customer-lss", %{})
      assert hidden(view, "customer-lss") == [""]
    end

    test "integer field value matches the string option value (no missing chip)" do
      view = mount_form(%{"customer_id" => 42})
      assert one(view, "#customer-lss [data-missing]") |> Enum.count() == 0
      assert text(view, "#customer-lss .lss-value") == name(42)

      pick(view, "customer-lss", "42")
      assert hidden(view, "customer-lss") == ["42"]
      assert one(view, "#customer-lss .lss-value") |> Enum.count() == 1
    end
  end

  describe "multiple select" do
    test "append without duplicates, remove, clear, and submit" do
      view = mount_form()

      pick(view, "tags-lss", "1")
      assert_push_event(view, "lss:changed:tags-lss", %{})
      pick(view, "tags-lss", "2")
      pick(view, "tags-lss", "1")
      assert hidden(view, "tags-lss") == ["1", "2"]

      submit(view)
      assert saved(view) =~ "tag_ids: [1, 2]"

      fire(view, "tags-lss", "remove", %{"value" => "1"})
      assert_push_event(view, "lss:changed:tags-lss", %{})
      assert hidden(view, "tags-lss") == ["2"]

      fire(view, "tags-lss", "clear")
      assert_push_event(view, "lss:changed:tags-lss", %{})
      assert hidden(view, "tags-lss") == [""]
    end

    test "clicking a chip's remove button removes that chip" do
      view = mount_form(%{"tag_ids" => [1, 2]})
      button = ~s(#tags-lss .lss-chip[data-value="1"] .lss-chip-remove)

      # Browsers send a clicked button's own `value` attribute as the click's
      # "value", overriding phx-value-value (LiveViewTest does not mimic this),
      # so the button itself must carry the chip's value.
      assert view |> one(button) |> LazyHTML.attribute("value") == ["1"]

      view |> element(button) |> render_click()

      assert_push_event(view, "lss:changed:tags-lss", %{})
      assert hidden(view, "tags-lss") == ["2"]
    end

    test "clearing then submitting casts to an empty list without errors" do
      view = mount_form(%{"tag_ids" => [1, 2]})
      assert hidden(view, "tags-lss") == ["1", "2"]

      fire(view, "tags-lss", "clear")
      submit(view)

      assert text(view, "#params") =~ ~s("tag_ids" => "")
      assert text(view, "#result") == "%{errors: [], valid?: true}"
      assert saved(view) =~ "tag_ids: []"
    end

    test "no-op changes push no event" do
      view = mount_form(%{"customer_id" => 3, "tag_ids" => [1]})

      pick(view, "tags-lss", "1")
      refute_push_event(view, "lss:changed:tags-lss", %{})
      fire(view, "tags-lss", "remove", %{"value" => "9"})
      refute_push_event(view, "lss:changed:tags-lss", %{})
      pick(view, "customer-lss", "3")
      refute_push_event(view, "lss:changed:customer-lss", %{})

      fire(view, "tags-lss", "clear")
      assert_push_event(view, "lss:changed:tags-lss", %{})
      fire(view, "tags-lss", "clear")
      refute_push_event(view, "lss:changed:tags-lss", %{})
    end

    test "select is ignored when disabled" do
      view = mount_form(%{"disabled" => true, "customer_id" => 3})
      pick(view, "customer-lss", "5")
      refute_push_event(view, "lss:changed:customer-lss", %{})
      assert hidden(view, "customer-lss") == ["3"]
    end

    test "listbox is aria-multiselectable only when multiple" do
      view = mount_form()

      assert view |> one("#tags-lss [role=listbox]") |> LazyHTML.attribute("aria-multiselectable") ==
               ["true"]

      assert view
             |> one("#customer-lss [role=listbox]")
             |> LazyHTML.attribute("aria-multiselectable") == []
    end
  end

  describe "parent reconciliation" do
    test "an unrelated parent re-render does not revert a pick" do
      view = mount_form(%{"customer_id" => 1})
      pick(view, "customer-lss", "2")

      render_hook(view, "rerender", %{})
      assert text(view, "#tick") == "1"
      assert text(view, "#customer-lss .lss-label") == "Rerender 1"
      assert hidden(view, "customer-lss") == ["2"]
    end

    test "parent sets a new value: the component follows and looks up its label" do
      view = mount_form(%{"customer_id" => 1})
      pick(view, "customer-lss", "2")

      render_hook(view, "set_customer", %{"id" => 9})
      assert hidden(view, "customer-lss") == ["9"]
      assert text(view, "#customer-lss .lss-value") == name(9)
      assert one(view, "#customer-lss [data-missing]") |> Enum.count() == 0
    end

    test "a missing placeholder is re-resolved when the parent sets a known value" do
      view = mount_form(%{"customer_id" => 999})
      assert one(view, "#customer-lss [data-missing]") |> Enum.count() == 1

      render_hook(view, "set_customer", %{"id" => 4})
      assert text(view, "#customer-lss .lss-value") == name(4)
      assert one(view, "#customer-lss [data-missing]") |> Enum.count() == 0
    end

    test "parent reset empties the selection once the parent has seen the value" do
      view = mount_form(%{"customer_id" => 1, "tag_ids" => [1]})
      pick(view, "customer-lss", "2")
      pick(view, "tags-lss", "3")
      view |> form("#person-form") |> render_change()
      assert hidden(view, "customer-lss") == ["2"]

      render_hook(view, "reset", %{})
      assert hidden(view, "customer-lss") == [""]
      assert hidden(view, "tags-lss") == [""]
    end
  end

  describe "two selects in one form" do
    test "picking in one leaves the other untouched" do
      view = mount_form(%{"customer_id" => 3, "tag_ids" => [1, 2]})

      pick(view, "customer-lss", "5")
      assert hidden(view, "tags-lss") == ["1", "2"]

      pick(view, "tags-lss", "7")
      assert hidden(view, "customer-lss") == ["5"]
      assert hidden(view, "tags-lss") == ["1", "2", "7"]
    end
  end
end
