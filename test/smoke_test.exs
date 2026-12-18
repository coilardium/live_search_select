defmodule LiveSearchSelect.SmokeTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  @endpoint LiveSearchSelect.Test.Endpoint

  test "fixture LiveView mounts with session knobs" do
    {:ok, view, _html} =
      live_isolated(build_conn(), LiveSearchSelect.Test.FormLive,
        session: %{"customer_id" => 3, "tag_ids" => [1, 2]}
      )

    assert has_element?(view, "form#person-form")
  end

  test "people fixture" do
    assert length(LiveSearchSelect.Test.People.all()) == 55
    {opts, more?} = LiveSearchSelect.Test.People.search("", %{page: 1, page_size: 20})
    assert length(opts) == 20 and more?
    assert [%{label: "Ñandú Banda"}] = LiveSearchSelect.Test.People.lookup(["7"])
  end
end
