# frozen_string_literal: true

require_relative "lib/bookland/version"

Gem::Specification.new do |spec|
  spec.name = "bookland"
  spec.version = Bookland::VERSION
  spec.authors = ["Hakan Ensari"]
  spec.email = ["hakan.ensari@papercavalier.com"]

  spec.summary = "Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library"
  spec.description = "Pure ISBN-10 and ISBN-13 cleaning, check digits, validation, parsing, conversion, range-based hyphenation, structural decoding, and language inference."
  spec.homepage = "https://github.com/lineofflight/bookland"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/lineofflight/bookland/tree/main/ruby",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*", "README.md"].select { |f| File.file?(f) }.sort
  end
  spec.require_paths = ["lib"]
end
