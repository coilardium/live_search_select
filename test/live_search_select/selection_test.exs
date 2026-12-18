defmodule LiveSearchSelect.SelectionTest do
  use ExUnit.Case, async: true

  alias LiveSearchSelect.Selection
  alias LiveSearchSelect.Test.Person

  describe "values/1" do
    test "nil, empty string and empty list give []" do
      assert Selection.values(nil) == []
      assert Selection.values("") == []
      assert Selection.values([]) == []
    end

    test "scalars are stringified" do
      assert Selection.values(42) == ["42"]
      assert Selection.values("abc") == ["abc"]
      assert Selection.values(:a) == ["a"]
    end

    test "lists are stringified, blanks and duplicates removed keeping first" do
      assert Selection.values([1, "", 1, 2]) == ["1", "2"]
      assert Selection.values([nil, "a", "a", 3]) == ["a", "3"]
    end

    test "structs and maps raise ArgumentError mentioning value=" do
      assert_raise ArgumentError, ~r/value=/, fn -> Selection.values(%{id: 1}) end
      assert_raise ArgumentError, ~r/value=/, fn -> Selection.values(%Person{}) end
    end
  end

  describe "hidden_inputs/3" do
    test "no values gives a single empty sentinel without [] suffix in both modes" do
      assert Selection.hidden_inputs("f[customer_id]", [], false) == [{"f[customer_id]", ""}]
      assert Selection.hidden_inputs("f[tag_ids]", [], true) == [{"f[tag_ids]", ""}]
    end

    test "single mode" do
      assert Selection.hidden_inputs("f[customer_id]", ["7"], false) == [{"f[customer_id]", "7"}]
    end

    test "multiple mode uses [] suffix and no sentinel" do
      assert Selection.hidden_inputs("f[tag_ids]", ["1", "2"], true) ==
               [{"f[tag_ids][]", "1"}, {"f[tag_ids][]", "2"}]
    end
  end

  describe "sentinel casts through Ecto" do
    test "empty string for an array field is valid" do
      cs = Person.changeset(%Person{}, %{"tag_ids" => ""})
      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :tag_ids) in [nil, []]
    end

    test "empty string for a scalar field casts to nil" do
      cs = Person.changeset(%Person{}, %{"customer_id" => ""})
      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :customer_id) == nil
    end

    test "list of strings casts to integers" do
      cs = Person.changeset(%Person{}, %{"tag_ids" => ["1", "2"]})
      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :tag_ids) == [1, 2]
    end
  end
end
