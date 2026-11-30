xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  paths = [ root_path, statistics_path ] +
    BrazilianStates::ALL.keys.map { |code| state_path(code.downcase) } +
    Niche.all.map { |niche| niche_path(niche) }

  paths.each do |path|
    xml.url do
      xml.loc "#{public_base_url}#{path}"
      xml.changefreq "daily"
    end
  end
end
