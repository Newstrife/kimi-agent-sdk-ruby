# frozen_string_literal: true

# 传输层健壮性自检（无需 API key，使用 fake CLI）。
#
#   ruby examples/dev/self_check.rb
#
# 验证两件事：
#   a) fake CLI 输出几行后挂起 -> idle_timeout 触发 ReadTimeoutError，
#      且卡死的子进程被优雅关停阶梯清理、注册表注销；
#   b) 父进程 exit 时，at_exit 钩子终止仍存活的 CLI 子进程
#      （通过 at_exit_child.rb 子进程观察）。

require "open3"
require_relative "support"

$stdout.sync = true

include KimiAgentSDK # rubocop:disable Style/MixinUsage

failures = []
check = lambda do |label, ok|
  puts "#{ok ? 'OK  ' : 'FAIL'} #{label}"
  failures << label unless ok
end

puts "== 测试 A：idle_timeout 触发 ReadTimeoutError，进程被清理 =="

options = KimiAgentOptions.new(read_timeout: 60, idle_timeout: 1)
fake_pid = nil
received = []
error = nil

begin
  KimiAgentSDK.query(prompt: "ignored", options: options) do |msg|
    fake_pid = msg.content.to_i if msg.is_a?(ResultMessage) && msg.command == "pid"
    received << msg
  end
rescue ReadTimeoutError => e
  error = e
end

check.call("触发了 ReadTimeoutError", error.is_a?(ReadTimeoutError))
if error
  puts "     message: #{error.message}"
  check.call("kind == :idle", error.kind == :idle)
  check.call("lines_read == 3（pid meta + 2 行 assistant），实际 #{error.lines_read}", error.lines_read == 3)
end
check.call("从 fake CLI 读到了 2 行 assistant 内容，实际 #{received.size}", received.size == 3)

sleep 1 # 留给关停阶梯完成
check.call("fake CLI (pid=#{fake_pid}) 在超时后已被清理", fake_pid && !KimiAgentSDKDevSupport.process_alive?(fake_pid))
check.call("进程注册表已注销", SubprocessCLITransport.active_processes.empty?)

puts
puts "== 测试 B：at_exit 钩子终止仍存活的 CLI 子进程 =="

child = File.expand_path("at_exit_child.rb", __dir__)
out, err, status = Open3.capture3(RbConfig.ruby, child)
child_pid = out[/FAKE_PID=(\d+)/, 1]&.to_i
puts "     child stdout: #{out.strip}"
warn "     child stderr: #{err.strip}" unless err.strip.empty?

check.call("子进程正常退出并报告了 fake CLI 的 pid", status.success? && !child_pid.nil?)
if child_pid
  sleep 1
  check.call("at_exit 之后 fake CLI (pid=#{child_pid}) 不存在", !KimiAgentSDKDevSupport.process_alive?(child_pid))
end

puts
if failures.empty?
  puts "全部自检通过 ✅"
else
  puts "#{failures.size} 项失败 ❌: #{failures.join('; ')}"
  exit 1
end
