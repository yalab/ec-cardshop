Rails.application.routes.draw do
  # Active Storage's direct upload endpoint is unused and would accept anonymous uploads.
  post "/rails/active_storage/direct_uploads", to: ->(_) { [ 404, {}, [] ] }

  root "cards#index"
  resources :cards, only: %i[index show]

  resource :session
  resource :registration, only: %i[new create]
  resources :passwords, param: :token

  resource :cart, only: :show
  resources :cart_items, only: %i[create update destroy]

  resources :orders, only: %i[index show new create] do
    member do
      post :approve
      post :cancel
    end
  end
  resources :api_tokens, only: %i[index create destroy]

  namespace :api do
    namespace :v1 do
      resources :cards, only: %i[index show]
      resource :quote, only: :create
      resources :orders, only: %i[index show create] do
        post :cancel, on: :member
      end
      get "openapi.yaml", to: "openapi#show", as: :openapi, format: false
    end
  end
  match "mcp", to: "mcp#handle", via: %i[get post delete]
  get "llms.txt", to: "discovery#llms", as: :llms, format: false
  get "sitemap.xml", to: "discovery#sitemap", as: :sitemap, format: false

  namespace :admin do
    root "cards#index"
    resource :session, only: %i[new create destroy]
    resources :cards, except: :show do
      resources :listings, only: %i[create update destroy], shallow: true
    end
    resources :orders, only: %i[index show update]
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
