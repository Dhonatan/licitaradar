require_relative "../../lib_helper"

class Webhooks::AddressGuardTest < Minitest::Test
  PUBLIC_IP = "93.184.215.14".freeze

  def guard(addresses = { "hooks.example.com" => [ PUBLIC_IP ] })
    @lookups = []
    Webhooks::AddressGuard.new(resolver: ->(host) { @lookups << host; addresses.fetch(host, []) })
  end

  def assert_blocked(reason, url, guard = self.guard)
    error = assert_raises(Webhooks::AddressGuard::Blocked) { guard.check!(url) }
    assert_equal reason, error.reason, "#{url}: #{error.message}"
  end

  def test_public_https_url_is_allowed_with_its_addresses
    target = guard.check!("https://hooks.example.com/licitaradar?origem=1")

    assert_equal "hooks.example.com", target.uri.hostname
    assert_equal "/licitaradar?origem=1", target.uri.request_uri
    assert_equal [ PUBLIC_IP ], target.addresses
    assert_equal [ "hooks.example.com" ], @lookups
  end

  def test_public_ip_literals_are_allowed_without_a_lookup
    assert_equal [ PUBLIC_IP ], guard.check!("https://#{PUBLIC_IP}:8443/hook").addresses
    assert_equal [ "2606:2800:21f:cb07:6820:80da:af6b:8b2c" ], guard.check!("https://[2606:2800:21f:cb07:6820:80da:af6b:8b2c]/").addresses
    assert_empty @lookups
  end

  def test_only_https_is_allowed
    assert_blocked :https_required, "http://hooks.example.com/"
    assert_blocked :https_required, "ftp://hooks.example.com/"
  end

  def test_invalid_urls
    [ "", " ", "hooks.example.com/x", "https://", "https:///caminho", "https://exa mple.com/", "https://#{"a" * 2000}.com" ].each do |url|
      assert_blocked :invalid_url, url
    end
  end

  def test_credentials_in_the_url_are_refused
    assert_blocked :credentials, "https://usuario:senha@hooks.example.com/"
  end

  def test_hosts_that_do_not_resolve_are_refused
    assert_blocked :unresolvable, "https://nao-existe.example.com/"
  end

  def test_private_loopback_link_local_and_reserved_addresses_are_refused
    %w[
      127.0.0.1 127.1.2.3 10.1.2.3 172.16.0.1 172.31.255.255 192.168.0.10 169.254.169.254 100.64.0.1
      0.0.0.0 224.0.0.1 255.255.255.255 198.18.0.1 192.0.2.1
      [::1] [::] [fe80::1] [fc00::1] [fd12:3456::1] [::ffff:127.0.0.1] [::ffff:10.0.0.1] [::127.0.0.1] [ff02::1] [2001:db8::1]
    ].each do |host|
      assert_blocked :private_address, "https://#{host}/hook"
    end
  end

  def test_a_name_resolving_to_any_private_address_is_refused
    resolving = guard("interno.example.com" => [ PUBLIC_IP, "10.0.0.5" ], "localhost" => [ "127.0.0.1", "::1" ])

    assert_blocked :private_address, "https://interno.example.com/", resolving
    assert_blocked :private_address, "https://localhost:3000/", resolving
  end

  def test_resolver_errors_count_as_unresolvable
    failing = Webhooks::AddressGuard.new(resolver: ->(_host) { raise SocketError, "getaddrinfo" })

    assert_blocked :unresolvable, "https://hooks.example.com/", failing
  end

  def test_allowed_and_public_address_helpers
    assert guard.allowed?("https://hooks.example.com/")
    refute guard.allowed?("https://127.0.0.1/")
    assert Webhooks::AddressGuard.public_address?("8.8.8.8")
    refute Webhooks::AddressGuard.public_address?("172.20.1.1")
    refute Webhooks::AddressGuard.public_address?("não é ip")
  end

  def test_default_resolver_can_be_replaced
    original = Webhooks::AddressGuard.resolver
    Webhooks::AddressGuard.resolver = ->(_host) { [ PUBLIC_IP ] }

    assert_equal [ PUBLIC_IP ], Webhooks::AddressGuard.new.check!("https://qualquer.example.org/").addresses
  ensure
    Webhooks::AddressGuard.resolver = original
  end
end
