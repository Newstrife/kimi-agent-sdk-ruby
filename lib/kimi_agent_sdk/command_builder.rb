# frozen_string_literal: true

module KimiAgentSDK
  # Builds the kimi CLI argv from a prompt and KimiAgentOptions.
  class CommandBuilder
    def initialize(options)
      @options = options
    end

    # @param prompt [String]
    # @return [Array<String>] argv suitable for Open3.popen3
    def build(prompt)
      argv = [@options.cli_path || "kimi", "-p", prompt, "--output-format", "stream-json"]
      argv += ["-m", @options.model] if @options.model
      argv += ["--session", @options.resume] if @options.resume
      argv << "--continue" if @options.continue_session
      argv << "--yolo" if @options.yolo
      argv << "--plan" if @options.plan
      @options.skills_dirs.each { |dir| argv += ["--skills-dir", dir] }
      argv
    end
  end
end
