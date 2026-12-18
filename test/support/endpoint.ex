defmodule LiveSearchSelect.Test.Endpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :live_search_select

  @session_options [
    store: :cookie,
    key: "_lss_test_key",
    signing_salt: "lss_session_salt",
    same_site: "Lax"
  ]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])

  plug(Plug.Session, @session_options)
  plug(LiveSearchSelect.Test.Router)
end
