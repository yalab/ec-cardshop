class ApiTokensController < ApplicationController
  rate_limit to: 10, within: 10.minutes, only: :create, with: -> { redirect_to api_tokens_path, alert: "しばらくしてからもう一度お試しください。" }

  def index
    @token = Current.user.api_tokens.new(order_limit_yen: 0, daily_limit_yen: 0)
    load_tokens
  end

  # Rendered rather than redirected so the plaintext token is never stored anywhere.
  def create
    @token = Current.user.api_tokens.new(params.expect(api_token: %i[name order_limit_yen daily_limit_yen]))
    # Re-entering the password stops a hijacked session from minting a token with a spending limit.
    if !Current.user.authenticate(params[:password].to_s)
      @token.errors.add(:base, "パスワードが違います。")
    elsif @token.save
      @plaintext = @token.plaintext
      @token = Current.user.api_tokens.new(order_limit_yen: 0, daily_limit_yen: 0)
      response.headers["Cache-Control"] = "no-store"
    end
    load_tokens
    render :index, status: (@token.errors.any? ? :unprocessable_entity : :ok)
  end

  def destroy
    Current.user.api_tokens.find(params[:id]).revoke!
    redirect_to api_tokens_path, notice: "トークンを無効にしました。", status: :see_other
  end

  private
    def load_tokens
      @tokens = Current.user.api_tokens.active.order(created_at: :desc)
    end
end
