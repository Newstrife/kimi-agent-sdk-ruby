# frozen_string_literal: true

module KimiAgentSDK
  # Parses one decoded stream-JSON hash into typed message objects.
  #
  # Kimi Code emits OpenAI-style message dumps, one JSON object per line:
  #   {"role":"assistant","tool_calls":[{...}]}        -> ToolUseMessage (one per call)
  #   {"role":"assistant","content":"..."}             -> AssistantMessage
  #   {"role":"tool","tool_call_id":"...","content":..}-> ToolResultMessage
  #   {"role":"meta","type":"session.resume_hint",..}  -> ResultMessage
  module MessageParser
    module_function

    # @param hash [Hash] decoded JSON object (string keys)
    # @return [Array] zero or more typed messages (unknown roles are skipped)
    def parse(hash)
      case hash["role"]
      when "assistant"
        tool_calls = hash["tool_calls"]
        return [AssistantMessage.new(content: hash["content"])] if tool_calls.nil? || tool_calls.empty?

        tool_calls.map do |call|
          fn = call["function"] || {}
          ToolUseMessage.new(
            id: call["id"],
            name: fn["name"],
            arguments: decode_arguments(fn["arguments"])
          )
        end
      when "tool"
        [ToolResultMessage.new(tool_call_id: hash["tool_call_id"], content: hash["content"])]
      when "meta"
        [ResultMessage.new(session_id: hash["session_id"], command: hash["command"], content: hash["content"])]
      else
        [] # forward compatibility: ignore unknown roles
      end
    end

    # Tool arguments arrive as a JSON-encoded string; decode defensively.
    def decode_arguments(raw)
      return {} if raw.nil? || raw.to_s.empty?

      JSON.parse(raw)
    rescue JSON::ParserError
      { "_raw" => raw }
    end
  end
end
