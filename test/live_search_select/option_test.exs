defmodule LiveSearchSelect.OptionTest do
  use ExUnit.Case, async: true

  alias LiveSearchSelect.Option

  test "normalises a {label, value} tuple" do
    assert {:ok, %Option{label: "Ada", value: "a", hint: nil, disabled: false, missing: false}} =
             Option.normalize({"Ada", "a"})
  end

  test "normalises a map with hint and disabled" do
    assert {:ok, %Option{label: "Ada", value: "a", hint: "admin", disabled: true}} =
             Option.normalize(%{label: "Ada", value: :a, hint: "admin", disabled: true})
  end

  test "converts label and value with to_string/1" do
    assert {:ok, %Option{label: "A", value: "42"}} = Option.normalize({"A", 42})
    assert {:ok, %Option{label: "7", value: "42"}} = Option.normalize(%{label: 7, value: 42})
  end

  test "rejects unknown shapes" do
    assert :error = Option.normalize({:bad})
    assert :error = Option.normalize(%{label: "x"})
    assert :error = Option.normalize("nope")
  end

  test "missing/1 builds a placeholder option" do
    assert %Option{label: "999", value: "999", missing: true} = Option.missing("999")
  end
end
