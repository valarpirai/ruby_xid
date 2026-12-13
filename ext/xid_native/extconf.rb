require 'mkmf'

# The extension is optional: without it, Xid uses its pure-Ruby code. If the
# extension cannot be built here (not MRI, no compiler, no Ruby headers),
# write a Makefile that does nothing so `gem install` still succeeds.
can_build =
  begin
    RUBY_ENGINE == 'ruby' &&
      have_header('ruby.h') &&
      try_compile("#include <ruby.h>\nint main(void) { return 0; }\n")
  rescue StandardError
    # mkmf raises when no working compiler is installed.
    false
  end

if can_build
  # Target path puts the compiled library at lib/xid/xid_native.{so,bundle}.
  create_makefile('xid/xid_native')
else
  warn 'ruby_xid: skipping the C extension; using the pure-Ruby implementation.'
  File.write('Makefile', "all:\n\t@:\ninstall:\n\t@:\nclean:\n\t@:\n")
end
