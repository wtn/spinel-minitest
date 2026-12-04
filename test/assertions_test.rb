require "minitest/autorun"

class Subject < Minitest::Test
end

class AssertionsTest < Minitest::Test
  def setup
    @tc = Subject.new("test_fake")
  end

  def assert_triggered(expected, klass = Minitest::Assertion)
    e = assert_raises(klass) { yield }
    if Regexp === expected
      assert_match expected, e.message
    else
      assert_equal expected, e.message
    end
  end

  def test_assert
    assert_equal true, @tc.assert(true)
    assert_equal 1, @tc.assertions
    assert_triggered("Expected false to be truthy.") { @tc.assert false }
    assert_triggered("Expected nil to be truthy.") { @tc.assert nil }
    assert_triggered("custom") { @tc.assert false, "custom" }
    assert_triggered("from proc") { @tc.assert false, proc { "from proc" } }
  end

  def test_assert_empty
    @tc.assert_empty []
    @tc.assert_empty ""
    assert_equal 4, @tc.assertions
    assert_triggered("Expected [1] to be empty.") { @tc.assert_empty [1] }
    assert_triggered("msg.\nExpected {a: 1} to be empty.") { @tc.assert_empty({ a: 1 }, "msg") }
  end

  def test_assert_equal
    @tc.assert_equal 1, 1
    @tc.assert_equal "a", "a"
    @tc.assert_equal [1, :b], [1, :b]
    assert_equal 3, @tc.assertions
    assert_triggered("Expected: 1\n  Actual: 2") { @tc.assert_equal 1, 2 }
    assert_triggered("msg.\nExpected: 1\n  Actual: 2") { @tc.assert_equal 1, 2, "msg" }
    assert_triggered("Expected: :a\n  Actual: \"a\"") { @tc.assert_equal :a, "a" }
  end

  def test_assert_equal_nil
    assert_triggered("Use assert_nil if expecting nil.") { @tc.assert_equal nil, nil }
  end

  def test_assert_equal_diff_multiline
    exp = "line one\nline two\nline three\n"
    act = "line one\nline 2\nline three\n"
    diff = <<~DIFF
      --- expected
      +++ actual
      @@ -1,4 +1,4 @@
       "line one
      -line two
      +line 2
       line three
       "
    DIFF
    assert_triggered(diff) { @tc.assert_equal exp, act }
  end

  def test_assert_equal_diff_long_line
    exp = "SELECT * FROM users WHERE users.id = 1"
    act = "SELECT * FROM users WHERE users.id = 2"
    diff = <<~DIFF
      --- expected
      +++ actual
      @@ -1 +1 @@
      -"SELECT * FROM users WHERE users.id = 1"
      +"SELECT * FROM users WHERE users.id = 2"
    DIFF
    assert_triggered(diff) { @tc.assert_equal exp, act }
  end

  def test_assert_equal_diff_hunks
    exp = (1..20).map { |i| "l#{i}" }.join("\n")
    act = exp.sub("l2\n", "x2\n").sub("l18\n", "x18\n")
    diff = <<~DIFF
      --- expected
      +++ actual
      @@ -1,5 +1,5 @@
       "l1
      -l2
      +x2
       l3
       l4
       l5
      @@ -15,6 +15,6 @@
       l15
       l16
       l17
      -l18
      +x18
       l19
       l20"
    DIFF
    assert_triggered(diff) { @tc.assert_equal exp, act }
  end

  def test_assert_equal_diff_no_visible_difference
    a = "a long string that is more than thirty characters"
    b = a.b
    b.force_encoding("UTF-8")
    eq = Struct.new(:v) do
      def ==(other) = false
    end
    msg = /No visible difference in the .*#inspect output.\nYou should look at the implementation of #== on /
    assert_triggered(msg) { @tc.assert_equal eq.new(a), eq.new(a) }
  end

  def test_assert_in_delta
    @tc.assert_in_delta 0.0, 1.0 / 1000, 0.1
    assert_triggered("Expected |0.0 - 0.001| (0.001) to be <= 1.0e-06.") do
      @tc.assert_in_delta 0.0, 1.0 / 1000, 0.000001
    end
  end

  def test_assert_in_epsilon
    @tc.assert_in_epsilon 10_000, 9991
    @tc.assert_in_epsilon 9991, 10_000
    @tc.assert_in_epsilon 1.0, 1.001
    assert_triggered("Expected |10000 - 9990| (10) to be <= 9.99.") do
      @tc.assert_in_epsilon 10_000, 9990
    end
  end

  def test_assert_includes
    @tc.assert_includes [true], true
    assert_equal 2, @tc.assertions
    assert_triggered("Expected [true] to include false.") { @tc.assert_includes [true], false }
    assert_triggered("Expected \"abc\" to include \"z\".") { @tc.assert_includes "abc", "z" }
  end

  def test_assert_instance_of
    @tc.assert_instance_of String, "blah"
    assert_triggered("Expected \"blah\" to be an instance of Integer, not String.") do
      @tc.assert_instance_of Integer, "blah"
    end
  end

  def test_assert_kind_of
    @tc.assert_kind_of Numeric, 1
    assert_triggered("Expected \"blah\" to be a kind of Integer, not String.") do
      @tc.assert_kind_of Integer, "blah"
    end
  end

  def test_assert_match
    md = @tc.assert_match(/\w+/, "blah blah blah")
    assert_equal "blah", md[0]
    @tc.assert_match "a.b", "xa.by"
    assert_equal 4, @tc.assertions
    assert_triggered("Expected /\\d+/ to match \"blah\".") { @tc.assert_match(/\d+/, "blah") }
    assert_triggered("Expected /a\\.b/ to match \"axb\".") { @tc.assert_match "a.b", "axb" }
  end

  def test_assert_nil
    @tc.assert_nil nil
    assert_triggered("Expected 42 to be nil.") { @tc.assert_nil 42 }
  end

  def test_assert_operator
    @tc.assert_operator 2, :>, 1
    @tc.assert_operator [], :empty?
    assert_triggered("Expected 2 to be < 1.") { @tc.assert_operator 2, :<, 1 }
    assert_triggered("Expected [1] to be empty?.") { @tc.assert_operator [1], :empty? }
  end

  def test_assert_output
    @tc.assert_output("out\n", "err\n") do
      puts "out"
      warn "err"
    end
    @tc.assert_output(/o+/) { print "foo" }
    @tc.assert_output(nil, "") { print "ignored" }
    triggered = assert_raises(Minitest::Assertion) do
      @tc.assert_output("a") { print "b" }
    end
    assert_equal "In stdout.\nExpected: \"a\"\n  Actual: \"b\"", triggered.message
    triggered = assert_raises(Minitest::Assertion) do
      @tc.assert_output(nil, /x/) { warn "y" }
    end
    assert_equal "In stderr.\nExpected /x/ to match \"y\\n\".", triggered.message
  end

  def test_assert_silent
    @tc.assert_silent { 1 + 1 }
    assert_triggered("In stderr.\nExpected: \"\"\n  Actual: \"x\"") do
      @tc.assert_silent { $stderr.print "x" }
    end
  end

  def test_assert_path_exists
    @tc.assert_path_exists __FILE__
    assert_triggered("Expected path '/does/not/exist' to exist.") do
      @tc.assert_path_exists "/does/not/exist"
    end
  end

  def test_assert_pattern
    @tc.assert_pattern { [1, 2] => [Integer, Integer] }
    assert_equal 1, @tc.assertions
    assert_triggered("[1, 2, 3]: [1, 2, 3] length mismatch (given 3, expected 1)") do
      @tc.assert_pattern { [1, 2, 3] => [Integer] }
    end
  end

  def test_assert_predicate
    @tc.assert_predicate "", :empty?
    assert_triggered("Expected \"blah\" to be empty?.") { @tc.assert_predicate "blah", :empty? }
  end

  def test_assert_raises
    e = @tc.assert_raises(ArgumentError) { raise ArgumentError, "hi" }
    assert_equal "hi", e.message
    e = @tc.assert_raises(TypeError, ArgumentError) { raise TypeError, "t" }
    assert_kind_of TypeError, e
    e = @tc.assert_raises { raise "default" }
    assert_kind_of RuntimeError, e
    e = @tc.assert_raises(StandardError) { raise KeyError, "subclass" }
    assert_kind_of KeyError, e
    assert_equal 4, @tc.assertions
  end

  def test_assert_raises_assertion
    e = @tc.assert_raises(Minitest::Assertion) { @tc.flunk "inner" }
    assert_equal "inner", e.message
    e = @tc.assert_raises(Minitest::Skip) { @tc.skip "skipped" }
    assert_equal "skipped", e.message
  end

  def test_assert_raises_passes_through_other_assertions
    e = assert_raises(Minitest::Assertion) do
      @tc.assert_raises(ArgumentError) { @tc.flunk "inner" }
    end
    assert_equal "inner", e.message
  end

  def test_assert_raises_nothing_raised
    assert_triggered("StandardError expected but nothing was raised.") do
      @tc.assert_raises { 1 }
    end
    assert_triggered("ArgumentError expected but nothing was raised.") do
      @tc.assert_raises(ArgumentError) { 1 }
    end
    assert_triggered("[ArgumentError, TypeError] expected but nothing was raised.") do
      @tc.assert_raises(ArgumentError, TypeError) { 1 }
    end
    assert_triggered("msg.\nArgumentError expected but nothing was raised.") do
      @tc.assert_raises(ArgumentError, "msg") { 1 }
    end
  end

  def test_assert_raises_wrong_class
    expected = "[TypeError] exception expected, not\nClass: <ArgumentError>\nMessage: <\"bad\">"
    assert_triggered(expected) do
      @tc.assert_raises(TypeError) { raise ArgumentError, "bad" }
    end
  end

  def test_assert_respond_to
    @tc.assert_respond_to "blah", :empty?
    assert_triggered("Expected \"blah\" (String) to respond to #rawr!.") do
      @tc.assert_respond_to "blah", :rawr!
    end
  end

  def test_assert_same
    s = "same"
    @tc.assert_same s, s
    @tc.assert_same :sym, :sym
    assert_triggered("Expected \"xxx\" to be the same as \"xxx\".") do
      @tc.assert_same "xxx", +"xxx"
    end
    assert_triggered("Use assert_nil if expecting nil.") { @tc.assert_same nil, nil }
  end

  def test_assert_throws
    v = @tc.assert_throws(:blah) { throw :blah }
    assert_nil v
    v = @tc.assert_throws(:blah) { throw :blah, 42 }
    assert_equal 42, v
    assert_triggered("Expected :blah to have been thrown.") { @tc.assert_throws(:blah) { 1 } }
    assert_triggered("Expected :blah to have been thrown, not :xxx.") do
      @tc.assert_throws(:blah) { throw :xxx }
    end
  end

  def test_capture_io
    out, err = @tc.capture_io do
      puts "hi"
      $stdout.print "there"
      warn "bye"
    end
    assert_equal "hi\nthere", out
    assert_equal "bye\n", err
  end

  def test_flunk
    assert_triggered("Epic Fail!") { @tc.flunk }
    assert_triggered("custom") { @tc.flunk "custom" }
  end

  def test_message
    assert_equal "default.", @tc.message { "default" }.call
    assert_equal "msg.\ndefault.", @tc.message("msg") { "default" }.call
    assert_equal "default", @tc.message(nil, nil) { "default" }.call
    pr = proc { "kept" }
    assert_same pr, @tc.message(pr) { "default" }
  end

  def test_mu_pp
    assert_equal "\"x\"", @tc.mu_pp("x")
    assert_equal "[1, :a, nil]", @tc.mu_pp([1, :a, nil])
    assert_equal "# encoding: UTF-8\n#    valid: false\n\"\\xFF\"", @tc.mu_pp("\xFF")
  end

  def test_pass
    @tc.pass
    assert_equal 1, @tc.assertions
  end

  def test_refute
    @tc.refute false
    assert_triggered("Expected true to not be truthy.") { @tc.refute true }
    assert_triggered("custom") { @tc.refute 1, "custom" }
  end

  def test_refute_empty
    @tc.refute_empty [1]
    assert_triggered("Expected [] to not be empty.") { @tc.refute_empty [] }
  end

  def test_refute_equal
    @tc.refute_equal 1, 2
    assert_triggered("Expected 1 to not be equal to 1.") { @tc.refute_equal 1, 1 }
  end

  def test_refute_in_delta
    @tc.refute_in_delta 0.0, 1.0, 0.1
    assert_triggered("Expected |0.0 - 0.001| (0.001) to not be <= 0.1.") do
      @tc.refute_in_delta 0.0, 1.0 / 1000, 0.1
    end
  end

  def test_refute_in_epsilon
    @tc.refute_in_epsilon 10_000, 9990
    assert_triggered("Expected |10000 - 9991| (9) to not be <= 9.991.") do
      @tc.refute_in_epsilon 10_000, 9991
    end
  end

  def test_refute_includes
    @tc.refute_includes [true], false
    assert_triggered("Expected [true] to not include true.") { @tc.refute_includes [true], true }
  end

  def test_refute_instance_of
    @tc.refute_instance_of Integer, "blah"
    assert_triggered("Expected \"blah\" to not be an instance of String.") do
      @tc.refute_instance_of String, "blah"
    end
  end

  def test_refute_kind_of
    @tc.refute_kind_of Integer, "blah"
    assert_triggered("Expected \"blah\" to not be a kind of String.") do
      @tc.refute_kind_of String, "blah"
    end
  end

  def test_refute_match
    @tc.refute_match(/\d+/, "blah")
    @tc.refute_match "a.b", "axb"
    assert_equal 4, @tc.assertions
    assert_triggered("Expected /\\w+/ to not match \"blah\".") { @tc.refute_match(/\w+/, "blah") }
  end

  def test_refute_nil
    @tc.refute_nil 42
    assert_triggered("Expected nil to not be nil.") { @tc.refute_nil nil }
  end

  def test_refute_operator
    @tc.refute_operator 2, :<, 1
    assert_triggered("Expected 2 to not be > 1.") { @tc.refute_operator 2, :>, 1 }
  end

  def test_refute_path_exists
    @tc.refute_path_exists "/does/not/exist"
    assert_triggered(/\AExpected path '.*assertions_test.rb' to not exist.\z/) do
      @tc.refute_path_exists __FILE__
    end
  end

  def test_refute_pattern
    @tc.refute_pattern { [1] => [String] }
    assert_triggered("NoMatchingPatternError expected, but nothing was raised.") do
      @tc.refute_pattern { [1] => [Integer] }
    end
  end

  def test_refute_predicate
    @tc.refute_predicate "blah", :empty?
    assert_triggered("Expected \"\" to not be empty?.") { @tc.refute_predicate "", :empty? }
  end

  def test_refute_respond_to
    @tc.refute_respond_to "blah", :rawr!
    assert_triggered("Expected \"blah\" to not respond to empty?.") do
      @tc.refute_respond_to "blah", :empty?
    end
  end

  def test_refute_same
    @tc.refute_same "a", +"a"
    assert_triggered("Expected 1 to not be the same as 1.") { @tc.refute_same 1, 1 }
  end

  def test_skip
    refute @tc.skipped?
    assert_triggered("Skipped, no message given", Minitest::Skip) { @tc.skip }
    assert @tc.skipped?
    assert_triggered("why", Minitest::Skip) { @tc.skip "why" }
  end
end
