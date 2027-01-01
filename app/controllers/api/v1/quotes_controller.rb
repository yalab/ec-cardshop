class Api::V1::QuotesController < Api::V1::BaseController
  def create
    render json: shop.quote(payload["items"])
  end
end
