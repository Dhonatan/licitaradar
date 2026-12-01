require "test_helper"

class WebhookEndpointTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @user = create_user
  end

  test "is created with a signing secret, active and with normalized fields" do
    endpoint = @user.webhook_endpoints.create!(url: "  https://hooks.example.com/licitaradar  ", description: "  CRM   comercial ")

    assert endpoint.active?
    assert_equal "https://hooks.example.com/licitaradar", endpoint.url
    assert_equal "CRM comercial", endpoint.description
    assert_match(/\Awhsec_[1-9A-HJ-NP-Za-km-z]{32}\z/, endpoint.secret)
    assert_equal 0, endpoint.consecutive_failures
    assert_equal "CRM comercial", endpoint.display_name
    assert_equal "hooks.example.com", @user.webhook_endpoints.create!(url: "https://hooks.example.com/b", description: " ").display_name
  end

  test "only public https URLs are accepted" do
    {
      "" => "não pode ficar em branco",
      "hooks.example.com/x" => "não é uma URL válida",
      "http://hooks.example.com/x" => "precisa começar com https://",
      "https://usuario:senha@hooks.example.com/" => "não pode conter usuário e senha",
      "https://nao-existe.example.com/" => "não foi encontrada: confira o domínio",
      "https://interno.example.com/" => "aponta para um endereço privado ou local, o que não é permitido",
      "https://127.0.0.1/" => "aponta para um endereço privado ou local, o que não é permitido",
      "https://169.254.169.254/latest/meta-data" => "aponta para um endereço privado ou local, o que não é permitido",
      "https://[::1]:3000/" => "aponta para um endereço privado ou local, o que não é permitido"
    }.each do |url, message|
      endpoint = @user.webhook_endpoints.new(url: url)

      assert_not endpoint.valid?, "accepted #{url.inspect}"
      assert_includes endpoint.errors[:url], message, url
    end
  end

  test "the URL is only checked again when it changes" do
    endpoint = create_webhook_endpoint(@user)
    endpoint.update_column(:url, "https://interno.example.com/")

    assert endpoint.update(description: "Outro nome")
    assert_not endpoint.update(url: "https://interno.example.com/outro")
  end

  test "a user has at most MAX_PER_USER webhooks" do
    WebhookEndpoint::MAX_PER_USER.times { |index| create_webhook_endpoint(@user, url: "https://hooks.example.com/#{index}") }

    endpoint = @user.webhook_endpoints.new(url: "https://hooks.example.com/mais-um")

    assert_not endpoint.valid?
    assert_match "5 webhooks", endpoint.errors[:base].first
    assert create_webhook_endpoint(create_user).persisted?
  end

  test "regenerate_secret! replaces the secret" do
    endpoint = create_webhook_endpoint(@user)
    old_secret = endpoint.secret

    endpoint.regenerate_secret!

    assert_not_equal old_secret, endpoint.reload.secret
    assert endpoint.secret.start_with?("whsec_")
  end

  test "turns itself off after MAX_CONSECUTIVE_FAILURES failures in a row and e-mails its owner" do
    endpoint = create_webhook_endpoint(@user)
    now = Time.current

    (WebhookEndpoint::MAX_CONSECUTIVE_FAILURES - 1).times { assert_not endpoint.record_failure!(now) }
    assert endpoint.reload.active?

    assert_enqueued_emails 1 do
      assert endpoint.record_failure!(now)
    end
    endpoint.reload
    assert_not endpoint.active?
    assert_equal WebhookEndpoint::MAX_CONSECUTIVE_FAILURES, endpoint.consecutive_failures
    assert_in_delta now, endpoint.disabled_at, 1
    assert_in_delta now, endpoint.last_failed_at, 1
    assert_match "5 entregas seguidas falharam", endpoint.disabled_reason

    assert_no_enqueued_emails do
      assert_not endpoint.record_failure!(now)
    end
  end

  test "a success ends the failure streak" do
    endpoint = create_webhook_endpoint(@user)
    3.times { endpoint.record_failure! }

    endpoint.record_success!

    assert_equal 0, endpoint.reload.consecutive_failures
    assert endpoint.last_succeeded_at.present?
  end

  test "turning it off by hand records it, turning it on clears the streak" do
    endpoint = create_webhook_endpoint(@user)

    endpoint.update!(active: false)
    assert endpoint.disabled_at.present?
    assert_equal "Desativado por você.", endpoint.disabled_reason

    endpoint.update_columns(consecutive_failures: 5)
    endpoint.update!(active: true)
    assert_equal 0, endpoint.consecutive_failures
    assert_nil endpoint.disabled_at
    assert_nil endpoint.disabled_reason
  end

  test "prune_deliveries deletes finished deliveries older than the retention" do
    endpoint = create_webhook_endpoint(@user)
    old_finished = endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}", status: "failed", created_at: 31.days.ago)
    old_pending = endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}", created_at: 31.days.ago)
    recent = endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}", status: "succeeded")

    assert_equal 1, endpoint.prune_deliveries

    assert_not WebhookDelivery.exists?(old_finished.id)
    assert WebhookDelivery.exists?(old_pending.id)
    assert WebhookDelivery.exists?(recent.id)
  end

  test "deleting a user or an endpoint deletes the deliveries" do
    endpoint = create_webhook_endpoint(@user)
    endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}")

    @user.destroy

    assert_equal 0, WebhookEndpoint.count
    assert_equal 0, WebhookDelivery.count
  end
end
