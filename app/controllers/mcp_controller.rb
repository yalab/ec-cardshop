# Model Context Protocol endpoint (stateless Streamable HTTP).
class McpController < ActionController::API
  include BearerToken

  rate_limit to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def handle
    if bearer_token_given? && !api_token
      response.headers["WWW-Authenticate"] = %(Bearer realm="mcp")
      return head :unauthorized
    end

    transport = MCP::Server::Transports::StreamableHTTPTransport.new(
      ShopMcpServer.build(AgentShop.new(url_helpers: self, token: api_token, source: "mcp")),
      stateless: true, enable_json_response: true, serve_subscriptions_listen: false,
      allowed_hosts: [ request.host ]
    )
    request.body&.rewind
    status, headers, body = transport.handle_request(Rack::Request.new(request.env))
    headers.each { |key, value| response.headers[key] = value }
    chunks = +""
    body.each { chunks << _1 }
    render body: chunks, status: status, content_type: headers["content-type"] || headers["Content-Type"]
  end
end
