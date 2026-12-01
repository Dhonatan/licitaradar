require "test_helper"
require Rails.root.join("test/mailers/previews/webhook_mailer_preview").to_s

class WebhookMailerTest < ActionMailer::TestCase
  test "disabled tells the owner which webhook was turned off and links to it" do
    endpoint = create_webhook_endpoint(create_user(email_address: "ana@example.com"), description: "CRM comercial")
    endpoint.update_columns(consecutive_failures: 5)

    mail = WebhookMailer.disabled(endpoint)

    assert_equal [ "ana@example.com" ], mail.to
    assert_equal "Webhook desativado: CRM comercial", mail.subject
    [ mail.html_part.body.to_s, mail.text_part.body.to_s ].each do |body|
      assert_includes body, "https://hooks.example.com/licitaradar"
      assert_includes body, "últimas 5 entregas falharam"
      assert_includes body, "http://example.com/webhooks/#{endpoint.id}"
      assert_not_includes body, endpoint.secret
    end
  end

  test "preview renders" do
    create_user

    assert_includes WebhookMailerPreview.new.disabled.subject, "Webhook desativado"
  end
end
