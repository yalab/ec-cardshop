class Admin::SessionsController < Admin::BaseController
  skip_before_action :require_admin, only: %i[new create]
  rate_limit to: 10, within: 10.minutes, only: :create, with: -> { redirect_to new_admin_session_path, alert: "しばらくしてからもう一度お試しください。" }

  def new
  end

  def create
    if admin = AdminUser.authenticate_by(params.permit(:email_address, :password))
      session[:admin_id] = admin.id
      session[:admin_salt] = admin.password_salt
      session[:admin_seen_at] = Time.current.to_i
      redirect_to admin_root_path
    else
      redirect_to new_admin_session_path, alert: "メールアドレスかパスワードが違います。"
    end
  end

  def destroy
    %i[admin_id admin_salt admin_seen_at].each { session.delete(_1) }
    redirect_to new_admin_session_path, status: :see_other
  end
end
