# frozen_string_literal: true

# Session resume example: two queries sharing one conversation.

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "kimi_agent_sdk"

session_id = nil

puts "--- 第一轮：告诉它一个数字 ---"
KimiAgentSDK.query(prompt: "请记住数字 42，只需要回答：记住了") do |message|
  puts "[助手] #{message.content}" if message.is_a?(KimiAgentSDK::AssistantMessage)
  session_id = message.session_id if message.is_a?(KimiAgentSDK::ResultMessage)
end

abort "没有拿到 session_id" unless session_id

puts "--- 第二轮：用 session_id 恢复并提问 ---"
options = KimiAgentSDK::KimiAgentOptions.new(resume: session_id)
KimiAgentSDK.query(prompt: "我刚才让你记的数字是几？", options: options) do |message|
  puts "[助手] #{message.content}" if message.is_a?(KimiAgentSDK::AssistantMessage)
end
