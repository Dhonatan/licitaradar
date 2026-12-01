# Preview at http://localhost:3000/rails/mailers/webhook_mailer/disabled
class WebhookMailerPreview < ActionMailer::Preview
  def disabled
    user = User.take || User.new(email_address: "pessoa@example.com")
    endpoint = WebhookEndpoint.new(id: 1, user: user, url: "https://hooks.example.com/licitaradar", description: "CRM comercial",
                                   consecutive_failures: WebhookEndpoint::MAX_CONSECUTIVE_FAILURES)

    WebhookMailer.disabled(endpoint)
  end
end
