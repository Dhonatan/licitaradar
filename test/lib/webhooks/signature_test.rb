require_relative "../../lib_helper"

class Webhooks::SignatureTest < Minitest::Test
  SECRET = "whsec_teste123".freeze
  BODY = '{"id":"evt_1","type":"ping"}'.freeze
  NOW = Time.at(1_764_417_600)

  def test_computes_the_hmac_of_timestamp_dot_body
    expected = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "1764417600.#{BODY}")

    assert_equal expected, Webhooks::Signature.compute(SECRET, 1_764_417_600, BODY)
    assert_equal 64, expected.length
  end

  def test_header_has_the_timestamp_and_the_v1_signature
    header = Webhooks::Signature.header(SECRET, NOW, BODY)

    assert_equal "t=1764417600,v1=#{Webhooks::Signature.compute(SECRET, 1_764_417_600, BODY)}", header
  end

  def test_valid_signature_is_accepted
    header = Webhooks::Signature.header(SECRET, NOW, BODY)

    assert Webhooks::Signature.valid?(header, SECRET, BODY, now: NOW + 60)
  end

  def test_changed_body_wrong_secret_or_forged_timestamp_are_rejected
    header = Webhooks::Signature.header(SECRET, NOW, BODY)
    signature = header.split("v1=").last

    refute Webhooks::Signature.valid?(header, SECRET, BODY.sub("ping", "pong"), now: NOW)
    refute Webhooks::Signature.valid?(header, "whsec_outro", BODY, now: NOW)
    refute Webhooks::Signature.valid?("t=1764417700,v1=#{signature}", SECRET, BODY, now: NOW)
  end

  def test_old_or_future_timestamps_are_rejected
    header = Webhooks::Signature.header(SECRET, NOW, BODY)

    refute Webhooks::Signature.valid?(header, SECRET, BODY, now: NOW + 301)
    refute Webhooks::Signature.valid?(header, SECRET, BODY, now: NOW - 301)
    assert Webhooks::Signature.valid?(header, SECRET, BODY, now: NOW + 3600, tolerance: 3600)
  end

  def test_malformed_headers_are_rejected
    [ nil, "", "v1=abc", "t=abc,v1=abc", "t=1764417600", "t=1764417600,v1=", "t=1764417600,v0=abc" ].each do |header|
      refute Webhooks::Signature.valid?(header, SECRET, BODY, now: NOW), "accepted #{header.inspect}"
    end
  end

  def test_any_of_several_v1_signatures_may_match
    good = Webhooks::Signature.compute(SECRET, NOW, BODY)

    assert Webhooks::Signature.valid?("t=#{NOW.to_i}, v1=#{"0" * 64}, v1=#{good}", SECRET, BODY, now: NOW)
  end
end
