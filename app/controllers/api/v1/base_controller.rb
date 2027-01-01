class Api::V1::BaseController < ActionController::API
  include BearerToken

  rate_limit to: 120, within: 1.minute, with: -> { problem(429, "rate_limited", "Too many requests. Retry after a minute.") }
  before_action :reject_invalid_token

  rescue_from Checkout::Error do |e|
    problem(e.http_status, e.code, e.message, errors: e.details)
  end
  rescue_from AgentShop::Unauthorized do
    unauthorized
  end
  rescue_from ActiveRecord::RecordNotFound do
    problem(404, "not_found", "Resource not found.")
  end
  rescue_from ActionDispatch::Http::Parameters::ParseError do
    problem(400, "invalid_json", "The request body is not valid JSON.")
  end

  private
    def shop
      AgentShop.new(url_helpers: self, token: api_token)
    end

    def payload
      request.request_parameters
    end

    def reject_invalid_token
      unauthorized if bearer_token_given? && !api_token
    end

    def unauthorized
      response.headers["WWW-Authenticate"] = %(Bearer realm="api")
      problem(401, "unauthorized", "A valid API token is required. The user issues one at #{api_tokens_url}.")
    end

    def problem(status, code, detail, errors: nil)
      body = { type: "about:blank", title: Rack::Utils::HTTP_STATUS_CODES[status], status: status, code: code, detail: detail, errors: errors }.compact
      render json: body, status: status, content_type: "application/problem+json"
    end
end
