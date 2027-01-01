class Api::V1::CardsController < Api::V1::BaseController
  def index
    render json: shop.search_cards(request.query_parameters)
  end

  def show
    render json: shop.card(params[:id])
  end
end
