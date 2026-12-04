require "minitest"

class ReportTest < Minitest::Test
  def test_error
    raise ArgumentError, "boom"
  end

  def test_failure
    assert_equal [1, 2], [1, 3]
  end

  def test_pass
    assert true
  end

  def test_skip
    skip "not yet"
  end
end

class TeardownErrorTest < Minitest::Test
  def teardown
    raise "teardown broke"
  end

  def test_fails_then_teardown_errors
    flunk "first"
  end

  def test_passes_then_teardown_errors
    assert true
  end
end

class UnexpectedInAssertionTest < Minitest::Test
  def test_assert_output_wraps_errors
    assert_output("x") { raise TypeError, "inside" }
  end
end

passed = Minitest.run
puts "passed: #{passed}"

passed = Minitest.run(["-n", "test_pass"])
puts "passed: #{passed}"

passed = Minitest.run(["--name=/ReportTest#test_(pass|skip)/"])
puts "passed: #{passed}"

passed = Minitest.run(["-e", "/error|failure|teardown|wraps/"])
puts "passed: #{passed}"
