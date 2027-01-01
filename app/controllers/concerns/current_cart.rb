# Guests keep their cart id in the session; signed-in users own one cart.
module CurrentCart
  extend ActiveSupport::Concern

  included do
    helper_method :current_cart, :cart_count
  end

  private
    def current_cart
      @current_cart ||= if authenticated?
        Current.user.cart || Cart.new(user: Current.user)
      else
        guest_cart || Cart.new
      end
    end

    # Creates the row only once something is put into the cart.
    def persisted_cart
      return current_cart if current_cart.persisted?

      current_cart.save!
      session[:cart_id] = current_cart.id unless current_cart.user_id
      current_cart
    end

    def cart_count
      current_cart.persisted? ? current_cart.items.sum(&:quantity) : 0
    end

    def merge_guest_cart
      guest = guest_cart
      session.delete(:cart_id)
      return unless guest

      @current_cart = Current.user.cart || Current.user.create_cart!
      flash[:alert] = "在庫の都合で、カート内の一部の数量を調整しました。" if @current_cart.merge!(guest)
    end

    def guest_cart
      Cart.find_by(id: session[:cart_id], user_id: nil) if session[:cart_id]
    end
end
