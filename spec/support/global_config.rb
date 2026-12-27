RSpec.configure do |config|
  config.before do
    GlobalConfig.clear_cache
  end
end
