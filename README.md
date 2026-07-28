# Kimi Agent SDK for Ruby

一个**非官方**的 Ruby SDK，用于 [Kimi Code](https://moonshotai.github.io/kimi-code/) CLI Agent 运行时。与 Moonshot AI 无隶属关系。

工作原理与 Claude Agent SDK 相同：把 `kimi` CLI 作为子进程启动，通过 stdout 上的 stream-JSON（换行分隔的 JSON）通信。零外部依赖——只使用 Ruby 标准库（`open3`、`json`、`set`）。

## 前置要求

- Ruby 3.2+
- 已安装并配置好 Kimi Code CLI（`kimi --version` 可用，且 `~/.kimi-code/config.toml` 已配置 provider 和 API key）

## 快速上手

```ruby
require "kimi_agent_sdk"

KimiAgentSDK.query(prompt: "你好") do |message|
  puts message.content if message.is_a?(KimiAgentSDK::AssistantMessage)
end
```

运行示例：

```bash
ruby examples/quick_start.rb
ruby examples/quick_start.rb "读取 ./Gemfile 并总结依赖"
ruby examples/session_resume.rb
```

## 消息类型

| 类型 | 含义 |
|------|------|
| `AssistantMessage` | 助手文本回复（`content` / `text`） |
| `ToolUseMessage` | 模型发起的工具调用（`id`、`name`、`arguments`） |
| `ToolResultMessage` | 工具执行结果（`tool_call_id`、`content`） |
| `ResultMessage` | 会话元信息，在结束时发出（`session_id`，用于恢复会话） |

## 选项（KimiAgentOptions）

```ruby
options = KimiAgentSDK::KimiAgentOptions.new(
  model: "kimi-code/kimi-for-coding-highspeed", # 模型别名（-m）
  cwd: "/path/to/project",                      # 工作目录
  resume: "session_xxxx",                       # 恢复指定会话（--session）
  continue_session: false,                      # 继续上次会话（--continue）
  yolo: false,                                  # 自动批准所有操作（--yolo）
  plan: false,                                  # 计划模式（--plan）
  skills_dirs: ["/path/to/skills"],             # 额外技能目录（--skills-dir）
  env: { "FOO" => "bar" },                      # 传给子进程的环境变量
  cli_path: "kimi",                             # CLI 路径覆盖
  read_timeout: 600,                            # stdout 读取总时长上限（秒），nil 表示不限
  idle_timeout: 120                             # 相邻两行输出的最长间隔（秒），nil 表示不启用
)

KimiAgentSDK.query(prompt: "...", options: options) { |msg| }
```

## 会话恢复

每次运行结束时，`ResultMessage` 会带上 `session_id`，把它传给下次调用的 `resume:` 即可延续对话：

```ruby
session_id = nil
KimiAgentSDK.query(prompt: "记住这个数字：42") do |msg|
  session_id = msg.session_id if msg.is_a?(KimiAgentSDK::ResultMessage)
end

options = KimiAgentSDK::KimiAgentOptions.new(resume: session_id)
KimiAgentSDK.query(prompt: "我让你记的数字是几？", options: options) do |msg|
  puts msg.content if msg.is_a?(KimiAgentSDK::AssistantMessage)
end
```

## 超时与进程清理

传输层内置两层超时保护（读取线程 + 带截止时间的队列，主线程按剩余时间计算每次等待）：

- **read_timeout**（默认 600 秒）：读取 stdout 的总时长预算，超过即抛 `ReadTimeoutError`。
- **idle_timeout**（默认 120 秒）：相邻两行输出之间的最长间隔，卡死无输出时抛 `ReadTimeoutError`；设为 `nil` 可关闭。

`ReadTimeoutError` 继承自 `CLIConnectionError`，携带 `kind`（`:total` / `:idle`）、`timeout`、`lines_read`（超时前已读到的行数）。

进程清理方面：

- 每个 CLI 子进程在启动时登记到全局注册表（`SubprocessCLITransport::ACTIVE_PROCESSES`，线程安全），退出/关闭时注销。
- 无论正常结束、超时还是解析出错，`run` 的 ensure 块都会走**优雅关停阶梯**：先等 3 秒自然退出 → `SIGTERM` → 再等 1 秒 → `SIGKILL`（Windows 上 `SIGTERM` 可能抛 `Errno::EINVAL`，会被吞掉并继续强杀）。
- `at_exit` 钩子会在 Ruby 进程退出时终止注册表里所有仍存活的 CLI 子进程，避免孤儿进程（幂等，已死进程自动忽略）。

另外，单行 stdout 超过 1MB 会抛 `CLIJSONDecodeError`（而不是无限缓冲）；每行解析前会强制 UTF-8 编码并 scrub 无效字节；stderr 只保留最近 20 行用于 `ProcessError`。

## 错误处理

```ruby
begin
  KimiAgentSDK.query(prompt: "你好") { |msg| puts msg }
rescue KimiAgentSDK::CLINotFoundError
  puts "请先安装 Kimi Code CLI"
rescue KimiAgentSDK::ReadTimeoutError => e
  puts "读取超时（#{e.kind}，已读 #{e.lines_read} 行）: #{e.message}"
rescue KimiAgentSDK::ProcessError => e
  puts "CLI 失败，退出码 #{e.exit_code}: #{e.stderr}"
rescue KimiAgentSDK::CLIJSONDecodeError => e
  puts "输出解析失败: #{e.line}"
end
```

## 与 Claude Agent SDK for Ruby 的关系

本项目参考 [claude-agent-sdk-ruby](../claude-agent-sdk-ruby) 的架构（传输层 → 解析器 → 类型 → `query()`），但面向 Kimi Code CLI。Kimi Code 的 stream-JSON 是 OpenAI 风格的消息转储，比 Claude Code 的协议简单，因此本 SDK 也更轻量：

- 已实现：一次性 `query()`、类型化消息流、会话恢复、模型/权限/技能等 CLI 选项、错误层级
- 未实现（Kimi Code CLI 暂无对应接口）：双向控制协议、进程内工具回调、可编程权限回调

## 许可证

MIT
