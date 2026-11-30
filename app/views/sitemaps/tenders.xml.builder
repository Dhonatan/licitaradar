xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @tenders.each do |tender|
    xml.url do
      xml.loc "#{public_base_url}#{tender_path(tender)}"
      xml.lastmod tender.source_updated_at.iso8601 if tender.source_updated_at
    end
  end
end
