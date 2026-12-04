require "minitest/autorun"
require "minitest/mock"

class Greeter
  def greet(name) = "hello #{name}"

  def self.locale = :en
end

class MockTest < Minitest::Test
  def setup
    @mock = Minitest::Mock.new
  end

  def test_expect_and_verify
    @mock.expect(:foo, 42)
    @mock.expect(:bar, :ok, [1, String])
    assert_equal 42, @mock.foo
    assert_equal :ok, @mock.bar(1, "anything")
    assert @mock.verify
  end

  def test_expect_returns_self
    assert_same @mock, @mock.expect(:foo, 1)
  end

  def test_respond_to
    @mock.expect(:foo, 1)
    assert @mock.respond_to?(:foo)
    refute @mock.respond_to?(:bar)
  end

  def test_verify_fails_when_not_called
    @mock.expect(:foo, 42, [1])
    e = assert_raises(Minitest::MockExpectationError) { @mock.verify }
    assert_equal "Expected foo(1) => 42", e.message
  end

  def test_verify_fails_when_called_too_few_times
    @mock.expect(:foo, 1)
    @mock.expect(:foo, 2)
    assert_equal 1, @mock.foo
    e = assert_raises(Minitest::MockExpectationError) { @mock.verify }
    assert_equal "Expected foo() => 2, got [foo() => 1]", e.message
  end

  def test_repeated_expectations_in_order
    @mock.expect(:next, 1)
    @mock.expect(:next, 2)
    assert_equal 1, @mock.next
    assert_equal 2, @mock.next
    e = assert_raises(Minitest::MockExpectationError) { @mock.next }
    assert_equal "No more expects available for :next: [] {}", e.message
  end

  def test_unmocked_method
    @mock.expect(:foo, 1)
    @mock.expect(:bar, 1)
    e = assert_raises(NoMethodError) { @mock.baz }
    assert_equal "unmocked method :baz, expected one of [:bar, :foo]", e.message
  end

  def test_wrong_argument_count
    @mock.expect(:foo, 1, [1])
    e = assert_raises(ArgumentError) { @mock.foo(1, 2) }
    assert_equal "mocked method :foo expects 1 arguments, got [1, 2]", e.message
  end

  def test_unexpected_arguments
    @mock.expect(:foo, 1, [Integer])
    e = assert_raises(Minitest::MockExpectationError) { @mock.foo("x") }
    assert_equal "mocked method :foo called with unexpected arguments [\"x\"]", e.message
  end

  def test_keyword_arguments
    @mock.expect(:foo, :kw, [1], a: 2)
    assert_equal :kw, @mock.foo(1, a: 2)
    assert @mock.verify
  end

  def test_unexpected_keyword_arguments
    @mock.expect(:foo, 1, a: 2)
    e = assert_raises(Minitest::MockExpectationError) { @mock.foo(a: 3) }
    assert_equal "mocked method :foo called with unexpected keyword arguments {a: 2} vs {a: 3}", e.message
  end

  def test_block_expectation
    @mock.expect(:foo, :yes) { |a, b| a == 1 && b == 2 }
    assert_equal :yes, @mock.foo(1, 2)
    @mock.expect(:foo, :no) { |a| a == 1 }
    e = assert_raises(Minitest::MockExpectationError) { @mock.foo(5) }
    assert_equal "mocked method :foo failed block w/ [5] {}", e.message
  end

  def test_args_must_be_array
    e = assert_raises(ArgumentError) { @mock.expect(:foo, 1, :not_array) }
    assert_equal "args must be an array", e.message
  end

  def test_delegator
    mock = Minitest::Mock.new(Greeter.new)
    mock.expect(:greet, "mocked", ["x"])
    assert_equal "mocked", mock.greet("x")
    assert mock.respond_to?(:greet)
  end

  def test_stub
    if spinel?
      e = assert_raises(NotImplementedError) { Greeter.stub(:locale, :gb) { Greeter.locale } }
      assert_equal "Object#stub is not supported by Spinel (stubbing locale)", e.message
    else
      Greeter.stub(:locale, :gb) do
        assert_equal :gb, Greeter.locale
      end
      assert_equal :en, Greeter.locale
    end
  end
end
