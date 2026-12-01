class WebhookMailer < ApplicationMailer
  # The endpoint was turned off after too many failed deliveries (WebhookEndpoint#record_failure!).
  def disabled(endpoint)
    @endpoint = endpoint

    mail to: endpoint.user.email_address, subject: "Webhook desativado: #{endpoint.display_name.truncate(60)}"
  end
end
