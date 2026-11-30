# robots.txt, generated so that the Sitemap line has the public host.
class RobotsController < ApplicationController
  allow_unauthenticated_access

  def show
    expires_in 1.day, public: true
    render formats: :text
  end
end
