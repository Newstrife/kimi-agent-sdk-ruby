# frozen_string_literal: true

# 演示传输层的超时保护：故意把 read_timeout 设为 1 秒，让一次正常（但必然
# 超过 1 秒）的真实查询触发 ReadTimeoutError。
#
# 注意：这是故意触发超时，用于演示错误处理与进程清理；正常使用请保留默认
# 的 600 秒。超时抛出前，CLI 子进程已被优雅关停阶梯（wait -> TERM -> KILL）
# 可靠终止，不会残留孤儿进程。
#
#   ruby examples/timeout_demo.rb

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "kimi_agent_sdk"

options = KimiAgentSDK::KimiAgentOptions.new(read_timeout: 1)

begin
  KimiAgentSDK.query(prompt: "写一篇 500 字的短文，介绍 Ruby 语言的历史", options: options) do |message|
    puts "[助手] #{message.content}" if message.is_a?(KimiAgentSDK::AssistantMessage)
  end
  puts "查询在 1 秒内完成了（未触发超时）"
rescue KimiAgentSDK::ReadTimeoutError => e
  puts "如期触发 ReadTimeoutError: #{e.message}"
  puts "  kind=#{e.kind} timeout=#{e.timeout}s lines_read=#{e.lines_read}"
  puts "  CLI 子进程已被清理（优雅关停阶梯 + 注册表注销）"
end
