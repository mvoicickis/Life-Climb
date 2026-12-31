require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "landing page is public" do
    assert_difference -> { UserEvent.named("landing_viewed").count }, 1 do
      get root_path
    end
    assert_response :success
    assert_select "h1.lp-landing-hero__title", text: "The mountain is yours to climb"
    assert_select ".lp-landing-nav__tagline", count: 0
    assert_select ".lp-landing-nav__actions a.lp-landing-nav__blog[href=?]", blog_path, text: "Blog"
    assert_match(/Start free/, response.body)
    assert_match(/Plan it\. Fight it\. Climb\./, response.body)
    assert_match(/Two screens, one loop/, response.body)
    assert_match(/Planning counts too/, response.body)
    assert_match(/role="img"/, response.body)
    assert_no_match(/How it works/, response.body)
    assert_no_match(/Run my first 10 km/, response.body)
    assert_no_match(/Name today(?:&#39;|')s battle/i, response.body)
    assert_no_match(/Win the battle\. Your mountain rises/, response.body)
    assert_no_match(/landing-scene-climb/, response.body)
    assert_select "a.lp-legal-footer-links__link[href=?]", blog_path
    assert_select "a.lp-legal-footer-links__link[href=?]", privacy_path
    assert_select "a.lp-legal-footer-links__link[href=?]", terms_path
    assert_select "a.lp-legal-footer-links__link[href=?]", delete_account_path
    assert_select "a.lp-legal-footer-links__link[href=?]", impressum_path
    assert_select ".lp-landing-hero__copy #get-app-card", count: 1
    assert_select ".lp-landing-hero__copy .lp-beta-card--hero", count: 1
    assert_select "[data-beta-card-target='androidPanel'] a[href=?]", PagesController::GOOGLE_PLAY_URL, text: "Get it on Google Play"
    assert_select "input[type=email]", count: 0
    assert_no_match(/Join the beta/, response.body)
    assert_select "a.lp-beta-browser-link[href=?]", new_registration_path
    assert_match(/Free to start/, response.body)
    assert_match(/is-android/, response.body)
    assert_match(/\+1 battle won/, response.body)
    assert_match(/Battles won/, response.body)
    assert_no_match(/\+50 LP/, response.body)
    assert_no_match(/\+50 AP/, response.body)
    assert_no_match(/Early climbers are already on their way/, response.body)
    assert_no_match(/Your progress, made simple/, response.body)
    assert_no_match(/you move closer to the top/i, response.body)
    assert_no_match(/status\.better_full|landing\.sample_better|today-card--good|lifepoints-landing-hero\.jpg/, response.body)
  end

  ANDROID_PHONE = "Mozilla/5.0 (Linux; Android 12; Redmi Note 9S) AppleWebKit/537.36 Chrome/140.0 Mobile Safari/537.36"
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Safari/604.1"

  test "shared link on an Android phone without the app goes to Google Play" do
    get "/?r=ABC&s=lp", headers: { "User-Agent" => ANDROID_PHONE }
    assert_redirected_to "https://play.google.com/store/apps/details?id=app.lifeclimb"
  end

  test "shared link keeps the website for iPhone, the app and link previews" do
    [
      IPHONE,
      "#{ANDROID_PHONE} Hotwire Native Android;",
      "Mozilla/5.0 (Linux; Android 6.0.1; Nexus 5X) (compatible; Googlebot/2.1)"
    ].each do |agent|
      get "/?r=ABC&s=lp", headers: { "User-Agent" => agent }
      assert_response :success, agent
    end
  end

  test "inside our Android app the first page keeps Start free" do
    get "/?distribution=play", headers: { "User-Agent" => "#{ANDROID_PHONE} Hotwire Native Android;" }
    assert_response :success
    assert_select "#get-app-card", count: 0
    assert_select ".lp-landing-hero__ctas a[href=?]", new_registration_path, text: "Start free"
    assert_no_match(/is-android/, response.body)
  end

  test "typing the address on an Android phone keeps the website" do
    get "/", headers: { "User-Agent" => ANDROID_PHONE }
    assert_response :success
  end

  test "auth pages use mountain brand mark" do
    get new_session_path
    assert_response :success
    assert_match(%r{/branding/lifepoints-mark\.png}, response.body)
    assert_no_match(/auth-topbar-mark">🌿/, response.body)

    get new_registration_path
    assert_response :success
    assert_match(%r{/branding/lifepoints-mark\.png}, response.body)
  end

  test "landing page uses mountain brand mark" do
    get root_path
    assert_response :success
    assert_match(%r{/branding/lifepoints-mark\.png}, response.body)
    assert_no_match(%r{/branding/lifepoints-leaf-mark\.png}, response.body)
  end

  test "landing social meta uses Life Climb og image and tagline" do
    get root_path
    assert_response :success
    landing_description = I18n.t("landing.meta_description")
    assert_match(/<title>Life Climb — The mountain is yours to climb<\/title>/, response.body)
    assert_no_match(/Most goals die in your notes app/, response.body)
    assert_match(/name="theme-color" content="#f8fafc"/, response.body)
    assert_match(%r{og:image" content="https://lifeclimb\.app/og-lifeclimb-share\.png"}, response.body)
    assert_match(/og:description" content="#{Regexp.escape(landing_description)}"/, response.body)
    assert_match(/twitter:description" content="#{Regexp.escape(landing_description)}"/, response.body)
    assert_match(/og:title" content="Life Climb — The mountain is yours to climb"/, response.body)
    assert_match(/twitter:title" content="Life Climb — The mountain is yours to climb"/, response.body)
    assert_match(/og:image:alt" content="Life Climb — The mountain is yours to climb"/, response.body)
    assert_match(%r{og:url" content="https://lifeclimb\.app/"}, response.body)
    assert_match(%r{rel="canonical" href="https://lifeclimb\.app/"}, response.body)
    assert_match(/application\/ld\+json/, response.body)
    assert_match(/SoftwareApplication/, response.body)
  end

  test "robots and sitemap are public" do
    get "/robots.txt"
    assert_response :success
    assert_match(/User-agent:\s*\*/i, response.body)
    assert_match(%r{Sitemap:\s*https://lifeclimb\.app/sitemap\.xml}, response.body)

    get "/sitemap.xml"
    assert_response :success
    assert_match(%r{https://lifeclimb\.app/}, response.body)
    assert_match(%r{https://lifeclimb\.app/about}, response.body)
    assert_match(%r{https://lifeclimb\.app/registration/new}, response.body)
    assert_match %r{<loc>https://lifeclimb\.app/blog</loc>}, response.body
  end

  test "signed in users go to dashboard from root" do
    user = users(:one)
    sign_in_as user
    Onboarding::Run.call(
      user: user,
      area_key: "career",
      title: "Ship",
      ideal_scene: "Live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20,
      route_mission: true
    )
    user.update!(support_milestones_shown: [ User::ADVENTURE_GUIDE_KEY ])

    assert_no_difference -> { UserEvent.named("landing_viewed").count } do
      get root_path
    end
    assert_redirected_to dashboard_path
  end
end
