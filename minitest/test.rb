require "minitest" unless defined?(Minitest::Runnable)

module Minitest
  ##
  # Subclass Test to create your own tests. Typically you'll want a
  # Test subclass per implementation class.
  #
  # See Minitest::Assertions

  class Test < Runnable
    include Minitest::Reportable
    include Minitest::Assertions

    PASSTHROUGH_EXCEPTIONS = [NoMemoryError, SignalException, SystemExit] # :nodoc:

    SETUP_METHODS = %w[before_setup setup after_setup] # :nodoc:

    TEARDOWN_METHODS = %w[before_teardown teardown after_teardown] # :nodoc:

    ##
    # Declare the current class an abstract test case that doesn't run
    # tests except in subclasses.

    def self.abstract_test_case!
      @abstract_test_case = true
    end

    ##
    # Call this at the top of your tests when you absolutely
    # positively need to have ordered tests.

    def self.i_suck_and_my_tests_are_order_dependent!
      @order_dependent = true
    end

    def self.order_dependent? # :nodoc:
      return true if @order_dependent
      self == Test ? false : superclass.order_dependent?
    end

    ##
    # Accepted for compatibility. Diffs use +inspect+.

    def self.make_my_diffs_pretty!
    end

    ##
    # Accepted for compatibility. Tests run serially.

    def self.parallelize_me!
    end

    ##
    # Returns all public instance methods starting with "test_". Based on
    # #run_order, the methods are either sorted or shuffled with
    # Minitest.seed.

    def self.runnable_methods
      methods = methods_matching(/^test_/)
      order = order_dependent? ? :alpha : run_order

      case order
      when :random, :parallel
        Minitest.shuffle(methods.sort, Minitest.seed || 0)
      when :alpha, :sorted
        methods.sort
      else
        raise "Unknown_order: %p" % [order]
      end
    end

    ##
    # Runs a single test with setup/teardown hooks. Override this
    # method to customize how the test is run on a class-by-class
    # basis.

    def run
      time_it do
        capture_exceptions do
          before_setup
          setup
          after_setup

          send(name)
        end

        capture_exceptions { before_teardown }
        capture_exceptions { teardown }
        capture_exceptions { after_teardown }
      end

      Result.from(self)
    end

    ##
    # Provides before/after hooks for setup and teardown. These are
    # meant for library writers, NOT for regular test authors.
    #
    #   module MyMinitestPlugin
    #     def before_setup
    #       super
    #       # ... stuff to do before setup is run
    #     end
    #
    #     def after_teardown
    #       # ... stuff to do after teardown is run
    #       super
    #     end
    #   end

    module LifecycleHooks
      def before_setup; end

      def setup; end

      def after_setup; end

      def before_teardown; end

      def teardown; end

      def after_teardown; end
    end

    def capture_exceptions # :nodoc:
      yield
    rescue NoMemoryError, SignalException, SystemExit
      raise
    rescue Assertion => e
      failures << e
    rescue Exception => e
      failures << UnexpectedError.new(e)
    end

    include LifecycleHooks
    include Guard
    extend Guard
  end
end
