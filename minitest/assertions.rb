require "stringio"

module Minitest
  ##
  # Minitest Assertions. All assertion methods accept a +msg+ which is
  # printed if the assertion fails.
  #
  # Protocol: Nearly everything here boils up to +assert+, which
  # expects to be able to increment an instance accessor named
  # +assertions+. This is not provided by Assertions and must be
  # provided by the thing including Assertions. See Minitest::Runnable
  # for an example.

  module Assertions
    class Undefined # :nodoc:
      def inspect
        "UNDEFINED"
      end
    end

    UNDEFINED = Undefined.new # :nodoc:

    ##
    # Returns a diff between +exp+ and +act+. If it doesn't make sense to
    # diff the output (single line, short output), then it returns a basic
    # comparison between the two. The diff is computed in Ruby, where minitest
    # runs diff -u.

    def diff(exp, act)
      expect = mu_pp_for_diff(exp)
      butwas = mu_pp_for_diff(act)

      return "Expected: #{mu_pp exp}\n  Actual: #{mu_pp act}" unless
        need_to_diff?(expect, butwas)

      if expect == butwas
        klass = exp.class
        return [
          "No visible difference in the #{klass}#inspect output.\n",
          "You should look at the implementation of #== on ",
          "#{klass} or its members.\n",
          expect,
        ].join
      end

      Minitest::Assertions.unified_diff(expect, butwas)
    end

    def need_to_diff?(expect, butwas) # :nodoc:
      e1 = expect.include?("\n")
      e2 = expect.include?("\\n")
      b1 = butwas.include?("\n")
      b2 = butwas.include?("\\n")

      (e1 ^ e2) || (b1 ^ b2) || expect.size > 30 || butwas.size > 30 || expect == butwas
    end

    ##
    # A unified diff of two strings, line by line, with three lines of
    # context, in the format of <tt>diff -u</tt>.

    def self.unified_diff(expect, butwas) # :nodoc:
      a = expect.split("\n", -1)
      b = butwas.split("\n", -1)
      a.pop if a.last == ""
      b.pop if b.last == ""

      ops = diff_ops(a, b)

      out = String.new("--- expected\n+++ actual\n")
      context = 3
      i = 0
      while i < ops.size
        if ops[i][0] == " "
          i += 1
          next
        end

        first = i - context
        first = 0 if first < 0
        last = i
        j = i
        while j < ops.size
          if ops[j][0] != " "
            last = j
            j += 1
          else
            run = j
            run += 1 while run < ops.size && ops[run][0] == " "
            break if run >= ops.size || run - j > context * 2
            j = run
          end
        end
        stop = last + context
        stop = ops.size - 1 if stop > ops.size - 1

        a_start = 0
        b_start = 0
        k = 0
        while k < first
          a_start += 1 unless ops[k][0] == "+"
          b_start += 1 unless ops[k][0] == "-"
          k += 1
        end
        a_count = 0
        b_count = 0
        body = String.new
        k = first
        while k <= stop
          op = ops[k]
          a_count += 1 unless op[0] == "+"
          b_count += 1 unless op[0] == "-"
          body << op[0] << op[1] << "\n"
          k += 1
        end

        out << "@@ -#{hunk_range(a_start, a_count)} +#{hunk_range(b_start, b_count)} @@\n"
        out << body
        i = stop + 1
      end
      out
    end

    def self.hunk_range(start, count) # :nodoc:
      return "#{start + 1}" if count == 1
      return "#{start},0" if count == 0
      "#{start + 1},#{count}"
    end

    def self.diff_ops(a, b) # :nodoc:
      n = a.size
      m = b.size
      lcs = Array.new(n + 1) { Array.new(m + 1, 0) }
      i = n - 1
      while i >= 0
        j = m - 1
        while j >= 0
          lcs[i][j] = if a[i] == b[j]
                        lcs[i + 1][j + 1] + 1
                      elsif lcs[i + 1][j] >= lcs[i][j + 1]
                        lcs[i + 1][j]
                      else
                        lcs[i][j + 1]
                      end
          j -= 1
        end
        i -= 1
      end

      ops = []
      i = 0
      j = 0
      while i < n && j < m
        if a[i] == b[j]
          ops << [" ", a[i]]
          i += 1
          j += 1
        elsif lcs[i + 1][j] >= lcs[i][j + 1]
          ops << ["-", a[i]]
          i += 1
        else
          ops << ["+", b[j]]
          j += 1
        end
      end
      while i < n
        ops << ["-", a[i]]
        i += 1
      end
      while j < m
        ops << ["+", b[j]]
        j += 1
      end
      ops
    end

    ##
    # This returns a human-readable version of +obj+. By default
    # #inspect is called.

    def mu_pp(obj)
      s = obj.inspect

      return s unless String === obj &&
        (obj.encoding != Encoding.default_external || !obj.valid_encoding?)

      enc = "# encoding: #{obj.encoding}"
      val = "#    valid: #{obj.valid_encoding?}"

      [enc, val, s].join("\n")
    end

    ##
    # This returns a diff-able more human-readable version of +obj+.
    # This differs from the regular mu_pp because it expands escaped
    # newlines and makes hex-values (like object_ids) generic.

    def mu_pp_for_diff(obj)
      str = mu_pp(obj)

      # both '\n' & '\\n' (_after_ mu_pp (aka inspect))
      single = str.match?(/(?<!\\|^)\\n/)
      double = str.match?(/(?<=\\|^)\\n/)

      if single ^ double
        str = if single
                str.gsub(/\\?\\n/) { |s| s == "\\n" ? "\n" : s }
              else
                str.gsub(/\\?\\n/) { |s| s == "\\\\n" ? "\\n\n" : s }
              end
      end

      str.gsub(/:0x[a-fA-F0-9]{4,}/m, ":0xXXXXXX")
    end

    ##
    # Fails unless +test+ is truthy.

    def assert(test, msg = nil)
      self.assertions += 1
      unless test
        msg ||= "Expected #{mu_pp test} to be truthy."
        msg = msg.call if Proc === msg
        raise Minitest::Assertion, msg
      end
      true
    end

    def _synchronize # :nodoc:
      yield
    end

    ##
    # Fails unless +obj+ is empty.

    def assert_empty(obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp(obj)} to be empty" }
      assert_predicate obj, :empty?, msg
    end

    ##
    # Fails unless <tt>exp == act</tt> printing the difference between
    # the two, if possible.
    #
    # For nil, use assert_nil.
    # For floats, use assert_in_delta or assert_in_epsilon.

    def assert_equal(exp, act, msg = nil)
      msg = message(msg, nil) { diff exp, act }

      refute_nil exp, message { "Use assert_nil if expecting nil" } if nil == exp

      assert exp == act, msg
    end

    ##
    # For comparing Floats. Fails unless +exp+ and +act+ are within +delta+
    # of each other.

    def assert_in_delta(exp, act, delta = 0.001, msg = nil)
      n = (exp - act).abs
      msg = message(msg) {
        "Expected |#{exp} - #{act}| (#{n}) to be <= #{delta}"
      }
      assert delta >= n, msg
    end

    ##
    # For comparing Floats. Fails unless +exp+ and +act+ have a relative
    # error less than +epsilon+.

    def assert_in_epsilon(exp, act, epsilon = 0.001, msg = nil)
      assert_in_delta exp, act, [exp.abs, act.abs].min * epsilon, msg
    end

    ##
    # Fails unless +collection+ includes +obj+.

    def assert_includes(collection, obj, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp collection} to include #{mu_pp obj}"
      }
      assert_respond_to collection, :include?
      assert collection.include?(obj), msg
    end

    ##
    # Fails unless +obj+ is an instance of +cls+.

    def assert_instance_of(cls, obj, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp obj} to be an instance of #{cls}, not #{obj.class}"
      }

      assert obj.instance_of?(cls), msg
    end

    ##
    # Fails unless +obj+ is a kind of +cls+.

    def assert_kind_of(cls, obj, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp obj} to be a kind of #{cls}, not #{obj.class}"
      }

      assert obj.kind_of?(cls), msg
    end

    ##
    # Fails unless +matcher+ <tt>=~</tt> +obj+.

    def assert_match(matcher, obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp matcher} to match #{mu_pp obj}" }
      assert_respond_to matcher, :=~
      matcher = Regexp.new(Regexp.escape(matcher)) if String === matcher
      md = matcher.match(obj)
      assert md, msg

      md
    end

    ##
    # Fails unless +obj+ is nil

    def assert_nil(obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp obj} to be nil" }
      assert nil == obj, msg
    end

    ##
    # For testing with binary operators. Eg:
    #
    #   assert_operator 5, :<=, 4

    def assert_operator(o1, op, o2 = UNDEFINED, msg = nil)
      return assert_predicate(o1, op, msg) if UNDEFINED.equal?(o2)
      assert_respond_to o1, op
      msg = message(msg) { "Expected #{mu_pp o1} to be #{op} #{mu_pp o2}" }
      assert o1.__send__(op, o2), msg
    end

    ##
    # Fails if stdout or stderr do not output the expected results.
    # Pass in nil if you don't care about that streams output. Pass in
    # "" if you require it to be silent. Pass in a regexp if you want
    # to pattern match.
    #
    #   assert_output(/hey/) { method_with_output }

    def assert_output(stdout = nil, stderr = nil)
      flunk "assert_output requires a block to capture output." unless
        block_given?

      out, err = capture_io do
        yield
      end

      y = true
      x = true
      if stderr
        y = Regexp === stderr ? assert_match(stderr, err, "In stderr") : assert_equal(stderr, err, "In stderr")
      end
      if stdout
        x = Regexp === stdout ? assert_match(stdout, out, "In stdout") : assert_equal(stdout, out, "In stdout")
      end

      (!stdout || x) && (!stderr || y)
    rescue Assertion
      raise
    rescue => e
      raise UnexpectedError, e
    end

    ##
    # Fails unless +path+ exists.

    def assert_path_exists(path, msg = nil)
      msg = message(msg) { "Expected path '#{path}' to exist" }
      assert File.exist?(path), msg
    end

    ##
    # For testing with pattern matching.
    #
    #   # pass
    #   assert_pattern { [1,2,3] => [Integer, Integer, Integer] }
    #
    #   # fail "length mismatch (given 3, expected 1)"
    #   assert_pattern { [1,2,3] => [Integer] }

    def assert_pattern
      flunk "assert_pattern requires a block to capture errors." unless block_given?

      yield
      pass
    rescue NoMatchingPatternError => e
      flunk e.message
    end

    ##
    # For testing with predicates. Eg:
    #
    #   assert_predicate str, :empty?

    def assert_predicate(o1, op, msg = nil)
      assert_respond_to o1, op, include_all: true
      msg = message(msg) { "Expected #{mu_pp o1} to be #{op}" }
      assert o1.__send__(op), msg
    end

    ##
    # Fails unless the block raises one of +exp+. Returns the
    # exception matched so you can check the message, attributes, etc.
    #
    # +exp+ takes an optional message on the end to help explain
    # failures and defaults to StandardError.

    def assert_raises(*exp)
      flunk "assert_raises requires a block to capture errors." unless
        block_given?

      msg = String === exp.last ? "#{exp.pop}.\n" : nil
      exp << StandardError if exp.empty?

      begin
        yield
      rescue Minitest::Assertion => e
        raise e unless exp.any? { |k| k === e }
        pass
        return e
      rescue SignalException, SystemExit
        raise
      rescue Exception => e
        if exp.any? { |k| k === e }
          pass
          return e
        end
        flunk proc {
          exception_details(e, "#{msg}#{mu_pp exp} exception expected, not")
        }
      end

      shown = exp.size == 1 ? mu_pp(exp.first) : mu_pp(exp)

      flunk "#{msg}#{shown} expected but nothing was raised."
    end

    ##
    # Fails unless +obj+ responds to +meth+.
    # include_all defaults to false to match Object#respond_to?

    def assert_respond_to(obj, meth, msg = nil, include_all: false)
      msg = message(msg) { "Expected #{mu_pp obj} (#{obj.class}) to respond to ##{meth}" }
      assert obj.respond_to?(meth, include_all), msg
    end

    ##
    # Fails unless +exp+ and +act+ are #equal?

    def assert_same(exp, act, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp act} to be the same as #{mu_pp exp}"
      }

      refute_nil exp, message { "Use assert_nil if expecting nil" } if nil == exp

      assert exp.equal?(act), msg
    end

    ##
    # Fails if the block outputs anything to stderr or stdout.

    def assert_silent
      assert_output "", "" do
        yield
      end
    end

    ##
    # Fails unless the block throws +sym+

    def assert_throws(sym, msg = nil)
      default = "Expected #{mu_pp sym} to have been thrown"
      caught = true
      value = catch(sym) do
        begin
          yield
        rescue UncaughtThrowError => e
          default += ", not #{mu_pp e.tag}"
        end
        caught = false
      end

      assert caught, message(msg) { default }
      value
    rescue Assertion
      raise
    rescue => e
      raise UnexpectedError, e
    end

    ##
    # Captures $stdout and $stderr into strings:
    #
    #   out, err = capture_io do
    #     puts "Some info"
    #     warn "You did a bad thing"
    #   end

    def capture_io
      _synchronize do
        begin
          captured_stdout = StringIO.new
          captured_stderr = StringIO.new

          orig_stdout = $stdout
          orig_stderr = $stderr
          $stdout = captured_stdout
          $stderr = captured_stderr

          yield

          return captured_stdout.string, captured_stderr.string
        ensure
          $stdout = orig_stdout
          $stderr = orig_stderr
        end
      end
    end

    ##
    # Returns details for exception +e+

    def exception_details(e, msg)
      [
        msg,
        "Class: <#{e.class}>",
        "Message: <#{e.message.inspect}>",
      ].join("\n")
    end

    ##
    # Fails after a given date (in the local time zone).

    def fail_after(y, m, d, msg)
      flunk msg if Time.now > Time.local(y, m, d)
    end

    ##
    # Fails with +msg+.

    def flunk(msg = nil)
      msg ||= "Epic Fail!"
      assert false, msg
    end

    ##
    # Returns a proc that delays generation of an output message. If
    # +msg+ is a proc (eg, from another +message+ call) return +msg+
    # as-is. Otherwise, return a proc that will output +msg+ along
    # with the value of the result of the block passed to +message+.

    def message(msg = nil, ending = ".", &default)
      return msg if Proc === msg
      proc {
        custom = nil == msg ? "" : msg.to_s
        custom = "#{custom}.\n" unless custom.empty?
        "#{custom}#{default.call}#{ending}"
      }
    end

    ##
    # used for counting assertions

    def pass(_msg = nil)
      assert true
    end

    ##
    # Fails if +test+ is truthy.

    def refute(test, msg = nil)
      msg ||= message { "Expected #{mu_pp test} to not be truthy" }
      assert !test, msg
    end

    ##
    # Fails if +obj+ is empty.

    def refute_empty(obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp obj} to not be empty" }
      refute_predicate obj, :empty?, msg
    end

    ##
    # Fails if <tt>exp == act</tt>.

    def refute_equal(exp, act, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp act} to not be equal to #{mu_pp exp}"
      }
      refute exp == act, msg
    end

    ##
    # For comparing Floats. Fails if +exp+ is within +delta+ of +act+.

    def refute_in_delta(exp, act, delta = 0.001, msg = nil)
      n = (exp - act).abs
      msg = message(msg) {
        "Expected |#{exp} - #{act}| (#{n}) to not be <= #{delta}"
      }
      refute delta >= n, msg
    end

    ##
    # For comparing Floats. Fails if +exp+ and +act+ have a relative error
    # less than +epsilon+.

    def refute_in_epsilon(exp, act, epsilon = 0.001, msg = nil)
      refute_in_delta exp, act, [exp.abs, act.abs].min * epsilon, msg
    end

    ##
    # Fails if +obj+ includes +sub+.

    def refute_includes(obj, sub, msg = nil)
      msg = message(msg) { "Expected #{mu_pp obj} to not include #{mu_pp sub}" }
      assert_respond_to obj, :include?
      refute obj.include?(sub), msg
    end

    ##
    # Fails if +obj+ is an instance of +cls+.

    def refute_instance_of(cls, obj, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp obj} to not be an instance of #{cls}"
      }
      refute obj.instance_of?(cls), msg
    end

    ##
    # Fails if +obj+ is a kind of +cls+.

    def refute_kind_of(cls, obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp obj} to not be a kind of #{cls}" }
      refute obj.kind_of?(cls), msg
    end

    ##
    # Fails if +matcher+ <tt>=~</tt> +obj+.

    def refute_match(matcher, obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp matcher} to not match #{mu_pp obj}" }
      assert_respond_to matcher, :=~
      matcher = Regexp.new(Regexp.escape(matcher)) if String === matcher
      refute matcher.match(obj), msg
    end

    ##
    # Fails if +obj+ is nil.

    def refute_nil(obj, msg = nil)
      msg = message(msg) { "Expected #{mu_pp obj} to not be nil" }
      refute nil == obj, msg
    end

    ##
    # This assertion expects a NoMatchingPatternError exception, and will
    # fail if none is raised.

    def refute_pattern
      flunk "refute_pattern requires a block to capture errors." unless block_given?

      yield
      flunk "NoMatchingPatternError expected, but nothing was raised."
    rescue NoMatchingPatternError
      pass
    end

    ##
    # Fails if +o1+ is not +op+ +o2+. Eg:
    #
    #   refute_operator 1, :>, 2 #=> pass
    #   refute_operator 1, :<, 2 #=> fail

    def refute_operator(o1, op, o2 = UNDEFINED, msg = nil)
      return refute_predicate(o1, op, msg) if UNDEFINED.equal?(o2)
      assert_respond_to o1, op
      msg = message(msg) { "Expected #{mu_pp o1} to not be #{op} #{mu_pp o2}" }
      refute o1.__send__(op, o2), msg
    end

    ##
    # Fails if +path+ exists.

    def refute_path_exists(path, msg = nil)
      msg = message(msg) { "Expected path '#{path}' to not exist" }
      refute File.exist?(path), msg
    end

    ##
    # For testing with predicates.
    #
    #   refute_predicate str, :empty?

    def refute_predicate(o1, op, msg = nil)
      assert_respond_to o1, op, include_all: true
      msg = message(msg) { "Expected #{mu_pp o1} to not be #{op}" }
      refute o1.__send__(op), msg
    end

    ##
    # Fails if +obj+ responds to the message +meth+.
    # include_all defaults to false to match Object#respond_to?

    def refute_respond_to(obj, meth, msg = nil, include_all: false)
      msg = message(msg) { "Expected #{mu_pp obj} to not respond to #{meth}" }

      refute obj.respond_to?(meth, include_all), msg
    end

    ##
    # Fails if +exp+ is the same (by object identity) as +act+.

    def refute_same(exp, act, msg = nil)
      msg = message(msg) {
        "Expected #{mu_pp act} to not be the same as #{mu_pp exp}"
      }
      refute exp.equal?(act), msg
    end

    ##
    # Skips the current run. If run in verbose-mode, the skipped run
    # gets listed at the end of the run but doesn't cause a failure
    # exit code.

    def skip(msg = nil, _ignored = nil)
      msg ||= "Skipped, no message given"
      @skip = true
      raise Minitest::Skip, msg
    end

    ##
    # Skips the current run until a given date (in the local time
    # zone).

    def skip_until(y, m, d, msg)
      skip msg if Time.now < Time.local(y, m, d)
      warn "Stale skip_until %p" % [msg]
    end

    ##
    # Was this testcase skipped? Meant for #teardown.

    def skipped?
      @skip == true
    end
  end
end
