# Base32-hex (RFC 4648 section 7, no padding) for 12-byte Xid values.
#
# Ruby's Integer#to_s(32) and String#to_i(32) use the digits 0-9a-v, which is
# exactly the base32-hex alphabet, so both directions are done with integers.
#
# When the native extension is loaded it replaces b32encode and decode_binary.
# The ruby_* methods always stay available as the reference implementation.
class Xid::Base32
  ENCODED_LEN = 20
  RAW_LEN = 12
  # 12 bytes = 96 bits; 20 chars = 100 bits. The last char carries 4 pad bits.
  PAD_BITS = 4
  LOW64 = 0xFFFF_FFFF_FFFF_FFFF
  VALID = /\A[0-9a-v]{20}\z/i

  class << self
    # @param src [String] 12 raw bytes
    # @return [String] 20 char base32-hex string
    def b32encode(src)
      ruby_encode(src)
    end

    # @param src [String] 20 char base32-hex string (case-insensitive)
    # @return [String, nil] 12 raw bytes, or nil if src is not a valid Xid string
    def decode_binary(src)
      ruby_decode_binary(src)
    end

    # @param src [String] 20 char base32-hex string (case-insensitive)
    # @return [Array<Integer>, nil] 12 byte values, or nil if src is invalid
    def b32decode(src)
      bin = decode_binary(src)
      bin && bin.bytes
    end

    # @param src [String, Array<Integer>] 12 raw bytes
    # @return [String] 20 char base32-hex string
    def ruby_encode(src)
      src = src.pack('C*') if src.is_a?(Array)
      hi, lo = src.unpack('Q>L>')
      ((hi << 32 | lo) << PAD_BITS).to_s(32).rjust(ENCODED_LEN, '0').freeze
    end

    # @param src [String] 20 char base32-hex string (case-insensitive)
    # @return [String, nil] 12 raw bytes, or nil if src is invalid
    def ruby_decode_binary(src)
      return nil unless src.is_a?(String) && src =~ VALID
      n = src.to_i(32) >> PAD_BITS
      [n >> 64, n & LOW64].pack('NQ>')
    end

    alias encode b32encode
  end
end
