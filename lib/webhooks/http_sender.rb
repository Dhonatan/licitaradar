require "net/http"
require "openssl"
require "uri"

module Webhooks
  # POSTs a webhook body to an endpoint URL checked by AddressGuard:
  #
  # - connects to the address the guard checked (never resolves the host again), with
  #   TLS verified against the host name;
  # - ignores HTTP(S)_PROXY variables (a proxy would reach addresses the guard refused);
  # - never follows redirects (a 3xx is a failed delivery);
  # - short timeouts, and stops reading answers after MAX_READ_BYTES or READ_DEADLINE.
  #
  # Network problems never raise: they come back as a Result with `error`.
  #
  #   result = Webhooks::HttpSender.new.post(url, body, { "X-LicitaRadar-Event" => "ping" })
  #   result.success?  # 2xx
  #   result.status    # 500, or nil when no answer arrived
  #   result.error     # "Net::OpenTimeout: ...", or nil
  class HttpSender
    Result = Struct.new(:status, :body, :error, :blocked, keyword_init: true) do
      def success?
        !status.nil? && status.between?(200, 299)
      end

      # A refused address is not worth retrying until the user changes the URL.
      def retryable?
        !success? && !blocked
      end
    end

    class ReadLimitReached < StandardError; end

    USER_AGENT = "LicitaRadar-Webhooks/1.0 (+https://github.com/Dhonatan/licitaradar)".freeze
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 10
    WRITE_TIMEOUT = 10
    # Stop reading slow or huge answers: only the status and the start of the body matter.
    READ_DEADLINE = 20
    MAX_READ_BYTES = 64 * 1024
    MAX_BODY_KEPT = 2000

    NETWORK_ERRORS = [
      Timeout::Error, SystemCallError, SocketError, IOError, EOFError, OpenSSL::SSL::SSLError,
      Net::ProtocolError, Net::HTTPBadResponse
    ].freeze

    def initialize(guard: AddressGuard.new, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @guard = guard
      @clock = clock
    end

    def post(url, body, headers = {})
      target = @guard.check!(url)
      request = build_request(target.uri, body, headers)
      status = nil
      received = +""
      read_bytes = 0

      begin
        connection(target).start do |http|
          started_at = @clock.call
          http.request(request) do |response|
            status = response.code.to_i
            response.read_body do |chunk|
              read_bytes += chunk.bytesize
              received << chunk if received.bytesize < MAX_BODY_KEPT
              raise ReadLimitReached if read_bytes >= MAX_READ_BYTES || @clock.call - started_at > READ_DEADLINE
            end
          end
        end
      rescue ReadLimitReached
        # Keep what arrived: the status is enough to judge the delivery.
      end

      Result.new(status: status, body: truncate(received))
    rescue AddressGuard::Blocked => error
      Result.new(error: "#{error.class.name.split("::").last}: #{error.message}", blocked: true)
    rescue *NETWORK_ERRORS => error
      Result.new(status: status, body: truncate(received.to_s), error: "#{error.class}: #{error.message}")
    end

    private
      def build_request(uri, body, headers)
        request = Net::HTTP::Post.new(uri.request_uri)
        { "Content-Type" => "application/json", "User-Agent" => USER_AGENT }.merge(headers).each do |name, value|
          request[name] = value
        end
        request.body = body
        request
      end

      def connection(target)
        # p_addr nil: no proxy, whatever the environment says.
        http = Net::HTTP.new(target.uri.hostname, target.uri.port, nil)
        http.ipaddr = target.addresses.first
        http.use_ssl = target.uri.scheme == "https"
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = OPEN_TIMEOUT
        http.read_timeout = READ_TIMEOUT
        http.write_timeout = WRITE_TIMEOUT
        http.ssl_timeout = OPEN_TIMEOUT
        http.max_retries = 0
        http
      end

      def truncate(text)
        text = text.byteslice(0, MAX_BODY_KEPT).to_s
        text = text.force_encoding(Encoding::UTF_8)
        text.valid_encoding? ? text : text.scrub("?")
      end
  end
end
