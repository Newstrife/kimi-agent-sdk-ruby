# frozen_string_literal: true

module KimiAgentSDK
  # Assistant text reply.
  class AssistantMessage
    attr_accessor :content

    def initialize(content:)
      @content = content
    end

    alias text content

    def to_s
      content.to_s
    end
  end

  # The model requested a tool call (e.g. Read, Bash).
  class ToolUseMessage
    attr_accessor :id, :name, :arguments

    # @param id [String] tool call id ("tool_...")
    # @param name [String] tool name ("Read", "Bash", ...)
    # @param arguments [Hash] decoded JSON arguments
    def initialize(id:, name:, arguments: {})
      @id = id
      @name = name
      @arguments = arguments
    end

    def to_s
      "#{name}(#{arguments})"
    end
  end

  # Result of an executed tool call.
  class ToolResultMessage
    attr_accessor :tool_call_id, :content

    def initialize(tool_call_id:, content:)
      @tool_call_id = tool_call_id
      @content = content
    end

    def to_s
      content.to_s
    end
  end

  # Session metadata emitted at the end of a run.
  # Carries the session_id needed to resume the conversation.
  class ResultMessage
    attr_accessor :session_id, :command, :content

    def initialize(session_id:, command:, content:)
      @session_id = session_id
      @command = command
      @content = content
    end
  end

  # Options controlling how the kimi CLI is spawned.
  class KimiAgentOptions
    attr_accessor :model, :cwd, :resume, :continue_session,
                  :yolo, :plan, :skills_dirs, :env, :cli_path,
                  :read_timeout, :idle_timeout

    # @param model [String, nil] model alias, e.g. "kimi-code/kimi-for-coding-highspeed"
    # @param cwd [String, nil] working directory for the CLI process
    # @param resume [String, nil] session id to resume (maps to `kimi --session <id>`)
    # @param continue_session [Boolean] continue the previous session for the cwd (`kimi --continue`)
    # @param yolo [Boolean] auto-approve all actions (`kimi --yolo`)
    # @param plan [Boolean] start in plan mode (`kimi --plan`)
    # @param skills_dirs [Array<String>] extra skill directories (repeatable `--skills-dir`)
    # @param env [Hash{String => String}] extra environment variables for the subprocess
    # @param cli_path [String, nil] path/override for the kimi executable (default: "kimi" on PATH)
    # @param read_timeout [Numeric, nil] total time budget (seconds) for reading the CLI's
    #   stdout, default 600; nil means no total limit. Exceeding it raises ReadTimeoutError.
    # @param idle_timeout [Numeric, nil] maximum gap (seconds) between two consecutive stdout
    #   lines, default 120; nil disables the idle check. Exceeding it raises ReadTimeoutError.
    def initialize(model: nil, cwd: nil, resume: nil, continue_session: false,
                   yolo: false, plan: false, skills_dirs: [], env: {}, cli_path: nil,
                   read_timeout: 600, idle_timeout: 120)
      @model = model
      @cwd = cwd
      @resume = resume
      @continue_session = continue_session
      @yolo = yolo
      @plan = plan
      @skills_dirs = skills_dirs
      @env = env
      @cli_path = cli_path
      @read_timeout = read_timeout
      @idle_timeout = idle_timeout
    end
  end
end
