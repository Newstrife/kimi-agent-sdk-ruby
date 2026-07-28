# frozen_string_literal: true

require "json"

require_relative "kimi_agent_sdk/version"
require_relative "kimi_agent_sdk/errors"
require_relative "kimi_agent_sdk/types"
require_relative "kimi_agent_sdk/message_parser"
require_relative "kimi_agent_sdk/command_builder"
require_relative "kimi_agent_sdk/subprocess_cli_transport"

# Unofficial Ruby SDK for the Kimi Code CLI agent runtime.
#
# Basic usage:
#
#   KimiAgentSDK.query(prompt: "你好") do |message|
#     puts message.content if message.is_a?(KimiAgentSDK::AssistantMessage)
#   end
#
module KimiAgentSDK
  module_function

  # Run a one-shot prompt against the Kimi Code CLI.
  #
  # @param prompt [String] the user prompt
  # @param options [KimiAgentOptions, nil] runtime options (model, resume, cwd, ...)
  # @yield [message] each parsed message from the stream-JSON output
  # @yieldparam message [AssistantMessage, ToolUseMessage, ToolResultMessage, ResultMessage]
  def query(prompt:, options: nil)
    raise ArgumentError, "prompt must be a non-empty String" unless prompt.is_a?(String) && !prompt.empty?

    options ||= KimiAgentOptions.new
    transport = SubprocessCLITransport.new(options)
    transport.run(prompt) { |message| yield message }
  end
end
