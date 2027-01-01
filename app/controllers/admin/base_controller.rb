# Admins are a separate account type from customers, with their own session.
class Admin::BaseController < ActionController::Base
  IDLE_TIMEOUT = 2.hours

  layout "admin"
  before_action :require_admin
  helper_method :current_admin

  private
    def current_admin
      return @current_admin if defined?(@current_admin)

      admin = AdminUser.find_by(id: session[:admin_id]) if session[:admin_seen_at].to_i > IDLE_TIMEOUT.ago.to_i
      # Changing the password signs out every existing session.
      @current_admin = (admin if admin && session[:admin_salt] == admin.password_salt)
      session[:admin_seen_at] = Time.current.to_i if @current_admin
      @current_admin
    end

    def require_admin
      redirect_to new_admin_session_path unless current_admin
    end
end
