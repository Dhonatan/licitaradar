require_relative "../../lib_helper"
require "socket"

class Webhooks::HttpSenderTest < Minitest::Test
  # Lets the sender reach the local test server (plain HTTP on 127.0.0.1), which the real
  # guard refuses.
  class LocalGuard
    def check!(url)
      uri = URI.parse(url)
      Webhooks::AddressGuard::Target.new(uri, [ "127.0.0.1" ])
    end
  end

  # One-request HTTP server on a random port that records what it received.
  class TinyServer
    attr_reader :request_text

    def initialize(&responder)
      @server = TCPServer.new("127.0.0.1", 0)
      @responder = responder
      @thread = Thread.new { serve }
    end

    def url(path = "/hook")
      "http://webhook.test:#{@server.addr[1]}#{path}"
    end

    def stop
      @thread.join(5)
      @server.close
    end

    private
      def serve
        client = @server.accept
        head = +""
        head << client.readpartial(4096) until head.include?("\r\n\r\n")
        length = head[/content-length: (\d+)/i, 1].to_i
        headers, body = head.split("\r\n\r\n", 2)
        # The body may come in later packets than the headers.
        body << client.readpartial(4096) while body.bytesize < length
        @request_text = "#{headers}\r\n\r\n#{body}"
        @responder.call(client)
      rescue IOError, SystemCallError
        nil
      ensure
        client&.close
      end
  end

  # Under `bin/rails test` WebMock refuses real connections; these tests use a real socket.
  def setup
    WebMock.disable_net_connect!(allow: "webhook.test") if defined?(WebMock)
  end

  def teardown
    WebMock.disable_net_connect! if defined?(WebMock)
  end

  def sender
    Webhooks::HttpSender.new(guard: LocalGuard.new)
  end

  def test_posts_the_body_with_json_headers_and_the_extra_headers
    server = TinyServer.new { |client| client.write("HTTP/1.1 202 Accepted\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok") }

    result = sender.post(server.url, '{"type":"ping"}', { "X-LicitaRadar-Event" => "ping" })
    server.stop

    assert result.success?
    assert_equal 202, result.status
    assert_equal "ok", result.body
    assert_nil result.error
    request = server.request_text
    assert_match %r{\APOST /hook HTTP/1.1}, request
    assert_match(/^Host: webhook\.test:\d+/i, request)
    assert_match(%r{^Content-Type: application/json}i, request)
    assert_match(/^User-Agent: LicitaRadar-Webhooks/i, request)
    assert_match(/^X-LicitaRadar-Event: ping/i, request)
    assert request.end_with?('{"type":"ping"}')
  end

  def test_error_statuses_and_redirects_are_failures_with_the_status_and_a_short_body
    long_body = "erro " * 1000
    server = TinyServer.new { |client| client.write("HTTP/1.1 500 Internal Server Error\r\nContent-Length: #{long_body.bytesize}\r\n\r\n#{long_body}") }

    result = sender.post(server.url, "{}")
    server.stop

    refute result.success?
    assert result.retryable?
    assert_equal 500, result.status
    assert_equal Webhooks::HttpSender::MAX_BODY_KEPT, result.body.bytesize

    server = TinyServer.new { |client| client.write("HTTP/1.1 301 Moved Permanently\r\nLocation: http://127.0.0.1/\r\nContent-Length: 0\r\n\r\n") }
    result = sender.post(server.url, "{}")
    server.stop

    refute result.success?
    assert_equal 301, result.status
  end

  def test_huge_answers_are_cut_and_keep_the_status
    chunk = "x" * 16_384
    server = TinyServer.new do |client|
      client.write("HTTP/1.1 200 OK\r\nContent-Length: #{chunk.bytesize * 10}\r\n\r\n")
      10.times { client.write(chunk) }
    end

    result = sender.post(server.url, "{}")
    server.stop

    assert result.success?
    assert_equal 200, result.status
    assert_equal Webhooks::HttpSender::MAX_BODY_KEPT, result.body.bytesize
  end

  def test_connection_errors_come_back_as_results
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] } # closed again: nobody listens

    result = sender.post("http://webhook.test:#{port}/hook", "{}")

    refute result.success?
    assert result.retryable?
    assert_nil result.status
    assert_match(/ECONNREFUSED|Errno/, result.error)
  end

  def test_blocked_addresses_are_not_retryable
    guard = Webhooks::AddressGuard.new(resolver: ->(_host) { [ "10.0.0.1" ] })

    result = Webhooks::HttpSender.new(guard: guard).post("https://interno.example.com/", "{}")

    refute result.success?
    refute result.retryable?
    assert result.blocked
    assert_match(/non-public address/, result.error)
  end

  def test_invalid_utf8_in_the_answer_is_scrubbed
    server = TinyServer.new { |client| client.write("HTTP/1.1 400 Bad Request\r\nContent-Length: 3\r\n\r\na\xFFb".b) }

    result = sender.post(server.url, "{}")
    server.stop

    assert_equal 400, result.status
    assert result.body.valid_encoding?
    assert_equal "a?b", result.body
  end
end
