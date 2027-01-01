class RegistrationsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 10, within: 10.minutes, only: :create, with: -> { redirect_to new_registration_path, alert: "しばらくしてからもう一度お試しください。" }

  def new
    @user = User.new
  end

  def create
    @user = User.new(params.expect(user: %i[email_address password password_confirmation]))
    if @user.save
      start_new_session_for @user
      merge_guest_cart
      redirect_to after_authentication_url, notice: "会員登録が完了しました。"
    else
      render :new, status: :unprocessable_entity
    end
  end
end
