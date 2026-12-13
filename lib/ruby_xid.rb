# frozen_string_literal: true
# Xid implementatin in Ruby 
require 'socket'
require 'securerandom'
require 'date'
require 'digest'

class Xid

  RAW_LEN = 12

  @@generator = nil

  def initialize(id = nil)
    @@generator ||= self.class.send(:build_generator, init_rand_int, real_machine_id)
    if id
      # Convert array to binary string if needed
      @value = id.is_a?(String) ? id : id.pack('C*')
    else
      @value = @@generator.generate
    end
  end

  def next
    @string = nil
    @value = @@generator.generate
    string
  end

  def value
    # Return as array for backward compatibility
    @value.bytes
  end

  def pid
    # type: () -> int
    (@value.getbyte(7) << 8 | @value.getbyte(8))
  end

  def counter
    # type: () -> int
    @value.getbyte(9) << 16 | @value.getbyte(10) << 8 | @value.getbyte(11)
  end

  def machine
    # type: () -> str
    @value[4, 3]
  end

  def datetime
    Time.at(time).to_datetime
  end

  def time
    # type: () -> int
    @value.getbyte(0) << 24 | @value.getbyte(1) << 16 | @value.getbyte(2) << 8 | @value.getbyte(3)
  end

  def inspect
    "Xid('#{string}')"
  end

  def to_s
    string
  end

  def bytes
    # type: () -> str
    @value
  end

  def ==(other_xid)
    # type: (Xid) -> bool
    to_s == other_xid.to_s
  end

  def <(other_xid)
    # type: (Xid) -> bool
    to_s < other_xid.to_s
  end

  def >(other_xid)
    # type: (Xid) -> bool
    to_s > other_xid.to_s
  end

  def self.from_string(str)
    bin = Base32.decode_binary(str)
    raise 'Invalid Xid' unless bin
    new(bin)
  end

  # Uses the C generator when the native extension is loaded.
  # @param rand_int [Integer] counter start
  # @param machine_id [Integer] machine id
  # @return [#generate] object responding to generate with 12 raw bytes
  def self.build_generator(rand_int, machine_id)
    if const_defined?(:Native)
      Native.setup(machine_id, Process.pid, rand_int)
      Native
    else
      Generator.new(rand_int, machine_id)
    end
  end
  private_class_method :build_generator

  private
  def string
    # type: () -> str
    @string ||= Base32.b32encode(@value)
  end

  def init_rand_int
    # type: () -> int
    SecureRandom.random_number(16_777_215)
  end

  def real_machine_id
    # type: () -> int
    Digest::MD5.digest(Socket.gethostname).unpack('N')[0]
  rescue
    init_rand_int
  end

  # Xid Generator
  class Generator
    attr_accessor :value

    def initialize(rand_val = nil, machine_id = 0)
      @mutex = Mutex.new
      @rand_int = (rand_val || rand(65_535)) & COUNTER_MASK
      @pid = Process.pid
      @machine_id = machine_id
      # Machine (3 bytes) + pid (2 bytes) never change, so build them once.
      @prefix = [machine_id, @pid].pack('NX n')
    end

    def generate
      # () -> str
      now = current_time
      # Counter increment and read must share one critical section,
      # otherwise two threads can observe the same counter value.
      @mutex.synchronize do
        @rand_int = (@rand_int + 1) & COUNTER_MASK
        [now, @prefix, @rand_int << 8].pack('Na5NX')
      end
    end

    COUNTER_MASK = 0xFFFFFF

    if Process.respond_to?(:clock_gettime)
      # Avoids allocating a Time object per id (Ruby 2.1+).
      def current_time
        Process.clock_gettime(Process::CLOCK_REALTIME, :second)
      end
    else
      def current_time
        ::Time.now.to_i
      end
    end
    private :current_time
  end
end

require_relative 'xid/base32'

# Optional C extension. Without it (no compiler, JRuby, ...) the pure-Ruby
# generator and codec above are used.
begin
  require_relative 'xid/xid_native'
rescue LoadError
  # pure Ruby
end
