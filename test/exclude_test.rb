require "minitest"

class ExcludeTest < Minitest::Test
  def test_excluded
    flunk "excluded test ran"
  end

  def test_kept
    assert true
  end
end

Minitest.exclude("ExcludeTest#test_excluded", "Spinel cannot pass it")
Minitest.exclude("ExcludeTest#test_renamed", "gone upstream")

p Minitest.excluded

passed = Minitest.run
puts "passed: #{passed}"

passed = Minitest.run(["-n", "/ExcludeTest/"])
puts "passed: #{passed}"
