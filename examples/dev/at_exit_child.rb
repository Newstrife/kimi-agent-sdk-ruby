# frozen_string_literal: true

# self_check.rb 的子进程：在后台线程里发起一次会永远挂起的 fake CLI 查询
# （idle_timeout: nil，查询线程一直阻塞），打印 fake 进程 PID 后立即
# exit(0) —— 依赖传输层的 at_exit 钩子杀掉仍存活的子进程。

require_relative "support"

options = KimiAgentSDK::KimiAgentOptions.new(read_timeout: 600, idle_timeout: nil)

Thread.new do
  KimiAgentSDK.query(prompt: "ignored", options: options) { |_msg| }
rescue StandardError
  nil # 进程被 at_exit 杀掉后查询线程会抛错，忽略
end

# 等待传输层注册子进程
waiter = nil
50.times do
  waiter = KimiAgentSDK::SubprocessCLITransport.active_processes.to_a.first
  break if waiter

  sleep 0.1
end
abort "no active process registered" unless waiter

puts "FAKE_PID=#{waiter.pid}"
$stdout.flush

# 直接退出：查询线程仍阻塞在挂起的 fake CLI 上。
# at_exit 钩子应终止 fake CLI 子进程。
exit(0)
