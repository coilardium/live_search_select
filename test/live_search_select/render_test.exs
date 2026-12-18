defmodule LiveSearchSelect.RenderTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias LiveSearchSelect.Test.{FormLive, People}

  @endpoint LiveSearchSelect.Test.Endpoint

  defp mount_form(session \\ %{}) do
    {:ok, view, _html} = live_isolated(build_conn(), FormLive, session: session)
    view
  end

  defp doc(view), do: view |> render() |> LazyHTML.from_fragment()
  defp one(view, selector), do: view |> doc() |> LazyHTML.query(selector)
  defp attr(lazy, name), do: lazy |> LazyHTML.attribute(name) |> List.first()
  defp count(view, selector), do: view |> one(selector) |> Enum.count()
  defp text(view, selector), do: view |> one(selector) |> LazyHTML.text() |> String.trim()

  defp label_of(id), do: People.lookup([to_string(id)]) |> hd() |> Map.fetch!(:label)

  describe "class attributes append" do
    test "class, input_class and option_class are added to the fixed classes" do
      view =
        mount_form(%{
          "class" => "my-extra",
          "input_class" => "my-input",
          "option_class" => "my-opt",
          "customer_search" => "static"
        })

      assert attr(one(view, "#customer-lss"), "class") == "lss-root my-extra"
      assert attr(one(view, "#customer-lss .lss-input"), "class") == "lss-input my-input"
    end

    test "option_class is applied to stream options" do
      html =
        render_component(&LiveSearchSelect.Component.render_option/1,
          id: "x",
          option: %LiveSearchSelect.Option{label: "A", value: "1"},
          option_class: "my-opt",
          selected_values: [],
          dom_id: "x-opt-MQ"
        )

      assert html =~ ~s(class="lss-option my-opt")
      assert html =~ ~s(data-value="1")
      assert html =~ ~s(data-label="A")
    end
  end

  describe "combobox input" do
    test "has ARIA wiring, no name, and a label pointing at it" do
      view = mount_form(%{"label" => "Customer"})
      input = one(view, "#customer-lss-input")

      assert attr(input, "role") == "combobox"
      assert attr(input, "aria-expanded") == "false"
      assert attr(input, "aria-controls") == "customer-lss-listbox"
      assert attr(input, "name") == nil
      assert count(view, "#customer-lss-listbox[role=listbox]") == 1
      assert count(view, "#customer-lss-status[aria-live=polite]") == 1
      assert attr(one(view, "#customer-lss label"), "for") == "customer-lss-input"
      assert text(view, "#customer-lss label") == "Customer"
    end
  end

  describe "selected values" do
    test "single value 3 renders hidden input and looked-up label" do
      view = mount_form(%{"customer_id" => 3})

      hidden = one(view, "#customer-lss input[type=hidden]")
      assert Enum.count(hidden) == 1
      assert attr(hidden, "name") == "person[customer_id]"
      assert attr(hidden, "value") == "3"
      assert text(view, "#customer-lss .lss-value") == label_of(3)
      assert count(view, "#customer-lss [data-missing]") == 0
    end

    test "unknown value 999 is kept, labelled with the raw value, and marked missing" do
      view = mount_form(%{"customer_id" => 999})

      hidden = one(view, "#customer-lss input[type=hidden]")
      assert attr(hidden, "value") == "999"
      assert text(view, "#customer-lss .lss-value") == "999"
      assert count(view, "#customer-lss .lss-value[data-missing]") == 1
    end

    test "empty single selection emits one empty hidden input" do
      view = mount_form()
      hidden = one(view, "#customer-lss input[type=hidden]")
      assert attr(hidden, "name") == "person[customer_id]"
      assert attr(hidden, "value") == ""
    end

    test "multiple [1, 2] renders two chips and two array inputs" do
      view = mount_form(%{"tag_ids" => [1, 2]})

      assert count(view, "#tags-lss .lss-chip") == 2
      assert count(view, "#tags-lss .lss-chip-remove") == 2
      assert text(view, "#tags-lss .lss-chip") =~ label_of(1)

      names = view |> one("#tags-lss input[type=hidden]") |> LazyHTML.attribute("name")
      assert names == ["person[tag_ids][]", "person[tag_ids][]"]

      assert attr(one(view, "#tags-lss"), "data-selected-values") == ~s(["1","2"])
      assert attr(one(view, "#tags-lss"), "data-multiple") == "true"
    end

    test "integer field value matches without a missing marker" do
      view = mount_form(%{"customer_id" => 42})
      assert count(view, "#customer-lss [data-missing]") == 0
      assert text(view, "#customer-lss .lss-value") == label_of(42)
    end
  end

  describe "root data attributes" do
    test "hook and config attributes" do
      view = mount_form()
      root = one(view, "#customer-lss")

      assert attr(root, "phx-hook") =~ "SearchSelect"
      assert attr(root, "data-debounce") == "300"
      assert attr(root, "data-min-chars") == "0"
      assert attr(root, "data-multiple") == "false"
      assert attr(root, "data-selected-values") == "[]"
      assert attr(root, "phx-target") != nil
      assert attr(root, "data-invalid") == nil
      assert attr(root, "data-disabled") == nil
    end
  end

  describe "errors" do
    test "shown once the field is used, with data-invalid on the root" do
      view = mount_form(%{"required" => true})

      view |> form("#person-form", person: %{customer_id: ""}) |> render_change()

      assert text(view, "#customer-lss .lss-error") == "can't be blank"
      assert count(view, "#customer-lss[data-invalid]") == 1
    end

    test "hidden while the field is unused" do
      view = mount_form(%{"required" => true})

      render_hook(view, "validate", %{"person" => %{}})

      assert count(view, "#customer-lss .lss-error") == 0
      assert count(view, "#customer-lss[data-invalid]") == 0
    end

    test "validate and save tolerate payloads without a person key" do
      view = mount_form()
      assert render_hook(view, "validate", %{}) =~ "customer-lss"
      assert render_hook(view, "save", %{}) =~ "customer-lss"
    end

    test "a custom :error slot replaces the default markup" do
      view = mount_form(%{"required" => true, "custom_error" => true})

      view |> form("#person-form", person: %{customer_id: ""}) |> render_change()

      assert count(view, "#customer-lss .lss-error") == 0
      assert text(view, "#customer-lss .custom-error") == "Oops: can't be blank"
    end
  end

  describe "required and disabled" do
    test "required hides the clear button" do
      view = mount_form(%{"customer_id" => 3})
      assert count(view, "#customer-lss .lss-clear") == 1

      view = mount_form(%{"customer_id" => 3, "required" => true})
      assert count(view, "#customer-lss .lss-clear") == 0
    end

    test "disabled sets the input attribute and root data attribute" do
      view = mount_form(%{"disabled" => true})
      assert attr(one(view, "#customer-lss-input"), "disabled") != nil
      assert count(view, "#customer-lss[data-disabled]") == 1
    end
  end

  describe "ids and arguments" do
    test "default id is derived from the field" do
      form = Phoenix.Component.to_form(%{"customer_id" => "3"}, as: :person)

      html =
        render_component(&LiveSearchSelect.search_select/1,
          field: form[:customer_id],
          search: &People.search/2,
          lookup: &People.lookup/1
        )

      assert html =~ ~s(id="person_customer_id-lss")
      assert html =~ ~s(id="person_customer_id-lss-input")
    end

    test "id is derived from name when there is no field" do
      html =
        render_component(&LiveSearchSelect.search_select/1,
          name: "filter[owner]",
          value: "3",
          search: &People.search/2,
          lookup: &People.lookup/1
        )

      assert html =~ ~s(id="filter_owner_-lss")
      assert html =~ ~s(name="filter[owner]")
    end

    test "search and options together raise ArgumentError" do
      assert_raise ArgumentError, fn ->
        render_component(&LiveSearchSelect.search_select/1,
          name: "x",
          search: &People.search/2,
          options: [{"A", 1}]
        )
      end
    end

    test "field or name is required" do
      assert_raise ArgumentError, fn ->
        render_component(&LiveSearchSelect.search_select/1, options: [{"A", 1}])
      end
    end
  end

  describe "event targets and client-owned open state" do
    test "remove and clear buttons target the component; toggle has no phx-click" do
      view = mount_form(%{"customer_id" => 3, "tag_ids" => [1]})

      for selector <- ["#customer-lss .lss-clear", "#tags-lss .lss-chip-remove"] do
        target = view |> one(selector) |> attr("phx-target")
        assert is_binary(target) and target != ""
      end

      assert attr(one(view, "#customer-lss .lss-toggle"), "phx-click") == nil
      assert attr(one(view, "#customer-lss"), "data-open") == nil
      assert attr(one(view, "#customer-lss-input"), "aria-expanded") == "false"
    end
  end
end
