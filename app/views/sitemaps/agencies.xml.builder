xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @agencies.each do |cnpj, updated_at|
    xml.url do
      xml.loc "#{public_base_url}#{agency_path(cnpj)}"
      xml.lastmod updated_at.iso8601 if updated_at
    end
  end
end
