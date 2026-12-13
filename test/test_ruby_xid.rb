require 'minitest/autorun'
require 'ruby_xid'

class XidTest < Minitest::Test
  TestXids = [
    # taken from https://github.com/rs/xid/blob/master/id_test.go
    {
      'xid': Xid.new([0x4d, 0x88, 0xe1, 0x5b, 0x60, 0xf4, 0x86, 0xe4, 0x28, 0x41, 0x2d, 0xc9]),
      'ts': 1300816219,
      'machine': [0x60, 0xf4, 0x86].map(&:chr).join(''),
      'pid': 0xe428,
      'counter': 4271561
    },
    {
      'xid': Xid.new([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]),
      'ts': 0,
      'machine': [0x00, 0x00, 0x00].map(&:chr).join(''),
      'pid': 0x0000,
      'counter': 0
    },
    {
      'xid': Xid.new([0x00, 0x00, 0x00, 0x00, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0x00, 0x00, 0x01]),
      'ts': 0,
      'machine': [0xaa, 0xbb, 0xcc].map(&:chr).join(''),
      'pid': 0xddee,
      'counter': 1
    }
  ]

  def test_no_duplicates
    collect = []
    1000.times { collect << Xid.new }
    ids = collect.each(&:to_s)
    assert_equal (ids | []).length, 1000
  end

  def test_from_string
    x = Xid.new
    y = Xid.from_string(x.to_s)

    assert_equal x.value, y.value
    assert_equal x.bytes, y.bytes
    assert_equal x.to_s, y.to_s
  end

  def test_xid_always_reversible
    10.times do
      str = Xid.new.to_s
      assert_equal(Xid.from_string(str).to_s, str)
    end
  end

  def test_timestamp
    TestXids.each do |x|
      assert_equal(x[:xid].time, x[:ts])
    end
  end

  def test_machine
    TestXids.each do |x|
      assert_equal(x[:xid].machine, x[:machine])
    end
  end

  def test_pid
    TestXids.each do |x|
      assert_equal(x[:xid].pid, x[:pid])
    end
  end

  def test_counter
    TestXids.each do |x|
      assert_equal(x[:xid].counter, x[:counter])
    end
  end

  def test_copy_array_from_golang
    x = Xid.new([0x4d, 0x88, 0xe1, 0x5b, 0x60, 0xf4,
             0x86, 0xe4, 0x28, 0x41, 0x2d, 0xc9])
    assert_equal('9m4e2mr0ui3e8a215n4g', x.to_s)
  end

  def test_copy_string_from_golang
    x = Xid.from_string('9m4e2mr0ui3e8a215n4g')
    assert_equal(x.value, [0x4d, 0x88, 0xe1, 0x5b, 0x60, 0xf4,
                               0x86, 0xe4, 0x28, 0x41, 0x2d, 0xc9])
  end

  def test_thread_safety
    threads = []

    100.times do
      threads << Thread.new { 100.times { Xid.new } }
    end

    threads.each(&:join)
  end

  def test_thread_safety_unique_ids
    results = Queue.new
    threads = 8.times.map do
      Thread.new { 50_000.times { results << Xid.new.bytes } }
    end
    threads.each(&:join)

    all = []
    all << results.pop until results.empty?
    assert_equal 400_000, all.size
    assert_equal all.size, all.uniq.size
  end

  def test_base32_round_trip_random_bytes
    500.times do
      bytes = SecureRandom.random_bytes(12)
      str = Xid::Base32.b32encode(bytes)
      assert_match(/\A[0-9a-v]{20}\z/, str)
      assert_equal bytes, Xid.from_string(str).bytes
    end
  end
end
