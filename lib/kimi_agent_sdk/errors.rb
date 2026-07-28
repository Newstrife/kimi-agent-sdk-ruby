# frozen_string_literal: true

module KimiAgentSDK
  # Base exception class for all SDK errors.
  class KimiAgentSDKError < StandardError; end

  # Raised when the connection to the Kimi Code CLI fails.
  class CLIConnectionError < KimiAgentSDKError; end

  # Raised when reading the CLI's stdout times out — either the total
  # read_timeout budget was exhausted, or no new line arrived within
  # idle_timeout. The CLI subprocess is reliably terminated (via the
  # graceful-shutdown ladder) BEFORE this error is raised.
  class ReadTimeoutError < CLIConnectionError
    # @return [:total, :idle] which timeout fired
    attr_reader :kind
    # @return [Numeric] the timeout value (seconds) that fired
    attr_reader :timeout
    # @return [Integer] stream-JSON lines successfully read before the timeout
    attr_reader :lines_read

    def initialize(kind:, timeout:, lines_read:)
      @kind = kind
      @timeout = timeout
      @lines_read = lines_read
      detail = kind == :idle ? "no new output for #{timeout}s" : "total read time exceeded #{timeout}s"
      super("Timed out reading from kimi CLI (#{detail}); #{lines_read} line(s) read before timeout")
    end
  end

  # Raised when the kimi CLI executable cannot be found.
  class CLINotFoundError < CLIConnectionError
    attr_reader :cli_path

    def initialize(message = nil, cli_path: nil)
      @cli_path = cli_path
      super(message || "Kimi Code CLI not found#{" (tried: #{cli_path})" if cli_path}. " \
                        "Install it from https://moonshotai.github.io/kimi-code/ and make sure `kimi` is on PATH.")
    end
  end

  # Raised when the kimi CLI process exits with a non-zero status.
  class ProcessError < KimiAgentSDKError
    attr_reader :exit_code, :stderr

    def initialize(message, exit_code: nil, stderr: nil)
      @exit_code = exit_code
      @stderr = stderr
      super(message)
    end
  end

  # Raised when a line of CLI output is not valid JSON.
  class CLIJSONDecodeError < KimiAgentSDKError
    attr_reader :line, :original_error

    def initialize(line, original_error)
      @line = line
      @original_error = original_error
      super("Failed to parse stream-JSON line: #{original_error.message}")
    end
  end
end
