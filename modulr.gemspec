# frozen_string_literal: true

require_relative "lib/modulr/version"

Gem::Specification.new do |spec|
  spec.name = "modulr-api"
  spec.version = Modulr::VERSION
  spec.authors = [
    "Aitor García Rey", "Fran Moya", "Techi Rexach", "Iván Guardado",
    "Carlos López", "Nacho Ortiz",
  ]
  spec.email = [
    "aitor@devengo.com", "fran@devengo.com", "techi@devengo.com", "ivan@devengo.com",
    "carlos@devengo.com", "nacho@devengo.com",
  ]

  spec.summary = "Ruby client for Modulr Finance API."
  spec.description = "Ruby client for Modulr Finance API."
  spec.homepage = "https://github.com/devengoapp/modulr-ruby"

  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/devengoapp/modulr-ruby"
  spec.metadata["changelog_uri"] = "https://github.com/devengoapp/modulr-ruby/blob/master/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) { Dir["lib/**/*.rb", "sig/**/*.rbs", "README.md", "LICENSE.txt"] }
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "base64", "~> 0.2"
  spec.add_dependency "faraday", ">= 2.0", "< 3"
end
