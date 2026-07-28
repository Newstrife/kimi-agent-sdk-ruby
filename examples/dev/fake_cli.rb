# frozen_string_literal: true

# 开发自检用的假 kimi CLI（不需要 API key）。
#
# 行为：先立即输出一行报告自己 PID 的 meta 消息，再慢慢输出两行合法的
# stream-JSON，然后永远挂起（不再输出，也不退出）——用于触发 SDK 传输层的
# idle_timeout / read_timeout 与进程清理逻辑。
#
# 启动方式见 support.rb：自检脚本把 CommandBuilder#build 补丁为
# [RbConfig.ruby, fake_cli.rb]，因此子进程就是 ruby 解释器本身
# （Windows 上也没有 cmd.exe 中间层），kill 精确有效。

require "json"

$stdout.sync = true

puts JSON.generate({ role: "meta", session_id: "fake", command: "pid", content: Process.pid.to_s })
sleep 0.3
puts JSON.generate({ role: "assistant", content: "fake line 1" })
sleep 0.3
puts JSON.generate({ role: "assistant", content: "fake line 2" })

# 模拟卡死的 CLI：永远挂起。
sleep
