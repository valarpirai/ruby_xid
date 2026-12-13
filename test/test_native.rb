require 'minitest/autorun'
require 'rbconfig'
require 'securerandom'
require 'ruby_xid'

# Checks the C extension against the pure-Ruby reference implementation.
# The Generator test runs either way; the rest are skipped without the extension.
class NativeTest < Minitest::Test
  def native!
    skip 'native extension not loaded' unless Xid.const_defined?(:Native)
  end

  def ruby_in_subprocess(code)
    lib = File.expand_path('../lib', __dir__)
    IO.popen([RbConfig.ruby, '-I', lib, '-r', 'ruby_xid', '-e', code], &:read).strip
  end

  def test_ruby_generator_layout
    gen = Xid::Generator.new(7, 0xAABBCCDD)
    a = Xid.new(gen.generate)
    b = Xid.new(gen.generate)
    assert_equal "\xAA\xBB\xCC".b, a.machine.b
    assert_equal Process.pid & 0xFFFF, a.pid
    assert_equal 8, a.counter
    assert_equal 9, b.counter
  end

  def test_encode_matches_ruby
    native!
    2000.times do
      bytes = SecureRandom.random_bytes(12)
      assert_equal Xid::Base32.ruby_encode(bytes), Xid::Base32.b32encode(bytes)
    end
  end

  def test_decode_matches_ruby
    native!
    2000.times do
      str = Xid::Base32.ruby_encode(SecureRandom.random_bytes(12))
      assert_equal Xid::Base32.ruby_decode_binary(str), Xid::Base32.decode_binary(str)
      assert_equal Xid::Base32.ruby_decode_binary(str), Xid::Base32.decode_binary(str.upcase)
    end
  end

  def test_decode_rejects_bad_input_like_ruby
    bad = [nil, 123, '', 'a' * 19, 'a' * 21, "#{'a' * 19}w", "#{'a' * 19}-", "#{'a' * 20}\n", "#{'a' * 19}\n"]
    bad.each do |input|
      assert_nil Xid::Base32.ruby_decode_binary(input), "ruby accepted #{input.inspect}"
      assert_nil Xid::Base32.decode_binary(input), "active codec accepted #{input.inspect}"
      assert_raises(RuntimeError) { Xid.from_string(input) }
    end
  end

  def test_encode_requires_twelve_byte_string
    native!
    assert_raises(ArgumentError) { Xid::Base32.b32encode('short') }
    assert_raises(TypeError) { Xid::Base32.b32encode(nil) }
  end

  def test_native_generate_layout
    native!
    a = Xid.new
    b = Xid.new
    assert_equal 12, a.bytes.bytesize
    assert_equal a.machine, b.machine
    assert_equal a.pid, b.pid
    assert_equal (a.counter + 1) & 0xFFFFFF, b.counter
    assert_in_delta Time.now.to_i, a.time, 2
  end

  def test_native_counter_wraps_at_24_bits
    native!
    out = ruby_in_subprocess(<<~RUBY)
      Xid.new # first use initialises the generator; set the counter after that
      Xid::Native.setup(1, 2, 0xFFFFFE)
      puts [Xid.new.counter, Xid.new.counter, Xid.new.counter].join(',')
    RUBY
    assert_equal "#{0xFFFFFF},0,1", out
  end

  def test_native_pid_updates_after_fork
    native!
    skip 'fork not supported' unless Process.respond_to?(:fork)
    Xid.new # make sure the generator is initialised in the parent
    reader, writer = IO.pipe
    child = fork do
      reader.close
      writer.write [Process.pid & 0xFFFF, Xid.new.pid].join(',')
      writer.close
      exit!(0)
    end
    writer.close
    expected, actual = reader.read.split(',').map(&:to_i)
    Process.wait(child)
    assert_equal expected, actual
    assert_equal Process.pid & 0xFFFF, Xid.new.pid
  end
end
