require "openssl"

module Webhooks
  # Signature of a webhook request: HMAC-SHA256 of "<timestamp>.<body>" with the
  # endpoint's secret, sent as
  #
  #   X-LicitaRadar-Signature: t=1764417600,v1=5257a869e7ecebeda32affa62cdca3fa51cad7e77a0e56ff536d0ce8e108d8bd
  #
  # The timestamp (Unix seconds) is part of the signed text, so a captured request can't
  # be replayed later with a new timestamp. Receivers recompute the HMAC over the raw body
  # and reject old timestamps (see docs/WEBHOOKS.md).
  module Signature
    HEADER = "X-LicitaRadar-Signature".freeze
    SCHEME = "v1".freeze
    # How old (or how far in the future) a timestamp may be when verifying, in seconds.
    DEFAULT_TOLERANCE = 300

    module_function

    def compute(secret, timestamp, body)
      OpenSSL::HMAC.hexdigest("SHA256", secret.to_s, "#{Integer(timestamp)}.#{body}")
    end

    # The header value for a request sent at `timestamp` (Integer or Time).
    def header(secret, timestamp, body)
      timestamp = timestamp.to_i
      "t=#{timestamp},#{SCHEME}=#{compute(secret, timestamp, body)}"
    end

    # True when `header` holds a v1 signature of `body` made with `secret` and a timestamp
    # within `tolerance` seconds of `now`. Several v1 values are accepted (any may match).
    def valid?(header, secret, body, now: Time.now, tolerance: DEFAULT_TOLERANCE)
      values = parse(header)
      timestamp = values.fetch("t", []).first
      return false unless timestamp&.match?(/\A\d{1,12}\z/)
      return false if (now.to_i - timestamp.to_i).abs > tolerance

      expected = compute(secret, timestamp.to_i, body)
      values.fetch(SCHEME, []).any? { |signature| secure_compare(expected, signature) }
    end

    # "t=1,v1=abc,v1=def" => { "t" => [ "1" ], "v1" => [ "abc", "def" ] }
    def parse(header)
      header.to_s.split(",").each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |part, values|
        key, value = part.strip.split("=", 2)
        values[key] << value if key && value
      end
    end

    def secure_compare(expected, given)
      expected.bytesize == given.bytesize && OpenSSL.fixed_length_secure_compare(expected, given)
    end
  end
end
