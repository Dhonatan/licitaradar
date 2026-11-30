module ApplicationHelper
  SITE_NAME = "LicitaRadar".freeze
  DEFAULT_TITLE = "LicitaRadar — licitações abertas para o seu nicho".freeze
  DEFAULT_DESCRIPTION = "Encontre licitações públicas abertas no PNCP que combinam com o seu negócio, " \
                        "receba alertas por e-mail e não perca prazos de propostas.".freeze
  MAX_DESCRIPTION_LENGTH = 300

  # <title>, set by each page with content_for(:title).
  def page_title
    content_for(:title).presence || DEFAULT_TITLE
  end

  # <meta name="description">, set by public pages with content_for(:meta_description).
  # content_for stores escaped HTML: unescape it so squish/truncate work on the text and
  # the tag is escaped exactly once.
  def meta_description
    text = content_for?(:meta_description) ? CGI.unescapeHTML(content_for(:meta_description)) : DEFAULT_DESCRIPTION
    text.squish.truncate(MAX_DESCRIPTION_LENGTH, separator: " ")
  end

  # The URL search engines should index for this page: the public host (APP_HOST in
  # production) + the path, without query parameters except a page number. Pages can
  # set their own with content_for(:canonical_url).
  def canonical_url
    return content_for(:canonical_url) if content_for?(:canonical_url)

    page = params[:page].to_i
    query = "?#{{ page: page }.to_query}" if page > 1
    "#{public_base_url}#{request.path}#{query}"
  end

  # "noindex, follow" for pages that set content_for(:robots) (filtered searches...).
  def meta_robots
    content_for(:robots).presence
  end

  # Open Graph tags (link previews in WhatsApp, LinkedIn, Facebook...).
  def open_graph_tags
    {
      "og:site_name" => SITE_NAME,
      "og:locale" => "pt_BR",
      "og:type" => content_for(:og_type).presence || "website",
      "og:title" => page_title,
      "og:description" => meta_description,
      "og:url" => canonical_url
    }.map { |property, content| tag.meta(property: property, content: content) }.then { |tags| safe_join(tags, "\n") }
  end
end
