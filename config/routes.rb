Rails.application.routes.draw do
  # Load balancers and uptime monitors use this to check the app booted.
  get "up" => "rails/health#show", as: :rails_health_check

  # Admin status page (basic auth with STATUS_USERNAME / STATUS_PASSWORD).
  get "status" => "status#show", as: :status

  resource :session, only: %i[ new create destroy ]
  resource :registration, only: %i[ new create ]
  resources :passwords, param: :token, only: %i[ new create edit update ]
  resources :email_confirmations, param: :token, only: %i[ new create show ]
  resource :account, only: %i[ show update ]
  resource :reminder_settings, only: :update

  # Public landing pages: open tenders of a state (/licitacoes/pe) and of a niche. UFs are
  # two letters and tender ids start with a digit, so they share /licitacoes/.
  get "licitacoes/:uf" => "states#show", as: :state, constraints: { uf: /[a-zA-Z]{2}/ }
  get "nichos/:slug" => "niches#show", as: :niche

  # Search (/licitacoes) and tender pages (/licitacoes/42-servico-de-buffet, see Tender#to_param).
  resources :tenders, only: %i[ index show ], path: "licitacoes", constraints: { id: /\d+(?:-[\w-]*)?/ } do
    # Documents and items, loaded into the tender page by a lazy Turbo Frame.
    get :details, on: :member
    # "Acompanhar" button. GET only sends signed-out users back to the tender after login.
    resource :watch, only: %i[ show create destroy ] do
      # Private note of a watched tender, edited inline (Turbo Frame).
      resource :note, only: %i[ show edit update ], module: :watches
    end
  end

  # Search engines: robots.txt and XML sitemaps (sitemap index + one file per kind of page).
  get "robots.txt" => "robots#show", as: :robots, format: false
  get "sitemap.xml" => "sitemaps#index", as: :sitemap_index, format: false, defaults: { format: :xml }
  get "sitemaps/:name.xml" => "sitemaps#show", as: :sitemap, format: false, defaults: { format: :xml },
      constraints: { name: /paginas|(?:orgaos|licitacoes)-[1-9]\d{0,4}/ }

  # Public statistics of the open tenders, computed once a day.
  get "estatisticas" => "statistics#show", as: :statistics

  # Public agency pages ("órgãos"), by CNPJ digits.
  get "orgaos/:cnpj" => "agencies#show", as: :agency, constraints: { cnpj: /\d{14}/ }

  # Old tender URLs (/tenders, /tenders/42, /tenders.csv?...), still in e-mails sent before
  # November 2026, redirect permanently to /licitacoes.
  get "tenders(/*path)", to: redirect { |path_params, request|
    path = [ "/licitacoes", path_params[:path] ].compact.join("/")
    path += ".#{path_params[:format]}" if path_params[:format].present?
    request.query_string.present? ? "#{path}?#{request.query_string}" : path
  }

  # "Minhas licitações": the watched tenders.
  resources :watches, only: :index, path: "minhas-licitacoes"
  # Secret iCalendar feed of the watched deadlines, and the button that replaces its token.
  get "calendario/:token.ics" => "calendar_feeds#show", as: :calendar_feed, format: false
  resource :calendar_token, only: :create
  resources :saved_searches, except: :show
  resources :api_tokens, only: %i[ index create destroy ]
  # Outgoing webhooks (docs/WEBHOOKS.md): endpoints with their delivery log, the test event
  # button and a new signing secret.
  resources :webhook_endpoints, path: "webhooks", only: %i[ index create show update destroy ] do
    scope module: :webhook_endpoints do
      resource :test_event, only: :create
      resource :secret, only: :create
    end
  end

  # Unsubscribe links of the daily digest (signed token, no login).
  get "unsubscribe/:token" => "unsubscribes#show", as: :unsubscribe
  post "unsubscribe/:token" => "unsubscribes#create"

  # JSON API (docs/API.md), bearer-token authentication.
  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :tenders, only: %i[ index show ]
      resources :saved_searches, only: %i[ index show create update destroy ] do
        # Tenders already sent for the search (daily digest).
        get :notifications, on: :member
      end
      resources :watches, only: %i[ index create destroy ]
      # Reference lists for building search forms.
      resources :niches, only: :index
      resources :modalities, only: :index
      resources :states, only: :index
    end
  end

  root "pages#home"
end
