# minitest: library entry (require "minitest")
#
# A Spinel-compatible port of minitest 6.1.0. Output is deterministic so that
# a test program prints the same thing under CRuby and Spinel: suites run
# sorted by name, test methods run sorted, and seed and timing are printed
# with --verbose.

require "stringio"

module Minitest
  VERSION = "6.1.0"

  @after_run = []
  @installed_at_exit = false
  @seed = nil
  @reporter = nil
  @excluded = {}
  @excluded_found = []

  def self.seed
    @seed
  end

  def self.seed=(o)
    @seed = o
  end

  def self.reporter
    @reporter
  end

  def self.reporter=(o)
    @reporter = o
  end

  def self.parallel_executor
    nil
  end

  ##
  # Registers an at_exit hook that runs all tests, then exits 1 when
  # a test failed or errored.

  def self.autorun
    return if @installed_at_exit
    @installed_at_exit = true

    at_exit do
      err = $!
      if err.nil? || (SystemExit === err && err.success?)
        passed = Minitest.run(ARGV)
        Minitest.run_after_run_hooks
        exit(1) unless passed
      end
    end
  end

  def self.installed_at_exit?
    @installed_at_exit
  end

  ##
  # A block to run after all tests, in reverse order of registration.

  def self.after_run(&block)
    @after_run << block
  end

  def self.run_after_run_hooks # :nodoc:
    @after_run.reverse_each(&:call)
  end

  ##
  # Leaves out a test, named "Class#test_method", with a reason. If +name+
  # does not match a test, the run reports an error, so a renamed test is
  # noticed.

  def self.exclude(name, reason)
    @excluded[name] = reason
  end

  def self.excluded
    @excluded
  end

  def self.excluded?(name) # :nodoc:
    return false unless @excluded.key?(name)
    @excluded_found << name unless @excluded_found.include?(name)
    true
  end

  def self.excluded_found # :nodoc:
    @excluded_found
  end

  def self.process_args(args = []) # :nodoc:
    options = {
      io: $stdout,
      verbose: false,
      seed: nil,
      include: nil,
      exclude: nil,
    }

    i = 0
    while i < args.size
      arg = args[i]
      case arg
      when "-h", "--help"
        puts "minitest options:"
        puts "    -h, --help                       Display this help."
        puts "    -s, --seed SEED                  Sets random seed for :random run order."
        puts "    -v, --verbose                    Verbose. Show progress processing files."
        puts "    -n, -i, --name, --include PATTERN"
        puts "                                     Include /regexp/ or string for run."
        puts "    -e, -x, --exclude PATTERN        Exclude /regexp/ or string from run."
        exit
      when "-v", "--verbose"
        options[:verbose] = true
      when "-s", "--seed"
        i += 1
        options[:seed] = args[i].to_i
      when "-n", "-i", "--name", "--include"
        i += 1
        options[:include] = args[i]
      when "-e", "-x", "--exclude"
        i += 1
        options[:exclude] = args[i]
      else
        if arg.start_with?("--seed=")
          options[:seed] = arg.delete_prefix("--seed=").to_i
        elsif arg.start_with?("--name=")
          options[:include] = arg.delete_prefix("--name=")
        elsif arg.start_with?("--include=")
          options[:include] = arg.delete_prefix("--include=")
        elsif arg.start_with?("--exclude=")
          options[:exclude] = arg.delete_prefix("--exclude=")
        end
      end
      i += 1
    end

    if options[:seed].nil?
      env_seed = ENV["SEED"]
      options[:seed] = env_seed ? env_seed.to_i : Process.pid % 0xFFFF
    end

    options
  end

  ##
  # Runs all suites with +args+ (as ARGV) and returns true when nothing
  # failed or errored.

  def self.run(args = [])
    options = process_args(args)
    self.seed = options[:seed]
    @excluded_found = []

    reporter = CompositeReporter.new
    reporter << SummaryReporter.new(options[:io], options)
    reporter << ProgressReporter.new(options[:io], options)
    self.reporter = reporter

    reporter.start
    run_all_suites(reporter, options)
    reporter.report
    reporter.passed?
  end

  def self.run_all_suites(reporter, options) # :nodoc:
    suites = Runnable.runnables.sort_by { |suite| suite.name.to_s }
    suites.each do |suite|
      suite.run_suite(reporter, options)
    end
  end

  def self.filter_backtrace(bt) # :nodoc:
    return ["No backtrace"] if bt.nil? || bt.empty?
    kept = bt.reject { |line| line.include?("/minitest.rb:") || line.include?("/minitest/") }
    kept.empty? ? bt.dup : kept
  end

  def self.clock_time # :nodoc:
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  ##
  # Portable shuffle: the same seed gives the same order under CRuby and
  # Spinel, whose Random implementations differ.

  def self.shuffle(list, seed) # :nodoc:
    out = list.dup
    state = seed % 2147483648
    i = out.size - 1
    while i > 0
      state = (state * 1103515245 + 12345) % 2147483648
      j = state % (i + 1)
      out[i], out[j] = out[j], out[i]
      i -= 1
    end
    out
  end

  ##
  # Represents anything "runnable", like Test or Benchmark.

  class Runnable
    attr_accessor :assertions
    attr_accessor :failures
    attr_accessor :time

    def time_it # :nodoc:
      t0 = Minitest.clock_time
      yield
    ensure
      self.time = Minitest.clock_time - t0
    end

    def name
      @NAME
    end

    def name=(o)
      @NAME = o
    end

    ##
    # Returns all public instance methods matching the pattern +re+.

    def self.methods_matching(re)
      public_instance_methods(true).grep(re).map(&:to_s)
    end

    @@runnables = []

    def self.reset # :nodoc:
      @@runnables = []
    end

    ##
    # Returns all subclasses of Runnable.

    def self.runnables
      @@runnables
    end

    ##
    # Returns +runnable_methods+ filtered by options[:include] and
    # options[:exclude], each a String or a "/regexp/" String.

    def self.filter_runnable_methods(options = {})
      pos = options[:include]
      neg = options[:exclude]

      methods = runnable_methods
      if pos
        re = pos =~ %r%\A/(.*)/\z% ? Regexp.new($1) : nil
        methods = methods.select do |m|
          full = "#{self}##{m}"
          re ? (re.match?(m) || re.match?(full)) : (pos == m || pos == full)
        end
      end
      if neg
        re = neg =~ %r%\A/(.*)/\z% ? Regexp.new($1) : nil
        methods = methods.reject do |m|
          full = "#{self}##{m}"
          re ? (re.match?(m) || re.match?(full)) : (neg == m || neg == full)
        end
      end
      methods
    end

    ##
    # Runs all runnable methods of this class, each in its own instance,
    # and has the reporter record each result.

    def self.run_suite(reporter, options = {})
      return if abstract_test_case?

      filter_runnable_methods(options).each do |method_name|
        next if Minitest.excluded?("#{self}##{method_name}")
        run(self, method_name, reporter)
      end
    end

    def self.run(klass, method_name, reporter)
      reporter.prerecord(klass, method_name)
      reporter.record(klass.new(method_name).run)
    end

    ##
    # The order to run tests in: :sorted (the default here, where minitest
    # defaults to :random), :alpha, or :random (seeded by Minitest.seed).

    def self.run_order
      return @run_order if @run_order
      self == Runnable ? :sorted : superclass.run_order
    end

    def self.run_order=(o)
      @run_order = o
    end

    def self.abstract_test_case?
      @abstract_test_case == true
    end

    def self.runnable_methods
      raise NotImplementedError, "subclass responsibility"
    end

    def failure # :nodoc:
      failures.first
    end

    def initialize(name) # :nodoc:
      self.name = name
      self.failures = []
      self.assertions = 0
      self.time = 0.0
    end

    def metadata
      @metadata ||= {}
    end

    attr_writer :metadata

    def metadata?
      !@metadata.nil?
    end

    def run
      raise NotImplementedError, "subclass responsibility"
    end

    def passed?
      raise NotImplementedError, "subclass responsibility"
    end

    def result_code
      raise NotImplementedError, "subclass responsibility"
    end

    def skipped?
      raise NotImplementedError, "subclass responsibility"
    end
  end

  ##
  # Shared code for anything that can get passed to a Reporter.

  module Reportable
    def passed?
      failure.nil?
    end

    def location
      "#{class_name}##{name}"
    end

    def class_name # :nodoc:
      raise NotImplementedError, "subclass responsibility"
    end

    def result_code
      f = failure
      f ? f.result_code : "."
    end

    def skipped?
      f = failure
      !f.nil? && Skip === f
    end

    def error?
      failures.any? { |f| UnexpectedError === f }
    end
  end

  ##
  # A test result, detached from the test instance.

  class Result < Runnable
    include Minitest::Reportable

    attr_accessor :klass

    def self.from(runnable)
      o = runnable

      r = new(o.name)
      r.klass = o.class.name
      r.assertions = o.assertions
      r.failures = o.failures.dup
      r.time = o.time
      r.metadata = o.metadata if o.metadata?
      r
    end

    def class_name # :nodoc:
      klass
    end

    def to_s # :nodoc:
      return location if passed? && !skipped?

      failures.map { |failure|
        "#{failure.result_label}: #{location}:\n#{failure.message}\n"
      }.join("\n")
    end
  end

  ##
  # Defines the API for Reporters.

  class AbstractReporter
    def start
    end

    def prerecord(klass, name)
    end

    def record(result)
    end

    def report
    end

    def passed?
      true
    end
  end

  class Reporter < AbstractReporter # :nodoc:
    attr_accessor :io
    attr_accessor :options

    def initialize(io = $stdout, options = {})
      super()
      self.io = io
      self.options = options
    end

    def verbose?
      options[:verbose] == true
    end
  end

  ##
  # Prints "Class#test_name = 0.00 s = ." for each test in verbose mode, and
  # nothing otherwise.

  class ProgressReporter < Reporter
    def prerecord(klass, name) # :nodoc:
      return unless verbose?
      io.print "%s#%s = " % [klass.name, name]
      io.flush
    end

    def record(result) # :nodoc:
      return unless verbose?
      io.print "%.2f s = " % result.time
      io.puts result.result_code
    end
  end

  ##
  # Collects counts of runs, assertions, failures, errors and skips.

  class StatisticsReporter < Reporter
    attr_accessor :assertions
    attr_accessor :count
    attr_accessor :results
    attr_accessor :start_time
    attr_accessor :total_time
    attr_accessor :failures
    attr_accessor :errors
    attr_accessor :skips
    attr_accessor :excluded
    attr_accessor :unmatched_excludes

    def initialize(io = $stdout, options = {}) # :nodoc:
      super(io, options)

      self.assertions = 0
      self.count = 0
      self.results = []
      self.start_time = 0.0
      self.total_time = 0.0
      self.failures = 0
      self.errors = 0
      self.skips = 0
      self.excluded = 0
      self.unmatched_excludes = []
    end

    def passed? # :nodoc:
      results.all? { |r| r.skipped? } && unmatched_excludes.empty?
    end

    def start # :nodoc:
      self.start_time = Minitest.clock_time
    end

    def record(result) # :nodoc:
      self.count += 1
      self.assertions += result.assertions
      results << result unless result.passed?
    end

    def report # :nodoc:
      self.total_time = Minitest.clock_time - start_time
      self.failures = results.count { |r| !r.skipped? && !r.error? }
      self.errors = results.count { |r| r.error? }
      self.skips = results.count { |r| r.skipped? }

      filtered = !options[:include].nil? || !options[:exclude].nil?
      found = Minitest.excluded_found
      self.unmatched_excludes = filtered ? [] : Minitest.excluded.keys.reject { |name| found.include?(name) }
      self.excluded = found.size
      self.errors += unmatched_excludes.size
    end
  end

  ##
  # Prints each failure and error, then a summary line:
  #
  #   Failure: FooTest#test_bar:
  #   Expected: 1
  #     Actual: 2
  #
  #   2 runs, 2 assertions, 1 failures, 0 errors, 0 skips, 0 excluded

  class SummaryReporter < StatisticsReporter
    def start # :nodoc:
      super
      return unless verbose?
      io.puts "Run options: --seed #{options[:seed]}"
      io.puts
      io.puts "# Running:"
      io.puts
    end

    def report # :nodoc:
      super

      io.puts unless !verbose? || count == 0
      aggregated_results(io)
      unmatched_excludes.each do |name|
        io.print "Error: excluded test #{name} not found\n\n"
      end
      io.puts "Finished in %.6fs" % total_time if verbose?
      io.puts summary
    end

    def aggregated_results(io) # :nodoc:
      results.each do |result|
        result.failures.each do |failure|
          next if Skip === failure && !verbose?
          io.print "#{failure.result_label}: #{result.location}:\n#{failure.message}\n"
          if verbose? && UnexpectedError === failure
            Minitest.filter_backtrace(failure.error.backtrace).each do |line|
              io.print "    #{line}\n"
            end
          end
          io.print "\n"
        end
      end
    end

    def summary # :nodoc:
      "%d runs, %d assertions, %d failures, %d errors, %d skips, %d excluded" %
        [count, assertions, failures, errors, skips, excluded]
    end
  end

  ##
  # Dispatches to several reporters.

  class CompositeReporter < AbstractReporter
    attr_accessor :reporters

    def initialize(*reporters)
      super()
      self.reporters = reporters
    end

    def io # :nodoc:
      reporters.first.io
    end

    def <<(reporter)
      reporters << reporter
    end

    def passed? # :nodoc:
      reporters.all? { |r| r.passed? }
    end

    def start # :nodoc:
      reporters.each { |r| r.start }
    end

    def prerecord(klass, name) # :nodoc:
      reporters.each { |r| r.prerecord(klass, name) }
    end

    def record(result) # :nodoc:
      reporters.each { |r| r.record(result) }
    end

    def report # :nodoc:
      reporters.each { |r| r.report }
    end
  end

  ##
  # Represents run failures.

  class Assertion < Exception
    RE = /in [`'](?:[^']+[#.])?(?:assert|refute|flunk|pass|fail|raise|must|wont)/ # :nodoc:

    def error # :nodoc:
      self
    end

    ##
    # Where was this run before an assertion was raised?

    def location
      bt = Minitest.filter_backtrace(backtrace)
      idx = bt.rindex { |s| s.match?(RE) } || -1
      loc = bt[idx + 1] || bt.last || "unknown:-1"
      loc.sub(/:in .*$/, "")
    end

    def result_code # :nodoc:
      result_label[0, 1]
    end

    def result_label # :nodoc:
      "Failure"
    end
  end

  ##
  # Assertion raised when skipping a run.

  class Skip < Assertion
    def result_label # :nodoc:
      "Skipped"
    end
  end

  ##
  # Assertion wrapping an unexpected error that was raised during a run.

  class UnexpectedError < Assertion
    attr_accessor :error

    def initialize(error) # :nodoc:
      super("Unexpected exception")
      self.error = error
    end

    def backtrace # :nodoc:
      error.backtrace
    end

    def message # :nodoc:
      "#{error.class}: #{error.message}"
    end

    def result_label # :nodoc:
      "Error"
    end
  end

  ##
  # Assertion raised on warning when running in -Werror mode.

  class UnexpectedWarning < Assertion
    def result_label # :nodoc:
      "Warning"
    end
  end

  ##
  # Provides a simple set of guards that you can use in your tests
  # to skip execution if it is not applicable.

  module Guard
    def jruby?(platform = RUBY_ENGINE)
      platform == "jruby"
    end

    def mri?(platform = RUBY_ENGINE)
      platform == "ruby"
    end

    def spinel?(platform = RUBY_ENGINE)
      platform == "spinel"
    end

    def osx?(platform = RUBY_PLATFORM)
      platform.include?("darwin")
    end

    def windows?(platform = RUBY_PLATFORM)
      platform.match?(/mswin|mingw/)
    end
  end

  class Runnable # re-open
    def self.inherited(klass) # :nodoc:
      runnables << klass
      super
    end
  end
end

require "minitest/assertions"
require "minitest/test"
