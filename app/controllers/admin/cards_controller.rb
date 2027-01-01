class Admin::CardsController < Admin::BaseController
  PER_PAGE = 50
  before_action :set_card, only: %i[edit update destroy]

  def index
    @page = params[:page].to_i.clamp(1, 10_000)
    scope = params[:q].present? ? Card.where("name ILIKE ?", "%#{Card.sanitize_sql_like(params[:q])}%") : Card.all
    cards = scope.includes(:listings).order(updated_at: :desc, id: :desc).offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @has_next = cards.size > PER_PAGE
    @cards = cards.first(PER_PAGE)
  end

  def new
    @card = Card.new
  end

  def create
    @card = Card.new(card_params)
    if @card.save
      redirect_to edit_admin_card_path(@card), notice: "登録しました。続けて出品を追加してください。"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @card.update(card_params)
      redirect_to edit_admin_card_path(@card), notice: "保存しました。"
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @card.listings.joins(:order_items).exists?
      redirect_to edit_admin_card_path(@card), alert: "注文のあるカードは削除できません。出品を非公開にしてください。", status: :see_other
    else
      Card.transaction do
        @card.listings.destroy_all
        @card.destroy!
      end
      redirect_to admin_cards_path, notice: "削除しました。", status: :see_other
    end
  end

  private
    def set_card
      @card = Card.find(params[:id])
    end

    def card_params
      params.expect(card: %i[game name set_name card_number rarity description image])
    end
end
