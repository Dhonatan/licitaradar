require "test_helper"

class DeliverWebhookJobTest < ActiveJob::TestCase
  setup do
    @endpoint = create_webhook_endpoint(create_user)
    @delivery = @endpoint.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}")
  end

  test "makes an attempt of the delivery" do
    stub_request(:post, @endpoint.url).to_return(status: 200)

    DeliverWebhookJob.perform_now(@delivery)

    assert @delivery.reload.succeeded?
  end

  test "drops deliveries deleted before the job ran" do
    @delivery.deliver_later
    @endpoint.destroy

    assert_nothing_raised { perform_enqueued_jobs }
    assert_not_requested :post, @endpoint.url
  end

  test "retries run through the queue until the endpoint answers" do
    stub_request(:post, @endpoint.url).to_return({ status: 500 }, { status: 500 }, { status: 202 })
    delivery = @endpoint.deliveries.create!(event: "saved_search.matches", event_id: SecureRandom.uuid, payload: "{}")

    perform_enqueued_jobs { delivery.deliver_later }

    assert delivery.reload.succeeded?
    assert_equal 3, delivery.attempts
    assert_requested :post, @endpoint.url, times: 3
  end
end
