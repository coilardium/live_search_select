defmodule DemoWeb.PageControllerTest do
  use DemoWeb.ConnCase

  test "GET / renders the search select stub", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "lss-root"
  end
end
