require "test_helper"

class WebhookEndpointsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @user = create_user
  end

  test "requires a login" do
    endpoint = create_webhook_endpoint(@user)

    get webhook_endpoints_path
    assert_redirected_to new_session_path
    post webhook_endpoints_path, params: { webhook_endpoint: { url: "https://hooks.example.com/novo" } }
    assert_redirected_to new_session_path
    get webhook_endpoint_path(endpoint)
    assert_redirected_to new_session_path
    post webhook_endpoint_test_event_path(endpoint)
    assert_redirected_to new_session_path

    assert_equal 1, WebhookEndpoint.count
    assert_equal 0, WebhookDelivery.count
  end

  test "index lists only the user's webhooks" do
    mine = create_webhook_endpoint(@user, description: "CRM comercial")
    create_webhook_endpoint(create_user, description: "De outra pessoa")
    sign_in_as @user

    get webhook_endpoints_path

    assert_response :success
    assert_select "title", "Webhooks — LicitaRadar"
    assert_select "#webhooks tbody tr", 1
    assert_select "##{ActionView::RecordIdentifier.dom_id(mine)}" do
      assert_select "a[href=?]", webhook_endpoint_path(mine), "CRM comercial"
      assert_select ".badge", "ativo"
    end
    assert_no_match mine.secret, response.body
    assert_no_match "De outra pessoa", response.body
  end

  test "create saves the webhook and shows its secret" do
    sign_in_as @user

    post webhook_endpoints_path, params: { webhook_endpoint: { url: "https://hooks.example.com/licitaradar", description: "CRM" } }

    endpoint = @user.webhook_endpoints.sole
    assert_redirected_to webhook_endpoint_path(endpoint)
    follow_redirect!
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "#webhook-secret code", endpoint.secret
    assert_select ".flash--notice", /Webhook criado/
  end

  test "create refuses private addresses and plain http" do
    sign_in_as @user

    post webhook_endpoints_path, params: { webhook_endpoint: { url: "https://interno.example.com/hook" } }
    assert_response :unprocessable_content
    assert_select ".form-errors", /endereço privado ou local/

    post webhook_endpoints_path, params: { webhook_endpoint: { url: "http://hooks.example.com/hook" } }
    assert_response :unprocessable_content
    assert_select ".form-errors", /https:\/\//

    assert_equal 0, WebhookEndpoint.count
  end

  test "show lists the latest deliveries with their outcome" do
    endpoint = create_webhook_endpoint(@user)
    endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}", status: "succeeded", attempts: 1, response_code: 200)
    endpoint.deliveries.create!(event: "saved_search.matches", event_id: SecureRandom.uuid, payload: "{}", status: "failed", attempts: 6,
                                response_code: 500, error_message: "Resposta HTTP 500")
    endpoint.deliveries.create!(event: "saved_search.matches", event_id: SecureRandom.uuid, payload: "{}", attempts: 1,
                                next_attempt_at: 5.minutes.from_now, error_message: "Net::ReadTimeout")
    sign_in_as @user

    get webhook_endpoint_path(endpoint)

    assert_response :success
    assert_select "#webhook-deliveries tbody tr", 3
    assert_select "#webhook-deliveries .badge", "entregue"
    assert_select "#webhook-deliveries .badge", "falhou"
    assert_select "#webhook-deliveries .badge", /nova tentativa em/
    assert_select ".delivery-error", "Resposta HTTP 500"
    assert_select ".delivery-error", "Net::ReadTimeout"
  end

  test "another user's webhook is not found" do
    other = create_webhook_endpoint(create_user)
    sign_in_as @user

    get webhook_endpoint_path(other)
    assert_response :not_found
    patch webhook_endpoint_path(other), params: { webhook_endpoint: { active: false } }
    assert_response :not_found
    post webhook_endpoint_test_event_path(other)
    assert_response :not_found
    post webhook_endpoint_secret_path(other)
    assert_response :not_found
    delete webhook_endpoint_path(other)
    assert_response :not_found

    assert other.reload.active?
  end

  test "update edits the URL and description, and turns the webhook off and on" do
    endpoint = create_webhook_endpoint(@user)
    sign_in_as @user

    patch webhook_endpoint_path(endpoint), params: { webhook_endpoint: { url: "https://novo.example.com/hook", description: "Planilha" } }
    assert_redirected_to webhook_endpoint_path(endpoint)
    assert_equal "https://novo.example.com/hook", endpoint.reload.url
    assert_equal "Planilha", endpoint.description

    patch webhook_endpoint_path(endpoint), params: { webhook_endpoint: { active: false } }
    assert_not endpoint.reload.active?
    follow_redirect!
    assert_select ".webhook-alert", /Desativado por você/
    assert_select "button", "Reativar"

    endpoint.update_columns(consecutive_failures: 5)
    patch webhook_endpoint_path(endpoint), params: { webhook_endpoint: { active: true } }
    assert endpoint.reload.active?
    assert_equal 0, endpoint.consecutive_failures
  end

  test "update with an invalid URL shows the error and keeps the old one" do
    endpoint = create_webhook_endpoint(@user)
    sign_in_as @user

    patch webhook_endpoint_path(endpoint), params: { webhook_endpoint: { url: "https://127.0.0.1/hook" } }

    assert_response :unprocessable_content
    assert_select ".form-errors", /endereço privado ou local/
    assert_equal "https://hooks.example.com/licitaradar", endpoint.reload.url
  end

  test "the test event button queues a ping" do
    endpoint = create_webhook_endpoint(@user)
    sign_in_as @user

    assert_enqueued_jobs 1, only: DeliverWebhookJob do
      post webhook_endpoint_test_event_path(endpoint)
    end

    assert_redirected_to webhook_endpoint_path(endpoint)
    assert_equal "ping", endpoint.deliveries.sole.event
  end

  test "the test event button is rate limited" do
    endpoint = create_webhook_endpoint(@user)
    sign_in_as @user

    10.times { post webhook_endpoint_test_event_path(endpoint) }
    post webhook_endpoint_test_event_path(endpoint)

    assert_redirected_to webhook_endpoint_path(endpoint)
    assert_equal "Muitos eventos de teste seguidos. Tente de novo em alguns minutos.", flash[:alert]
    assert_equal 10, endpoint.deliveries.count
  end

  test "a new secret replaces the old one" do
    endpoint = create_webhook_endpoint(@user)
    old_secret = endpoint.secret
    sign_in_as @user

    post webhook_endpoint_secret_path(endpoint)

    assert_redirected_to webhook_endpoint_path(endpoint)
    assert_not_equal old_secret, endpoint.reload.secret
  end

  test "destroy deletes the webhook and its deliveries" do
    endpoint = create_webhook_endpoint(@user)
    endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}")
    sign_in_as @user

    delete webhook_endpoint_path(endpoint)

    assert_redirected_to webhook_endpoints_path
    assert_equal 0, WebhookEndpoint.count
    assert_equal 0, WebhookDelivery.count
  end
end
