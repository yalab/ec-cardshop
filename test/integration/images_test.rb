require "test_helper"

class ImagesTest < ActionDispatch::IntegrationTest
  test "card images are resized and served through the app" do
    listing = create_listing
    listing.card.image.attach(io: File.open("public/icon.png"), filename: "a.png", content_type: "image/png")

    get root_path
    source = css_select("main img").first["src"]
    assert_match "/rails/active_storage/representations/proxy/", source
    get source
    assert_response :success
    assert_equal "image/png", response.media_type
  end
end
