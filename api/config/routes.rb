Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  scope "/api/v1" do
    get "auth/csrf", to: "sessions#csrf"
    post "auth/login", to: "sessions#login"
    get "auth/me", to: "sessions#me"
    delete "auth/logout", to: "sessions#logout"
    post "auth/password", to: "passwords#create"
    patch "auth/password", to: "passwords#update"
    resources :users, only: %i[index create update destroy]
    get "dashboard/summary", to: "dashboard#summary"
    get "dashboard/alerts", to: "dashboard#alerts"
    get "dashboard/fleet-occupancy", to: "dashboard#fleet_occupancy"
    get "dashboard/recent-plans", to: "dashboard#recent_plans"
    resources :integrations, only: %i[index create update] do
      member { post :test }
    end
    post "webhooks/orders", to: "webhooks#orders"
    post "addresses/:id/geocode", to: "catalog#geocode", defaults: { catalog: "addresses" }
    get "postal-codes/:zip_code", to: "postal_codes#show"
    post "orders/imports", to: "imports#create"
    resources :imports, only: :show
    resource :organization, only: %i[show update] do
      get :depot
      put :depot, action: :set_depot
    end
    %i[addresses products orders vehicles].each do |catalog|
      resources catalog, controller: :catalog, only: %i[index show create update], defaults: { catalog: catalog.to_s }
    end
    delete "orders/:id", to: "catalog#cancel", defaults: { catalog: "orders" }
    get "products/:product_id/packages", to: "catalog#index", defaults: { catalog: "product_packages" }
    post "products/:product_id/packages", to: "catalog#create", defaults: { catalog: "product_packages" }
    get "product-packages", to: "catalog#index", defaults: { catalog: "product_packages" }
    patch "product-packages/:id", to: "catalog#update", defaults: { catalog: "product_packages" }
    resources :plannings, only: %i[index show create update] do
      member do
        post "orders", action: :add_order
        delete "orders/:order_id", action: :remove_order
        post "vehicles", action: :add_vehicle
        delete "vehicles/:vehicle_id", action: :remove_vehicle
        post "validate", action: :validate_selection
        post :optimize
        get :versions
      end
    end
    resources :planning_versions, path: "planning-versions", only: :show do
      collection { get :approved }
      member do
        get :routes
        get "unallocated-orders", action: :unallocated_orders
        post :adjustments
        post :reoptimize
        post :approve
        post :export
        get :export, action: :download
      end
    end
  end
end
