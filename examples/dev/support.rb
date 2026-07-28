# frozen_string_literal: true

# self_check.rb 与 at_exit_child.rb 共享的自检支持代码。
#
# 关键点：这里把 CommandBuilder#build 补丁为直接返回
#   [RbConfig.ruby, <fake_cli.rb 路径>]
# 原因：KimiAgentOptions#cli_path 只是 argv[0] 的单个可执行文件，无法表达
# "ruby fake_cli.rb" 两个 token；而 Windows 下 .bat 包装会引入 cmd.exe
# 中间进程，导致 kill 杀不到真正的 ruby 子进程。补丁后子进程就是 ruby
# 解释器本身，跨平台且 kill 精确。
#
# 补丁只存在于自检进程内，不影响 SDK 本身。

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)
require "kimi_agent_sdk"

module KimiAgentSDKDevSupport
  FAKE_CLI = File.expand_path("fake_cli.rb", __dir__).freeze

  module FakeCommandBuilder
    def build(_prompt)
      [RbConfig.ruby, FAKE_CLI]
    end
  end

  # 跨平台进程存活检测。
  def process_alive?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  rescue Errno::EPERM
    true
  rescue Errno::EINVAL, NotImplementedError
    # 部分 Windows Ruby 不支持信号 0：退回 tasklist。
    out = `tasklist /FI "PID eq #{pid}" /NH 2>NUL`
    out.match?(/\b#{pid}\b/)
  end

  module_function :process_alive?
end

KimiAgentSDK::CommandBuilder.prepend(KimiAgentSDKDevSupport::FakeCommandBuilder)
