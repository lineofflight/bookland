$LOAD_PATH.push File.expand_path("lib", __dir__)
require "bookland/version"

Gem::Specification.new do |gem|
  gem.name = "bookland"
  gem.version = Bookland::VERSION
  gem.authors = ["Hakan Ensari"]
  gem.email = "me@hakanensari.com"
  gem.homepage = "https://github.com/hakanensari/bookland"
  gem.summary = "Parses ISBN strings in Ruby"
  gem.license = "MIT"

  gem.files = Dir.glob("lib/**/*") + %w[LICENSE README.md]

  gem.add_development_dependency "minitest"
  gem.add_development_dependency "rake"
  gem.add_development_dependency "standard"
  gem.required_ruby_version = ">= 2.6"
end
