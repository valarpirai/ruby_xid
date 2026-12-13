/*
 * Native (C) generator and base32-hex codec for Xid.
 *
 * Everything here runs while holding Ruby's global VM lock and never calls
 * back into Ruby between reading and writing the counter, so no mutex is
 * needed. The pure-Ruby implementation in lib/ is used when this library
 * is not compiled.
 */
#include <ruby.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#ifndef _WIN32
#include <pthread.h>
#include <unistd.h>
#endif

#define XID_RAW_LEN 12
#define XID_ENC_LEN 20
#define COUNTER_MASK 0xFFFFFFu

static const char ENC[] = "0123456789abcdefghijklmnopqrstuv";
static unsigned char DEC[256];

/* bytes 4..8 of every id: 3-byte machine id, 2-byte pid. Fixed per process. */
static uint8_t prefix[5];
static uint32_t counter;

#ifndef _WIN32
/* A forked child keeps the parent's memory; give it its own pid. */
static void xid_after_fork_child(void)
{
  uint16_t p = (uint16_t)getpid();
  prefix[3] = (uint8_t)(p >> 8);
  prefix[4] = (uint8_t)p;
}
#endif

/*
 * Xid::Native.setup(machine_id, pid, counter_start) -> nil
 */
static VALUE xid_native_setup(VALUE self, VALUE machine, VALUE pid, VALUE start)
{
  uint32_t m = NUM2UINT(machine);
  uint16_t p = (uint16_t)NUM2UINT(pid);

  prefix[0] = (uint8_t)(m >> 24);
  prefix[1] = (uint8_t)(m >> 16);
  prefix[2] = (uint8_t)(m >> 8);
  prefix[3] = (uint8_t)(p >> 8);
  prefix[4] = (uint8_t)p;
  counter = NUM2UINT(start) & COUNTER_MASK;
  return Qnil;
}

/*
 * Xid::Native.generate -> String (12 raw bytes)
 */
static VALUE xid_native_generate(VALUE self)
{
  unsigned char b[XID_RAW_LEN];
  uint32_t t = (uint32_t)time(NULL);
  uint32_t c;

  /* Read and advance the counter before allocating: rb_str_new may run GC. */
  counter = (counter + 1) & COUNTER_MASK;
  c = counter;

  b[0] = (unsigned char)(t >> 24);
  b[1] = (unsigned char)(t >> 16);
  b[2] = (unsigned char)(t >> 8);
  b[3] = (unsigned char)t;
  memcpy(b + 4, prefix, sizeof(prefix));
  b[9]  = (unsigned char)(c >> 16);
  b[10] = (unsigned char)(c >> 8);
  b[11] = (unsigned char)c;
  return rb_str_new((const char *)b, XID_RAW_LEN);
}

/*
 * Xid::Base32.b32encode(String) -> String (20 chars, frozen)
 * Raises ArgumentError unless given exactly 12 bytes.
 */
