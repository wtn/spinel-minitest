require "minitest"

LOG = []

module Plugin
  def before_setup
    super
    LOG << "plugin before_setup"
  end

  def after_teardown
    LOG << "plugin after_teardown"
  ensure
    super
  end
end

class HookTest < Minitest::Test
  include Plugin

  def before_setup
    super
    LOG << "before_setup"
  end

  def setup
    LOG << "setup"
  end

  def after_setup
    LOG << "after_setup"
  end

  def before_teardown
    LOG << "before_teardown"
  end

  def teardown
    LOG << "teardown"
  end

  def after_teardown
    LOG << "after_teardown"
    super
  end

  def test_a
    LOG << "test_a #{name}"
  end

  def test_b
    LOG << "test_b skipped? #{skipped?}"
    skip
  end
end

class SetupFailureTest < Minitest::Test
  def setup
    raise "setup broke"
  end

  def teardown
    LOG << "teardown still runs"
  end

  def test_never_runs
    LOG << "never"
  end
end

class AbstractTest < Minitest::Test
  abstract_test_case!

  def test_inherited
    LOG << "#{self.class}#test_inherited"
  end
end

class ConcreteTest < AbstractTest
end

class OrderTest < Minitest::Test
  def self.run_order = :random

  def test_a = LOG << "order a"
  def test_b = LOG << "order b"
  def test_c = LOG << "order c"
  def test_d = LOG << "order d"
  def test_e = LOG << "order e"
end

class AlphaTest < OrderTest
  i_suck_and_my_tests_are_order_dependent!
end

class PrivateTest < Minitest::Test
  def test_public = LOG << "public"

  private

  def test_private = LOG << "private"
end

def run_and_log(args)
  LOG.clear
  passed = Minitest.run(args)
  puts LOG
  puts "passed: #{passed}"
  puts
end

run_and_log(["-n", "/HookTest/"])
run_and_log(["-n", "/SetupFailureTest/"])
run_and_log(["-n", "/AbstractTest|ConcreteTest/"])
run_and_log(["-n", "/OrderTest/", "--seed", "42"])
run_and_log(["-n", "/OrderTest/", "--seed", "42"])
run_and_log(["-n", "/OrderTest/", "--seed", "7"])
run_and_log(["-n", "/AlphaTest/", "--seed", "42"])
run_and_log(["-n", "/PrivateTest/"])

p Minitest::Runnable.runnables.map(&:name).sort
p OrderTest.run_order, HookTest.run_order
p OrderTest.order_dependent?, AlphaTest.order_dependent?, HookTest.order_dependent?
p Minitest.shuffle((1..10).to_a, 1)
