module WebhookEndpoints
  # "Gerar novo segredo": the old secret stops signing at once.
  class SecretsController < ApplicationController
    def create
      webhook_endpoint = Current.user.webhook_endpoints.find(params[:webhook_endpoint_id])
      webhook_endpoint.regenerate_secret!

      redirect_to webhook_endpoint, notice: "Novo segredo gerado. Atualize-o no sistema que recebe os eventos: o anterior não vale mais."
    end
  end
end
