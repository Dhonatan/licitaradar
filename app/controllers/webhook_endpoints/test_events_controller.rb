module WebhookEndpoints
  # "Enviar evento de teste": queues a `ping` delivery (tried once) to the endpoint.
  class TestEventsController < ApplicationController
    rate_limit to: 10, within: 10.minutes, by: -> { Current.user.id },
               with: -> { redirect_to webhook_endpoint_path(params[:webhook_endpoint_id]), alert: "Muitos eventos de teste seguidos. Tente de novo em alguns minutos." }

    def create
      webhook_endpoint = Current.user.webhook_endpoints.find(params[:webhook_endpoint_id])
      Webhooks::Dispatcher.ping(webhook_endpoint)

      redirect_to webhook_endpoint, notice: "Evento de teste enviado. O resultado aparece no histórico em alguns segundos (atualize a página)."
    end
  end
end
