# "Webhooks": a signed-in user's endpoints (docs/WEBHOOKS.md). The page of an endpoint
# shows its signing secret, its latest deliveries and the buttons to send a test event,
# generate a new secret, turn it off/on and delete it.
class WebhookEndpointsController < ApplicationController
  DELIVERIES_SHOWN = 50

  # Saving a URL resolves its host (Webhooks::AddressGuard): keep it cheap to abuse.
  rate_limit to: 20, within: 10.minutes, only: %i[ create update ], by: -> { Current.user.id },
             with: -> { redirect_to webhook_endpoints_path, alert: "Muitas alterações seguidas. Tente de novo em alguns minutos." }

  before_action :set_webhook_endpoint, only: %i[ show update destroy ]
  # The page shows the secret: never cache it.
  before_action -> { response.headers["Cache-Control"] = "no-store" }, only: %i[ show update ]

  def index
    @webhook_endpoints = Current.user.webhook_endpoints.newest_first
    @webhook_endpoint = Current.user.webhook_endpoints.new
  end

  def create
    @webhook_endpoint = Current.user.webhook_endpoints.new(params.expect(webhook_endpoint: [ :url, :description ]))

    if @webhook_endpoint.save
      redirect_to @webhook_endpoint, notice: "Webhook criado. Use o segredo abaixo para conferir as assinaturas e envie um evento de teste."
    else
      @webhook_endpoints = Current.user.webhook_endpoints.newest_first
      render :index, status: :unprocessable_content
    end
  end

  def show
    @deliveries = @webhook_endpoint.deliveries.newest_first.limit(DELIVERIES_SHOWN)
  end

  def update
    attributes = params.expect(webhook_endpoint: [ :url, :description, :active ])

    if @webhook_endpoint.update(attributes)
      redirect_to @webhook_endpoint, notice: update_notice(attributes)
    else
      @deliveries = @webhook_endpoint.deliveries.newest_first.limit(DELIVERIES_SHOWN)
      render :show, status: :unprocessable_content
    end
  end

  def destroy
    @webhook_endpoint.destroy
    redirect_to webhook_endpoints_path, notice: "Webhook “#{@webhook_endpoint.display_name}” excluído.", status: :see_other
  end

  private
    def set_webhook_endpoint
      @webhook_endpoint = Current.user.webhook_endpoints.find(params[:id])
    end

    def update_notice(attributes)
      return "Webhook atualizado." unless attributes.key?(:active)

      @webhook_endpoint.active? ? "Webhook reativado." : "Webhook desativado: nenhum evento será enviado até você reativá-lo."
    end
end
