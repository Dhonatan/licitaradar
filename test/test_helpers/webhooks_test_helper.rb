# Webhook URLs are checked against DNS (Webhooks::AddressGuard). Tests never use DNS:
# every host resolves to one fixed public address, except a few fictional ones.
module WebhooksTestHelper
  PUBLIC_ADDRESS = "93.184.215.14".freeze
  ADDRESSES = {
    "interno.example.com" => [ "10.0.0.8" ],
    "nao-existe.example.com" => []
  }.freeze

  Webhooks::AddressGuard.resolver = ->(host) { ADDRESSES.fetch(host, [ PUBLIC_ADDRESS ]) }

  def create_webhook_endpoint(user, url: "https://hooks.example.com/licitaradar", **attributes)
    user.webhook_endpoints.create!(url: url, **attributes)
  end
end
