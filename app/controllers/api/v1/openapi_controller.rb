class Api::V1::OpenapiController < ActionController::API
  PATH = Rails.root.join("config/openapi.yaml")

  def show
    expires_in 5.minutes, public: true
    render plain: PATH.read, content_type: "application/yaml"
  end
end
