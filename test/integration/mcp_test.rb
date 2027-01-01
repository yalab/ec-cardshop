require "test_helper"

class McpTest < ActionDispatch::IntegrationTest
  setup do
    @listing = create_listing(price: 500, stock: 5, name: "星の竜")
    @user = create_user
    @token = @user.api_tokens.create!(name: "agent")
  end

  test "initializes and lists tools" do
    rpc "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "t", version: "1" } }
    assert_equal "ec-cardshop", response.parsed_body.dig("result", "serverInfo", "name")

    rpc "tools/list"
    names = response.parsed_body.dig("result", "tools").map { _1["name"] }
    assert_equal %w[search_cards get_card quote_order place_order get_order], names
  end

  test "searches, quotes and places an order that awaits approval" do
    assert_equal "星の竜", call_tool("search_cards", { q: "星" }).dig("cards", 0, "name")
    assert_equal @listing.card_id, call_tool("get_card", { card_id: @listing.card_id })["id"]
    assert_equal 1000, call_tool("quote_order", { items: [ { listing_id: @listing.id, quantity: 2 } ] })["total_yen"]

    order = call_tool("place_order", order_arguments, token: @token.plaintext)
    assert_equal "awaiting_approval", order["status"]
    assert order["approval_url"].present?
    assert_equal "mcp", Order.last.source
    assert_equal order["number"], call_tool("get_order", { number: order["number"] }, token: @token.plaintext)["number"]
  end

  test "tool errors carry a code" do
    assert_equal "unauthorized", call_tool("place_order", order_arguments)["code"]
    assert_equal "price_changed", call_tool("place_order", order_arguments.merge(expected_total_yen: 1), token: @token.plaintext)["code"]
    assert_equal "not_found", call_tool("get_card", { card_id: 0 })["code"]
    assert response.parsed_body.dig("result", "isError")
    assert_equal 0, Order.count
  end

  test "rejects bad tokens and foreign origins" do
    rpc "tools/list", token: "ecs_bad"
    assert_response :unauthorized
    rpc "tools/list", headers: { "Origin" => "https://evil.example" }
    assert_response :forbidden
  end

  private
    def order_arguments
      { items: [ { listing_id: @listing.id, quantity: 1 } ], shipping: ShopTestHelper::SHIPPING,
        expected_total_yen: 500, idempotency_key: "mcp-key-0001" }
    end

    def rpc(method, params = {}, token: nil, headers: {})
      headers = headers.merge("Accept" => "application/json, text/event-stream")
      headers["Authorization"] = "Bearer #{token}" if token
      post "/mcp", params: { jsonrpc: "2.0", id: 1, method: method, params: params }, as: :json, headers: headers
    end

    def call_tool(name, arguments, token: nil)
      rpc "tools/call", { name: name, arguments: arguments }, token: token
      JSON.parse(response.parsed_body.dig("result", "content", 0, "text"))
    end
end
