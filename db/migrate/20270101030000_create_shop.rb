class CreateShop < ActiveRecord::Migration[8.1]
  def change
    create_table :admin_users do |t|
      t.string :email_address, null: false, index: { unique: true }
      t.string :password_digest, null: false
      t.timestamps
    end

    create_table :cards do |t|
      t.string :game, null: false
      t.string :name, null: false
      t.string :set_name, null: false
      t.string :card_number, null: false
      t.string :rarity, null: false, default: ""
      t.text :description, null: false, default: ""
      t.timestamps
      t.index %i[game set_name card_number rarity], unique: true
    end

    create_table :listings do |t|
      t.references :card, null: false, foreign_key: true
      t.string :condition, null: false
      t.string :language, null: false, default: "ja"
      t.string :finish, null: false, default: "normal"
      t.integer :price_yen, null: false
      t.integer :stock, null: false, default: 0
      t.boolean :published, null: false, default: true
      t.timestamps
      t.index %i[card_id condition language finish], unique: true
      t.check_constraint "stock >= 0", name: "listings_stock_non_negative"
      t.check_constraint "price_yen > 0", name: "listings_price_positive"
    end

    create_table :carts do |t|
      t.references :user, foreign_key: true, index: { unique: true }
      t.timestamps
    end

    create_table :cart_items do |t|
      t.references :cart, null: false, foreign_key: true
      t.references :listing, null: false, foreign_key: { on_delete: :cascade }
      t.integer :quantity, null: false
      t.timestamps
      t.index %i[cart_id listing_id], unique: true
    end

    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.string :token_digest, null: false, index: { unique: true }
      t.integer :order_limit_yen, null: false, default: 0
      t.integer :daily_limit_yen, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.datetime :last_used_at
      t.timestamps
    end

    create_table :orders do |t|
      t.references :user, null: false, foreign_key: true
      t.references :api_token, foreign_key: true
      t.string :number, null: false, index: { unique: true }
      t.string :status, null: false
      t.string :source, null: false
      t.boolean :auto_approved, null: false, default: false
      t.integer :total_yen, null: false
      t.integer :tax_yen, null: false
      t.integer :tax_rate, null: false
      t.string :shipping_name, null: false
      t.string :shipping_postal_code, null: false
      t.string :shipping_address, null: false
      t.string :shipping_phone, null: false
      t.string :idempotency_key, null: false
      t.string :request_fingerprint, null: false
      t.datetime :expires_at
      t.timestamps
      t.index %i[user_id idempotency_key], unique: true
      t.index %i[status expires_at]
    end

    create_table :order_items do |t|
      t.references :order, null: false, foreign_key: true
      t.references :listing, null: false, foreign_key: true
      t.string :card_name, null: false
      t.string :detail, null: false
      t.integer :unit_price_yen, null: false
      t.integer :quantity, null: false
      t.timestamps
    end
  end
end
