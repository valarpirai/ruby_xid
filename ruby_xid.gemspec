Gem::Specification.new do |s|
  s.name = 'ruby_xid'
  s.version = '1.1.0'
  s.required_ruby_version = '>= 1.9.3'
  s.summary = 'Ruby xid implementation'

  s.authors = ['Valarpiraichandran']
  s.email = 'a.valarpirai@gmail.com'

  s.files = Dir['lib/**/*.rb', 'ext/**/*.{c,h,rb}']
  s.extensions = ['ext/xid_native/extconf.rb']
  s.homepage = 'http://github.com/valarpirai/ruby_xid'
  s.require_paths = ['lib']
  s.license = 'MIT'
end
