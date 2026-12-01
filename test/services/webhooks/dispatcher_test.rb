require "test_helper"

class Webhooks::DispatcherTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = create_user
    @buffet = @user.saved_searches.create!(name: "Buffet", query: "buffet")
    @palco = @user.saved_searches.create!(name: "Palco", query: "palco")
    @crm = create_webhook_endpoint(@user, url: "https://crm.example.com/hooks/licitaradar")
    @planilha = create_webhook_endpoint(@user, url: "https://planilha.example.com/webhook")
    create_webhook_endpoint(@user, url: "https://desligado.example.com/").update!(active: false)
    create_webhook_endpoint(create_user, url: "https://outra-conta.example.com/")
  end

  test "the digest sends one event per saved search with news to every active webhook" do
    buffet = create_open_tender(object_description: "Serviço de buffet para eventos")
    create_open_tender(object_description: "Locação de palco e som")

    assert_enqueued_jobs 4, only: DeliverWebhookJob do
      SavedSearches::Digest.new(@user).deliver
    end

    deliveries = WebhookDelivery.order(:id).to_a
    assert_equal [ @crm.id, @crm.id, @planilha.id, @planilha.id ].sort, deliveries.map(&:webhook_endpoint_id).sort
    assert deliveries.all?(&:pending?)
    assert_equal 2, deliveries.map(&:event_id).uniq.size, "one event per search, shared by the endpoints"

    event = JSON.parse(deliveries.find { |delivery| JSON.parse(delivery.payload).dig("data", "saved_search", "id") == @buffet.id }.payload)
    assert_equal "saved_search.matches", event["type"]
    assert_match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/, event["id"])
    assert event["created_at"].present?
    data = event["data"]
    assert_equal "Buffet", data.dig("saved_search", "name")
    assert_equal "buffet", data.dig("saved_search", "criteria", "q")
    assert_equal 1, data["total_count"]
    assert_equal 0, data["remaining_count"]
    assert_equal [ buffet.id ], data["tenders"].map { |tender| tender["id"] }
    assert_equal "Serviço de buffet para eventos", data["tenders"].first["object"]
    assert_equal "http://example.com/licitacoes/#{buffet.to_param}", data["tenders"].first.dig("links", "page")
    assert_equal "http://example.com/api/v1/tenders/#{buffet.id}", data["tenders"].first.dig("links", "self")
  end

  test "nothing is sent when there is no news or no active webhook" do
    assert_no_enqueued_jobs only: DeliverWebhookJob do
      SavedSearches::Digest.new(@user).deliver
    end

    create_open_tender(object_description: "Serviço de buffet")
    @user.webhook_endpoints.update_all(active: false)
    assert_no_enqueued_jobs only: DeliverWebhookJob do
      SavedSearches::Digest.new(@user).deliver
    end
    assert_equal 0, WebhookDelivery.count
  end

  test "the daily digest job delivers the webhooks of every user" do
    stub_request(:post, @crm.url).to_return(status: 200)
    stub_request(:post, @planilha.url).to_return(status: 500)
    create_open_tender(object_description: "Serviço de buffet")

    # at: only the first attempts run now; the retry stays scheduled.
    perform_enqueued_jobs(only: DeliverWebhookJob, at: Time.current) { SendDailyDigestsJob.perform_now }

    assert @crm.deliveries.sole.succeeded?
    planilha = @planilha.deliveries.sole
    assert planilha.pending?
    assert_equal 1, planilha.attempts
    assert_enqueued_with(job: DeliverWebhookJob, args: [ planilha ])
  end

  test "ping creates one test delivery, also for an endpoint that is off" do
    @crm.update!(active: false)

    delivery = nil
    assert_enqueued_with(job: DeliverWebhookJob) do
      delivery = Webhooks::Dispatcher.ping(@crm)
    end

    assert_equal "ping", delivery.event
    event = JSON.parse(delivery.payload)
    assert_equal "ping", event["type"]
    assert_equal delivery.event_id, event["id"]
    assert_equal({ "id" => @crm.id, "url" => @crm.url, "description" => nil }, event.dig("data", "webhook"))
  end

  test "old finished deliveries are pruned when new ones are created" do
    old = @crm.deliveries.create!(event: "ping", event_id: SecureRandom.uuid, payload: "{}", status: "succeeded", created_at: 40.days.ago)

    Webhooks::Dispatcher.ping(@crm)

    assert_not WebhookDelivery.exists?(old.id)
  end
end
