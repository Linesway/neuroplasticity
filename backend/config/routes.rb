Rails.application.routes.draw do
  # Liveness probe for load balancers / k8s. Returns 200 if the app boots.
  get "up" => "rails/health#show", as: :rails_health_check

  scope :api, defaults: { format: :json } do
    get "openapi.json", to: "docs#openapi", as: :openapi
    post "login", to: "auth#login"
    get "me", to: "auth#me"
    get "search", to: "search#index"

    # Lab data + neural recordings
    resources :subjects, only: %i[index show create update]
    resources :experiments, only: %i[index show create update] do
      get :trials, on: :member
      resources :recordings, only: %i[index create]
    end
    resources :recordings, only: :show do
      get :window, on: :member
      get :audio, on: :member
    end

    # Telemetry
    post "telemetry", to: "telemetry#ingest"
    get "telemetry/aggregate", to: "telemetry#aggregate"
    get "telemetry/series", to: "telemetry#series"

    # ERP
    resources :parts, only: %i[index show create] do
      get :requirements, on: :member
    end
    resources :work_orders, only: %i[index show create] do
      post :transition, on: :member
    end

    # Lab systems
    get "activity", to: "activity#index"

    # Cross-session analytics
    scope :analytics, controller: :analytics do
      get :overview
      get :stability
      get :heatmap
      get :behavior
    end
  end
end
