require "test_helper"

# docs/openapi.yaml must describe exactly the routes of the JSON API, and be internally
# consistent (every $ref resolves, path parameters are declared, ids are unique).
class OpenapiTest < ActiveSupport::TestCase
  SPEC_PATH = Rails.root.join("docs/openapi.yaml")
  HTTP_METHODS = %w[ get put post patch delete ].freeze

  setup do
    @spec = YAML.safe_load_file(SPEC_PATH)
  end

  test "is an OpenAPI 3.1 document with bearer authentication" do
    assert_equal "3.1.0", @spec["openapi"]
    assert @spec.dig("info", "title").present?
    assert @spec.dig("info", "version").present?
    assert_equal({ "type" => "http", "scheme" => "bearer" }, @spec.dig("components", "securitySchemes", "bearerAuth").slice("type", "scheme"))
    assert_equal [ { "bearerAuth" => [] } ], @spec["security"]
  end

  test "every API route is documented and every documented operation exists" do
    documented = operations.map { |operation| "#{operation[:verb].upcase} #{operation[:path]}" }

    assert_empty api_routes - documented, "API routes missing from docs/openapi.yaml"
    assert_empty documented - api_routes, "operations in docs/openapi.yaml without a route"
  end

  test "operations have unique ids, a success response and the auth errors" do
    ids = operations.map { |operation| operation[:spec]["operationId"] }

    assert_equal ids.size, ids.compact.uniq.size, "operationId missing or repeated"
    operations.each do |operation|
      codes = operation[:spec].fetch("responses").keys
      name = "#{operation[:verb].upcase} #{operation[:path]}"
      assert codes.any? { |code| code.start_with?("2") }, "#{name} has no 2xx response"
      assert_includes codes, "401", name
      assert_includes codes, "429", name
    end
  end

  test "path parameters are declared" do
    operations.each do |operation|
      declared = (Array(operation[:item]["parameters"]) + Array(operation[:spec]["parameters"]))
                   .map { |parameter| resolve(parameter) }
                   .select { |parameter| parameter["in"] == "path" }
                   .map { |parameter| parameter["name"] }

      assert_equal operation[:path].scan(/\{(\w+)\}/).flatten.sort, declared.sort, "#{operation[:verb]} #{operation[:path]}"
    end
  end

  test "every $ref points to something in the document" do
    refs = []
    collect_refs(@spec, refs)

    assert refs.any?
    refs.uniq.each do |ref|
      assert ref.start_with?("#/"), "external $ref #{ref}"
      assert_not_nil resolve("$ref" => ref), "unresolved $ref #{ref}"
    end
  end

  private
    def operations
      @spec.fetch("paths").flat_map do |path, item|
        (item.keys & HTTP_METHODS).map { |verb| { path: path, verb: verb, item: item, spec: item[verb] } }
      end
    end

    # "GET /api/v1/tenders/{id}" for every route under /api, without the format suffix.
    def api_routes
      Rails.application.routes.routes.filter_map do |route|
        path = route.path.spec.to_s.delete_suffix("(.:format)")
        next unless path.start_with?("/api/")

        "#{route.verb} #{path.gsub(/:(\w+)/, '{\1}')}"
      end.uniq
    end

    def resolve(node)
      return node unless node.is_a?(Hash) && node.key?("$ref")

      node["$ref"].delete_prefix("#/").split("/").reduce(@spec) { |current, key| current.is_a?(Hash) ? current[key] : nil }
    end

    def collect_refs(node, refs)
      case node
      when Hash
        refs << node["$ref"] if node["$ref"].is_a?(String)
        node.each_value { |value| collect_refs(value, refs) }
      when Array
        node.each { |value| collect_refs(value, refs) }
      end
    end
end
