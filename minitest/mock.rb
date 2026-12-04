require "minitest"

module Minitest
  class MockExpectationError < StandardError; end # :nodoc:

  ##
  # A simple and clean mock object framework.
  #
  # All mock objects are an instance of Mock. Methods that Object defines
  # (to_s, inspect, ==, ...) cannot be mocked, because Mock dispatches calls
  # through method_missing.

  class Mock
    class Call # :nodoc:
      attr_reader :retval, :args, :kwargs, :block

      def initialize(retval, args, kwargs, block)
        @retval = retval
        @args = args
        @kwargs = kwargs
        @block = block
      end
    end

    def initialize(delegator = nil)
      @delegator = delegator
      @expected_calls = {}
      @actual_calls = {}
    end

    ##
    # Expect that method +name+ is called, optionally with +args+ (and
    # +kwargs+ or a +blk+), and returns +retval+.
    #
    #   @mock.expect(:meaning_of_life, 42)
    #   @mock.meaning_of_life # => 42
    #
    #   @mock.expect(:do_something_with, true, [some_obj, true])
    #   @mock.do_something_with(some_obj, true) # => true
    #
    #   @mock.expect(:do_something_else, true) do |a1, a2|
    #     a1 == "buggs" && a2 == :bunny
    #   end
    #
    # +args+ is compared to the expected args using case equality (ie, the
    # '===' operator), allowing for less specific expectations.

    def expect(name, retval, args = [], **kwargs, &blk)
      name = name.to_sym

      if blk
        raise ArgumentError, "args ignored when block given" unless args.empty?
        raise ArgumentError, "kwargs ignored when block given" unless kwargs.empty?
      else
        raise ArgumentError, "args must be an array" unless Array === args
      end

      (@expected_calls[name] ||= []) << Call.new(retval, args, kwargs, blk)
      self
    end

    def __call(name, call) # :nodoc:
      args = call.args.inspect[1..-2]
      kwargs = call.kwargs
      unless kwargs.empty?
        args = "#{args}, " unless args.empty?
        args = "#{args}#{kwargs.inspect[1..-2]}"
      end
      "#{name}(#{args}) => #{call.retval.inspect}"
    end

    ##
    # Verify that all methods were called as expected. Raises
    # +MockExpectationError+ if the mock object was not called as
    # expected.

    def verify
      @expected_calls.each do |name, expected|
        actual = @actual_calls[name]
        raise MockExpectationError, "Expected #{__call(name, expected[0])}" unless actual
        if actual.size < expected.size
          got = actual.map { |c| __call(name, c) }.join(", ")
          raise MockExpectationError, "Expected #{__call(name, expected[actual.size])}, got [#{got}]"
        end
      end
      true
    end

    def method_missing(sym, *args, **kwargs, &block) # :nodoc:
      unless @expected_calls.key?(sym)
        if @delegator && @delegator.respond_to?(sym)
          return @delegator.public_send(sym, *args, **kwargs, &block)
        end
        raise NoMethodError, "unmocked method %p, expected one of %p" %
          [sym, @expected_calls.keys.sort_by(&:to_s)]
      end

      actual = (@actual_calls[sym] ||= [])
      expected_call = @expected_calls[sym][actual.size]

      unless expected_call
        raise MockExpectationError, "No more expects available for %p: %p %p" %
          [sym, args, kwargs]
      end

      retval = expected_call.retval
      val_block = expected_call.block

      if val_block
        unless val_block.call(*args, **kwargs, &block)
          raise MockExpectationError, "mocked method %p failed block w/ %p %p" %
            [sym, args, kwargs]
        end

        actual << Call.new(retval, args, kwargs, nil)
        return retval
      end

      expected_args = expected_call.args
      expected_kwargs = expected_call.kwargs

      if expected_args.size != args.size
        raise ArgumentError, "mocked method %p expects %d arguments, got %p" %
          [sym, expected_args.size, args]
      end

      if expected_kwargs.size != kwargs.size
        raise ArgumentError, "mocked method %p expects %d keyword arguments, got %p" %
          [sym, expected_kwargs.size, kwargs]
      end

      i = 0
      while i < args.size
        e = expected_args[i]
        a = args[i]
        unless e === a || e == a
          raise MockExpectationError, "mocked method %p called with unexpected arguments %p" %
            [sym, args]
        end
        i += 1
      end

      unless expected_kwargs.keys.sort_by(&:to_s) == kwargs.keys.sort_by(&:to_s)
        raise MockExpectationError, "mocked method %p called with unexpected keywords %p vs %p" %
          [sym, expected_kwargs.keys, kwargs.keys]
      end

      expected_kwargs.each do |k, e|
        a = kwargs[k]
        unless e === a || e == a
          raise MockExpectationError, "mocked method %p called with unexpected keyword arguments %p vs %p" %
            [sym, expected_kwargs, kwargs]
        end
      end

      actual << Call.new(retval, args, kwargs, nil)
      retval
    end

    def respond_to?(sym, include_private = false) # :nodoc:
      return true if @expected_calls.key?(sym.to_sym)
      return true if @delegator && @delegator.respond_to?(sym, include_private)
      super
    end
  end
end

class Object
  if RUBY_ENGINE == "spinel"
    ##
    # Spinel lacks a per-object method table, so a method cannot be
    # replaced for the duration of a block.

    def stub(name, val_or_callable, *block_args, **block_kwargs, &block)
      raise NotImplementedError, "Object#stub is not supported by Spinel (stubbing #{name})"
    end
  else
    ##
    # Add a temporary stubbed method replacing +name+ for the duration
    # of the +block+. If +val_or_callable+ responds to #call, then it
    # returns the result of calling it, otherwise returns the value
    # as-is. If stubbed method yields a block, +block_args+ will be
    # passed along. Cleans up the stub at the end of the +block+. The
    # method +name+ must exist before stubbing.
    #
    #   def test_stale_eh
    #     obj_under_test = Something.new
    #     refute obj_under_test.stale?
    #
    #     Time.stub :now, Time.at(0) do
    #       assert obj_under_test.stale?
    #     end
    #   end

    def stub(name, val_or_callable, *block_args, **block_kwargs, &block)
      new_name = "__minitest_stub__#{name}"

      metaclass = class << self; self; end

      if respond_to?(name) && !methods.map(&:to_s).include?(name.to_s)
        metaclass.send :define_method, name do |*args, **kwargs|
          super(*args, **kwargs)
        end
      end

      metaclass.send :alias_method, new_name, name

      metaclass.send :define_method, name do |*args, **kwargs, &blk|
        if val_or_callable.respond_to?(:call)
          val_or_callable.call(*args, **kwargs, &blk)
        else
          blk.call(*block_args, **block_kwargs) if blk
          val_or_callable
        end
      end

      block.call(self)
    ensure
      metaclass.send :undef_method, name
      metaclass.send :alias_method, name, new_name
      metaclass.send :undef_method, new_name
    end
  end
end
