# frozen_string_literal: true

require "open3"
require "set"

module KimiAgentSDK
  # Spawns the kimi CLI and streams parsed messages from its stdout.
  #
  # Robustness features (synchronous blocking model — no async gem, no fibers):
  # - Read timeouts: a reader thread performs the blocking stdout read and
  #   pushes lines into a Queue; the calling thread pops with a per-iteration
  #   deadline, so the total (read_timeout) and idle (idle_timeout) budgets
  #   are enforced independently. Raises ReadTimeoutError on expiry.
  # - Process cleanup: every spawned CLI is registered in ACTIVE_PROCESSES;
  #   an at_exit hook SIGTERMs anything still alive, and #run's ensure block
  #   always walks the graceful-shutdown ladder (wait -> TERM -> KILL).
  # - Line buffering & encoding: lines longer than MAX_LINE_BYTES raise
  #   CLIJSONDecodeError instead of being buffered unboundedly; each line is
  #   force-encoded to UTF-8 and scrubbed so invalid bytes never crash parsing.
  class SubprocessCLITransport
    # Maximum size of one stream-JSON line; longer lines raise CLIJSONDecodeError.
    MAX_LINE_BYTES = 1024 * 1024
    # How many recent stderr lines to keep (ring buffer) for ProcessError reporting.
    RECENT_STDERR_LINES_LIMIT = 20
    # Seconds to wait for natural exit in the shutdown ladder before SIGTERM.
    WAIT_GRACE_SECONDS = 3

    # Live CLI subprocesses (Process::Waiter objects from Open3.popen3), so the
    # at_exit hook can terminate any still-running child when the parent Ruby
    # process exits. Guarded by a mutex; stored in constants so the registry is
    # a single shared instance across this class and any subclass.
    ACTIVE_PROCESSES = Set.new
    ACTIVE_PROCESSES_MUTEX = Mutex.new

    class << self
      def active_processes
        ACTIVE_PROCESSES
      end

      def register_active_process(wait_thr)
        return unless wait_thr

        ACTIVE_PROCESSES_MUTEX.synchronize { ACTIVE_PROCESSES.add(wait_thr) }
      end

      def deregister_active_process(wait_thr)
        return unless wait_thr

        ACTIVE_PROCESSES_MUTEX.synchronize { ACTIVE_PROCESSES.delete(wait_thr) }
      end

      # Best-effort termination of every still-running child, registered with
      # at_exit at the bottom of this file. Idempotent: already-dead processes
      # (Errno::ESRCH / Errno::EPERM) are ignored, and platforms without SIGTERM
      # (Errno::EINVAL on Windows) fall back to SIGKILL. Deliberately lock-free —
      # at_exit handlers run while other threads are still alive, and blocking
      # on the mutex could starve this handler — and it never raises, so it
      # can't interfere with interpreter shutdown.
      def kill_active_processes
        ACTIVE_PROCESSES.to_a.each do |wait_thr|
          next unless wait_thr.alive?

          begin
            Process.kill("TERM", wait_thr.pid)
          rescue Errno::EINVAL, NotImplementedError
            # SIGTERM unsupported on this platform (e.g. Windows) — force kill.
            begin
              Process.kill("KILL", wait_thr.pid)
            rescue StandardError
              nil
            end
          rescue StandardError
            # Process already gone (Errno::ESRCH) or not permitted (Errno::EPERM).
          end
        end
        ACTIVE_PROCESSES.clear
      rescue StandardError
        # Never let cleanup interfere with interpreter shutdown.
      end
    end

    def initialize(options)
      @options = options
    end

    # Run the CLI for one prompt and yield each parsed message.
    #
    # @param prompt [String]
    # @yield [message] typed message objects in arrival order
    def run(prompt)
      argv = CommandBuilder.new(@options).build(prompt)
      popen_opts = {}
      popen_opts[:chdir] = @options.cwd if @options.cwd

      stdin = stdout = stderr = wait_thr = stderr_thread = nil
      begin
        # NOTE: deliberately NOT using popen3's block form — its ensure does
        # `wait_thr.join`, which hangs forever on a stuck CLI and would run
        # BEFORE our shutdown ladder, defeating the whole timeout protection.
        stdin, stdout, stderr, wait_thr = Open3.popen3(@options.env || {}, *argv, popen_opts)
        self.class.register_active_process(wait_thr)
        stdin.close
        # Read raw bytes; each line is force-encoded/scrubbed individually below.
        stdout.binmode

        # stderr carries thinking summaries and diagnostics; keep only the most
        # recent lines (ring buffer) for ProcessError reporting.
        recent_stderr = []
        stderr_mutex = Mutex.new
        stderr_thread = Thread.new do
          stderr.each_line do |line|
            stderr_mutex.synchronize do
              recent_stderr << line
              recent_stderr.shift if recent_stderr.size > RECENT_STDERR_LINES_LIMIT
            end
          end
        rescue IOError
          nil
        end

        read_stream(stdout) { |message| yield message }

        status = wait_thr.value
        stderr_thread.join(2)
        return if status.success?

        raise ProcessError.new(
          "kimi CLI exited with status #{status.exitstatus}",
          exit_code: status.exitstatus,
          stderr: stderr_mutex.synchronize { recent_stderr.join }
        )
      rescue Errno::ENOENT
        raise CLINotFoundError.new(cli_path: @options.cli_path || "kimi")
      ensure
        # Whatever happened (normal exit, timeout, parse error, exception in the
        # caller's block), terminate the CLI via the shutdown ladder FIRST — a
        # live child holds the pipe ends open (and on Windows, closing the pipes
        # before the child dies can confuse the waiter thread) — then close our
        # ends and drop it from the registry. All steps are idempotent.
        close_gracefully(wait_thr) if wait_thr
        [stdin, stdout, stderr].each do |io|
          next unless io

          begin
            io.close unless io.closed?
          rescue IOError, SystemCallError
            nil
          end
        end
        stderr_thread&.join(1)
        self.class.deregister_active_process(wait_thr) if wait_thr
      end
    end

    private

    # Read stream-JSON lines from stdout with total/idle timeout protection,
    # yielding each parsed message. Returns the number of lines read.
    def read_stream(stdout)
      queue = Queue.new
      # Reader thread: performs the blocking read so the calling thread can
      # enforce deadlines. The limit argument bounds per-read allocation: a
      # line longer than MAX_LINE_BYTES arrives as bounded chunks and is
      # rejected by the size check below instead of being buffered unboundedly.
      reader = Thread.new do
        stdout.each_line("\n", MAX_LINE_BYTES + 1) { |line| queue << line }
      rescue IOError, SystemCallError
        nil # pipe closed mid-read (e.g. process killed after a timeout)
      ensure
        queue << :__eof
      end

      lines_read = 0
      started_at = monotonic
      last_line_at = started_at

      begin
        loop do
          total_deadline = @options.read_timeout && started_at + @options.read_timeout
          idle_deadline = @options.idle_timeout && last_line_at + @options.idle_timeout
          deadline = [total_deadline, idle_deadline].compact.min

          item = pop_with_deadline(queue, deadline)
          if item == :__timeout
            idle_fired = idle_deadline && (!total_deadline || idle_deadline <= total_deadline)
            kind = idle_fired ? :idle : :total
            raise ReadTimeoutError.new(
              kind: kind,
              timeout: kind == :idle ? @options.idle_timeout : @options.read_timeout,
              lines_read: lines_read
            )
          end
          break if item == :__eof

          if item.bytesize > MAX_LINE_BYTES
            raise CLIJSONDecodeError.new(
              "#{item.byteslice(0, 100)}...",
              StandardError.new("stream-JSON line exceeds MAX_LINE_BYTES (#{MAX_LINE_BYTES} bytes)")
            )
          end

          # The CLI can emit invalid bytes (echoed binary/latin-1 output);
          # strip/JSON.parse would raise on invalid encoding and kill the whole
          # stream, so scrub the one bad line instead.
          line = item.force_encoding(Encoding::UTF_8).scrub.strip
          next if line.empty?

          lines_read += 1
          last_line_at = monotonic

          hash =
            begin
              JSON.parse(line)
            rescue JSON::ParserError => e
              raise CLIJSONDecodeError.new(line, e)
            end

          MessageParser.parse(hash).each { |message| yield message }
        end
      ensure
        # On the timeout/error path the reader may still be blocked in IO#read;
        # kill it (Ruby interrupts blocking IO) so no thread is leaked. On the
        # normal path it has already finished (it pushed :__eof last).
        if reader.alive?
          reader.kill
          reader.join
        end
      end

      lines_read
    end

    # Pop one item from the queue, returning :__timeout when +deadline+
    # (CLOCK_MONOTONIC seconds, nil = wait forever) passes first.
    def pop_with_deadline(queue, deadline)
      loop do
        begin
          return queue.pop(true) # non_block
        rescue ThreadError
          now = monotonic
          return :__timeout if deadline && now >= deadline

          sleep(deadline ? [deadline - now, 0.05].min : 0.05)
        end
      end
    end

    # Graceful-shutdown ladder: wait +grace_seconds+ for natural exit, then
    # SIGTERM, wait 1s, then SIGKILL. Every step is best-effort — already-dead
    # processes (Errno::ESRCH / Errno::EPERM) and platforms where SIGTERM is
    # unsupported or ineffective (Errno::EINVAL on Windows) are swallowed so
    # the ladder always runs to completion.
    def close_gracefully(wait_thr, grace_seconds: WAIT_GRACE_SECONDS)
      return if wait_thr.join(grace_seconds) # exited on its own

      pid = wait_thr.pid
      begin
        Process.kill("TERM", pid)
      rescue SystemCallError, NotImplementedError
        # ESRCH/EPERM (already gone) or EINVAL (unsupported on Windows) — continue.
      end
      return if wait_thr.join(1)

      begin
        Process.kill("KILL", pid)
      rescue SystemCallError, NotImplementedError
        nil
      end
      wait_thr.join(1)
    end

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end

# Terminate any CLI subprocess still alive when the parent Ruby process exits.
# Registered once at require time (require is idempotent). Best-effort: the
# handler swallows all errors so it never interferes with interpreter shutdown.
at_exit { KimiAgentSDK::SubprocessCLITransport.kill_active_processes }
