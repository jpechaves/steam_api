require "test_helper"

# Real responses of the keyless wishlist and followed games endpoints, trimmed
# (see test/fixtures/steam/README.md). Steam answers an empty object for a
# private profile, and for an empty wishlist.
class WishlistFixtureTest < SteamApiClient::Test
  def test_get_wishlist_parses_the_wishlist_items
    items = parse_steam_fixture("player_wishlist", :player_wishlist)

    assert_all_kind_of SteamApiClient::WishlistItem, items
    assert_equal SteamApiClient::WishlistItem.new(app_id: 202350, priority: 3, date_added: 1403384867), items.first
    assert_includes items.map(&:priority), 0
  end

  def test_get_wishlist_returns_empty_for_a_private_or_empty_wishlist
    assert_equal [], parse_steam_fixture("player_wishlist_private", :player_wishlist)
  end

  def test_get_wishlist_item_count_returns_the_count
    assert_equal 19, parse_steam_fixture("player_wishlist_count", :player_wishlist_count)
  end

  def test_get_wishlist_item_count_returns_nil_for_a_private_or_empty_wishlist
    assert_nil parse_steam_fixture("player_wishlist_private", :player_wishlist_count)
  end

  def test_get_games_followed_returns_the_app_ids
    assert_equal [400, 440, 620, 753, 17710], parse_steam_fixture("player_followed_games", :player_followed_games)
  end

  def test_get_games_followed_returns_empty_for_a_private_profile
    assert_equal [], parse_steam_fixture("player_wishlist_private", :player_followed_games)
  end
end
