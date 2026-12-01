require "ipaddr"
require "resolv"
require "uri"

module Webhooks
  # Decides whether a webhook URL may be called, to keep users from pointing webhooks at
  # the server's own network (SSRF): https only, no user/password in the URL, and every
  # address the host resolves to must be public — loopback, private, link-local (cloud
  # metadata at 169.254.169.254), carrier-grade NAT, multicast, documentation and reserved
  # ranges are refused, also when written as IPv4-mapped IPv6 (::ffff:10.0.0.1).
  #
  #   guard = Webhooks::AddressGuard.new
  #   target = guard.check!("https://hooks.example.com/licitaradar")
  #   target.uri        # => #<URI::HTTPS ...>
  #   target.addresses  # => [ "93.184.215.14" ] — connect to these, not to a new lookup
  #   guard.check!("https://10.0.0.5/") # raises Blocked (reason: :private_address)
  #
  # Callers must connect to the checked addresses (HttpSender does), so a DNS answer that
  # changes between the check and the request can't redirect it.
  class AddressGuard
    class Blocked < StandardError
      attr_reader :reason

      def initialize(reason, message = nil)
        @reason = reason
        super(message || reason.to_s)
      end
    end

    Target = Struct.new(:uri, :addresses)

    MAX_URL_LENGTH = 2000

    BLOCKED_RANGES = %w[
      0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12
      192.0.0.0/24 192.0.2.0/24 192.88.99.0/24 192.168.0.0/16 198.18.0.0/15
      198.51.100.0/24 203.0.113.0/24 224.0.0.0/4 240.0.0.0/4
      ::/96 64:ff9b::/96 64:ff9b:1::/48 100::/64 2001::/23 2001:db8::/32
      2002::/16 fc00::/7 fe80::/10 fec0::/10 ff00::/8
    ].map { |range| IPAddr.new(range) }.freeze

    # Returns the IP addresses (strings) of a host name; [] when it does not resolve.
    DEFAULT_RESOLVER = ->(host) { Resolv.getaddresses(host) }

    class << self
      # Tests replace the resolver so they never depend on DNS.
      attr_writer :resolver

      def resolver
        @resolver || DEFAULT_RESOLVER
      end

      def public_address?(address)
        ip = IPAddr.new(address.to_s)
        ip = ip.native if ip.ipv6? && ip.ipv4_mapped?
        BLOCKED_RANGES.none? { |range| range.family == ip.family && range.include?(ip) }
      rescue IPAddr::Error
        false
      end
    end

    def initialize(resolver: self.class.resolver)
      @resolver = resolver
    end

    # Returns a Target or raises Blocked with a reason: :invalid_url, :https_required,
    # :credentials, :unresolvable or :private_address.
    def check!(url)
      uri = parse(url)
      raise Blocked.new(:https_required, "only https URLs are allowed") unless uri.is_a?(URI::HTTPS)
      raise Blocked.new(:credentials, "URLs with a user or password are not allowed") if uri.userinfo

      addresses = addresses_of(uri.hostname)
      raise Blocked.new(:unresolvable, "#{uri.hostname} does not resolve") if addresses.empty?

      blocked = addresses.reject { |address| self.class.public_address?(address) }
      raise Blocked.new(:private_address, "#{uri.hostname} resolves to a non-public address (#{blocked.join(", ")})") if blocked.any?

      Target.new(uri, addresses)
    end

    def allowed?(url)
      check!(url)
      true
    rescue Blocked
      false
    end

    private
      def parse(url)
        url = url.to_s.strip
        raise Blocked.new(:invalid_url, "URL is blank or too long") if url.empty? || url.length > MAX_URL_LENGTH

        uri = URI.parse(url)
        raise Blocked.new(:invalid_url, "URL has no host") if uri.hostname.to_s.empty?

        uri
      rescue URI::InvalidURIError
        raise Blocked.new(:invalid_url, "invalid URL")
      end

      def addresses_of(host)
        return [ IPAddr.new(host).to_s ] if ip_literal?(host)

        Array(@resolver.call(host)).map(&:to_s).uniq
      rescue Resolv::ResolvError, SocketError
        []
      end

      def ip_literal?(host)
        IPAddr.new(host)
        true
      rescue IPAddr::Error
        false
      end
  end
end
