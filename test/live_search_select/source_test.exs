defmodule LiveSearchSelect.SourceTest do
  use ExUnit.Case, async: true

  alias LiveSearchSelect.Source
  alias LiveSearchSelect.Test.People

  defp static_source do
    Source.new(options: Enum.map(People.all(), &{&1.name, &1.id}))
  end

  test "static list pages through all options" do
    src = static_source()
    assert {:ok, page1, true} = Source.search(src, "", 1, 20)
    assert length(page1) == 20
    assert {:ok, page3, false} = Source.search(src, "", 3, 20)
    assert length(page3) == 15
  end

  test "static search is case-insensitive and unicode aware" do
    assert {:ok, [%{label: "Ñandú Banda"}], false} =
             Source.search(static_source(), "ñandú", 1, 20)
  end

  test "static search treats text as a literal substring" do
    assert {:ok, [], false} = Source.search(static_source(), ".*(", 1, 20)
  end

  test "function source receives term and params map" do
    test_pid = self()

    f = fn term, params ->
      send(test_pid, {:called, term, params})
      {[{"Ada", 1}], false}
    end

    src = Source.new(search: f, params: :scope)
    assert {:ok, [%{label: "Ada", value: "1"}], false} = Source.search(src, "ad", 2, 20)
    assert_received {:called, "ad", %{page: 2, page_size: 20, params: :scope}}
  end

  test "invalid result shape is an error" do
    src = Source.new(search: fn _, _ -> :nope end)
    assert {:error, {:invalid_result, :nope}} = Source.search(src, "", 1, 20)
  end

  test "invalid option inside a result is an error" do
    bad = {[{:bad}], false}
    src = Source.new(search: fn _, _ -> bad end)
    assert {:error, {:invalid_result, ^bad}} = Source.search(src, "", 1, 20)
  end

  test "lookup on a static list appends missing values in requested order" do
    assert [
             %{value: "3", missing: false},
             %{value: "999", label: "999", missing: true}
           ] = Source.lookup(static_source(), ["3", "999"])
  end

  test "lookup calls arity-1 and arity-2 functions" do
    one = Source.new(search: fn _, _ -> {[], false} end, lookup: &People.lookup/1)
    assert [%{value: "3", missing: false}] = Source.lookup(one, ["3"])

    two =
      Source.new(
        search: fn _, _ -> {[], false} end,
        lookup: fn values, params -> Enum.map(values, &{"#{params}-#{&1}", &1}) end,
        params: :p
      )

    assert [%{label: "p-5", value: "5"}] = Source.lookup(two, ["5"])
  end

  test "lookup without a lookup fn returns only missing options" do
    src = Source.new(search: fn _, _ -> {[], false} end)

    assert [%{value: "1", missing: true}, %{value: "2", missing: true}] =
             Source.lookup(src, ["1", "2"])
  end

  test "new/1 requires exactly one of :search or :options" do
    assert_raise ArgumentError, fn ->
      Source.new(search: fn _, _ -> {[], false} end, options: [])
    end

    assert_raise ArgumentError, fn -> Source.new([]) end
  end

  describe "lookup failure handling" do
    import ExUnit.CaptureLog

    defp failing(fun), do: Source.new(search: fn _, _ -> {[], false} end, lookup: fun)

    defp all_missing?(opts, values),
      do: Enum.map(opts, &{&1.value, &1.missing}) == Enum.map(values, &{&1, true})

    test "invalid option from lookup gives all missing and logs" do
      log =
        capture_log(fn ->
          assert all_missing?(Source.lookup(failing(fn _ -> [{:bad}] end), ["3", "4"]), ["3", "4"])
        end)

      assert log =~ "lookup failed"
    end

    test "non-list return gives all missing and logs" do
      log =
        capture_log(fn ->
          assert all_missing?(Source.lookup(failing(fn _ -> nil end), ["3", "4"]), ["3", "4"])
        end)

      assert log =~ "lookup failed"
    end

    test "raising lookup gives all missing and logs" do
      log =
        capture_log(fn ->
          assert all_missing?(Source.lookup(failing(fn _ -> raise "boom" end), ["3", "4"]), [
                   "3",
                   "4"
                 ])
        end)

      assert log =~ "lookup failed"
    end

    test "throwing lookup gives all missing" do
      capture_log(fn ->
        assert all_missing?(Source.lookup(failing(fn _ -> throw(:x) end), ["3"]), ["3"])
      end)
    end

    test "duplicate requested values yield one option each" do
      assert [%{value: "3", missing: false}, %{value: "999", missing: true}] =
               Source.lookup(static_source(), ["3", "999", "3", "999"])
    end
  end
end
