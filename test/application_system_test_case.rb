require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [360, 800] do |options|
    chrome = "/mnt/c/Program Files/Google/Chrome/Application/chrome.exe"
    options.binary = chrome if File.exist?(chrome)
    options.add_argument("--headless=new")
    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--disable-gpu")
  end
end
