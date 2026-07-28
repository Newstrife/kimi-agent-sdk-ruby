# frozen_string_literal: true

require_relative "lib/kimi_agent_sdk/version"

Gem::Specification.new do |spec|
  spec.name = "kimi-agent-sdk"
  spec.version = KimiAgentSDK::VERSION
  spec.authors = ["Community"]
  spec.summary = "Ruby SDK for the Kimi Code CLI agent runtime"
  spec.description = "Unofficial Ruby SDK that wraps the Kimi Code CLI (kimi) as a subprocess " \
                     "and communicates over stream-JSON on stdout."
  spec.homepage = "https://example.com/kimi-agent-sdk-ruby"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.files = Dir["lib/**/*", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]

  # Runtime: Ruby stdlib only (open3, json). No external gems required.
end
