xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.sitemapindex xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @files.each do |name|
    xml.sitemap do
      xml.loc "#{public_base_url}#{sitemap_path(name)}"
    end
  end
end