static VALUE xid_native_encode(VALUE self, VALUE src)
{
  const unsigned char *i;
  char d[XID_ENC_LEN];

  Check_Type(src, T_STRING);
  if (RSTRING_LEN(src) != XID_RAW_LEN) {
    rb_raise(rb_eArgError, "Xid needs exactly %d bytes", XID_RAW_LEN);
  }
  i = (const unsigned char *)RSTRING_PTR(src);

  d[0]  = ENC[i[0] >> 3];
  d[1]  = ENC[((i[0] << 2) | (i[1] >> 6)) & 0x1f];
  d[2]  = ENC[(i[1] >> 1) & 0x1f];
  d[3]  = ENC[((i[1] << 4) | (i[2] >> 4)) & 0x1f];
  d[4]  = ENC[((i[2] << 1) | (i[3] >> 7)) & 0x1f];
  d[5]  = ENC[(i[3] >> 2) & 0x1f];
  d[6]  = ENC[((i[3] << 3) | (i[4] >> 5)) & 0x1f];
  d[7]  = ENC[i[4] & 0x1f];
  d[8]  = ENC[i[5] >> 3];
  d[9]  = ENC[((i[5] << 2) | (i[6] >> 6)) & 0x1f];
  d[10] = ENC[(i[6] >> 1) & 0x1f];
  d[11] = ENC[((i[6] << 4) | (i[7] >> 4)) & 0x1f];
  d[12] = ENC[((i[7] << 1) | (i[8] >> 7)) & 0x1f];
  d[13] = ENC[(i[8] >> 2) & 0x1f];
  d[14] = ENC[((i[8] << 3) | (i[9] >> 5)) & 0x1f];
  d[15] = ENC[i[9] & 0x1f];
  d[16] = ENC[i[10] >> 3];
  d[17] = ENC[((i[10] << 2) | (i[11] >> 6)) & 0x1f];
  d[18] = ENC[(i[11] >> 1) & 0x1f];
  d[19] = ENC[(i[11] << 4) & 0x1f];
  return rb_obj_freeze(rb_str_new(d, XID_ENC_LEN));
}

/*
 * Xid::Base32.decode_binary(String) -> String (12 raw bytes) or nil
 * Returns nil unless given 20 chars from 0-9a-v (case-insensitive).
 */
static VALUE xid_native_decode(VALUE self, VALUE src)
{
  const unsigned char *s;
  unsigned char v[XID_ENC_LEN], o[XID_RAW_LEN];
  int k;

  if (!RB_TYPE_P(src, T_STRING) || RSTRING_LEN(src) != XID_ENC_LEN) {
    return Qnil;
  }
  s = (const unsigned char *)RSTRING_PTR(src);
  for (k = 0; k < XID_ENC_LEN; k++) {
    v[k] = DEC[s[k]];
    if (v[k] == 0xff) return Qnil;
  }

  o[0]  = (v[0] << 3) | (v[1] >> 2);
  o[1]  = (v[1] << 6) | (v[2] << 1) | (v[3] >> 4);
  o[2]  = (v[3] << 4) | (v[4] >> 1);
  o[3]  = (v[4] << 7) | (v[5] << 2) | (v[6] >> 3);
  o[4]  = (v[6] << 5) | v[7];
  o[5]  = (v[8] << 3) | (v[9] >> 2);
  o[6]  = (v[9] << 6) | (v[10] << 1) | (v[11] >> 4);
  o[7]  = (v[11] << 4) | (v[12] >> 1);
  o[8]  = (v[12] << 7) | (v[13] << 2) | (v[14] >> 3);
  o[9]  = (v[14] << 5) | v[15];
  o[10] = (v[16] << 3) | (v[17] >> 2);
  o[11] = (v[17] << 6) | (v[18] << 1) | (v[19] >> 4);
  return rb_str_new((const char *)o, XID_RAW_LEN);
}

void Init_xid_native(void)
{
  VALUE xid = rb_path2class("Xid");
  VALUE base32 = rb_path2class("Xid::Base32");
  VALUE native = rb_define_module_under(xid, "Native");
  int k;

  memset(DEC, 0xff, sizeof(DEC));
  for (k = 0; k < 32; k++) {
    DEC[(unsigned char)ENC[k]] = (unsigned char)k;
    if (ENC[k] > '9') DEC[(unsigned char)(ENC[k] - 'a' + 'A')] = (unsigned char)k;
  }

  rb_define_module_function(native, "setup", xid_native_setup, 3);
  rb_define_module_function(native, "generate", xid_native_generate, 0);

  /* Replace the pure-Ruby codec; the Ruby versions stay as ruby_* methods. */
  rb_define_singleton_method(base32, "b32encode", xid_native_encode, 1);
  rb_define_singleton_method(base32, "decode_binary", xid_native_decode, 1);

#ifndef _WIN32
  pthread_atfork(NULL, NULL, xid_after_fork_child);
#endif
}
