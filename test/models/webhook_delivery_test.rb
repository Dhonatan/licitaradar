require "test_helper"

class WebhookDeliveryTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  URL = "https://hooks.example.com/licitaradar".freeze

  setup do
    @endpoint = create_webhook_endpoint(create_user, url: URL)
    @payload = { id: "evt", type: "saved_search.matches", data: { total_count: 1 } }.to_json
  end

  def create_delivery(event: WebhookDelivery::MATCHES_EVENT, **attributes)
    @endpoint.deliveries.create!(event: event, event_id: SecureRandom.uuid, payload: @payload, **attributes)
  end

  test "a 2xx answer closes the delivery as succeeded, with a signed request" do
    request = nil
    stub_request(:post, URL).with { |sent| request = sent }.to_return(status: 204)
    delivery = create_delivery

    freeze_time do
      assert delivery.attempt!

      assert delivery.reload.succeeded?
      assert_equal 1, delivery.attempts
      assert_equal 204, delivery.response_code
      assert_nil delivery.error_message
      assert_equal Time.current, delivery.completed_at
      assert_equal Time.current, @endpoint.reload.last_succeeded_at
      assert_equal Time.current.to_i.to_s, request.headers["X-Licitaradar-Timestamp"]
    end
    assert_equal @payload, request.body
    assert_equal "application/json", request.headers["Content-Type"]
    assert_equal "saved_search.matches", request.headers["X-Licitaradar-Event"]
    assert_equal delivery.event_id, request.headers["X-Licitaradar-Delivery"]
    signature = request.headers["X-Licitaradar-Signature"]
    assert Webhooks::Signature.valid?(signature, @endpoint.secret, request.body)
    assert_not Webhooks::Signature.valid?(signature, "whsec_outro", request.body)
    assert_no_enqueued_jobs
  end

  test "a failed attempt is retried later with backoff" do
    stub_request(:post, URL).to_return(status: 500, body: "Erro interno")
    delivery = create_delivery

    freeze_time do
      assert_enqueued_with(job: DeliverWebhookJob, args: [ delivery ], at: 1.minute.from_now) do
        assert_not delivery.attempt!
      end

      assert delivery.reload.pending?
      assert_equal 1, delivery.attempts
      assert_equal 500, delivery.response_code
      assert_equal "Erro interno", delivery.response_body
      assert_equal "Resposta HTTP 500", delivery.error_message
      assert_equal 1.minute.from_now, delivery.next_attempt_at
    end

    delivery.update!(attempts: 2)
    freeze_time do
      assert_enqueued_with(job: DeliverWebhookJob, at: 30.minutes.from_now) { delivery.attempt! }
    end
  end

  test "network errors are recorded and retried" do
    stub_request(:post, URL).to_timeout
    delivery = create_delivery

    assert_enqueued_jobs 1, only: DeliverWebhookJob do
      delivery.attempt!
    end

    assert delivery.reload.pending?
    assert_nil delivery.response_code
    assert_match(/Timeout/, delivery.error_message)
  end

  test "the last failed attempt closes the delivery and counts against the endpoint" do
    stub_request(:post, URL).to_return(status: 410)
    delivery = create_delivery(attempts: WebhookDelivery::MAX_ATTEMPTS - 1)

    assert_no_enqueued_jobs only: DeliverWebhookJob do
      delivery.attempt!
    end

    assert delivery.reload.failed?
    assert_equal WebhookDelivery::MAX_ATTEMPTS, delivery.attempts
    assert delivery.completed_at.present?
    assert_nil delivery.next_attempt_at
    assert_equal 1, @endpoint.reload.consecutive_failures
  end

  test "the endpoint is turned off after deliveries keep failing" do
    stub_request(:post, URL).to_return(status: 503)
    @endpoint.update_columns(consecutive_failures: WebhookEndpoint::MAX_CONSECUTIVE_FAILURES - 1)

    create_delivery(attempts: WebhookDelivery::MAX_ATTEMPTS - 1).attempt!

    assert_not @endpoint.reload.active?
    assert_enqueued_jobs 1, only: ActionMailer::MailDeliveryJob
  end

  test "the test event is tried once and its failure does not count" do
    stub_request(:post, URL).to_return(status: 500)
    delivery = create_delivery(event: WebhookDelivery::TEST_EVENT)

    assert_no_enqueued_jobs { delivery.attempt! }

    assert delivery.reload.failed?
    assert_equal 0, @endpoint.reload.consecutive_failures
  end

  test "nothing is sent to an endpoint that was turned off, except the test event" do
    stub_request(:post, URL).to_return(status: 200)
    @endpoint.update!(active: false)
    delivery = create_delivery

    assert_not delivery.attempt!

    assert delivery.reload.failed?
    assert_equal 0, delivery.attempts
    assert_match "desativado", delivery.error_message
    assert_not_requested :post, URL

    assert create_delivery(event: WebhookDelivery::TEST_EVENT).attempt!
  end

  test "a URL that now points to a private address fails at once, without a request" do
    @endpoint.update_column(:url, "https://interno.example.com/hook")
    delivery = create_delivery

    assert_no_enqueued_jobs { delivery.attempt! }

    assert delivery.reload.failed?
    assert_match "non-public address", delivery.error_message
    assert_equal 1, @endpoint.reload.consecutive_failures
  end

  test "finished deliveries are not attempted again" do
    delivery = create_delivery(status: "succeeded")

    assert_not delivery.attempt!
    assert_equal 0, delivery.reload.attempts
  end

  test "validates the event" do
    assert_not @endpoint.deliveries.new(event: "outro", event_id: SecureRandom.uuid, payload: "{}").valid?
  end
end
