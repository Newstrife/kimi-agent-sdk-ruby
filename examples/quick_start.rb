# frozen_string_literal: true

# Minimal example: one-shot query with typed message output.
#
#   ruby examples/quick_start.rb
#   ruby examples/quick_start.rb "读取 ./Gemfile 并告诉我有哪些依赖"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "kimi_agent_sdk"

prompt = ARGV[0] || "你好，用一句话介绍你自己"

KimiAgentSDK.query(prompt: prompt) do |message|
  case message
  when KimiAgentSDK::AssistantMessage
    puts "[助手] #{message.content}"
  when KimiAgentSDK::ToolUseMessage
    puts "[工具调用] #{message.name} #{message.arguments}"
  when KimiAgentSDK::ToolResultMessage
    preview = message.content.to_s[0, 120]
    puts "[工具结果] #{preview}"
  when KimiAgentSDK::ResultMessage
    puts "[会话结束] session_id=#{message.session_id}"
  end
end
