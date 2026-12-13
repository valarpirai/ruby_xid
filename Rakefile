require 'rake/testtask'

EXT_DIR = 'ext/xid_native'
EXT_GLOB = "lib/xid/xid_native.{so,bundle,dll}"

desc "Compile the C extension into lib/xid/ (warns and continues if there is no toolchain)"
task :compile do
  begin
    Dir.chdir(EXT_DIR) do
      ruby 'extconf.rb'
      sh 'make'
    end
    Dir["#{EXT_DIR}/xid_native.{so,bundle,dll}"].each { |f| cp f, 'lib/xid/' }
  rescue StandardError => e
    warn "C extension not built (#{e.message}); continuing with pure Ruby."
  end
end

desc "Remove compiled extension and build artifacts"
task :clean do
  Dir.chdir(EXT_DIR) { sh 'make clean' if File.exist?('Makefile') }
  rm_f Dir["#{EXT_DIR}/{Makefile,mkmf.log,*.o,*.so,*.bundle,*.dll}"] + Dir[EXT_GLOB]
end

Rake::TestTask.new(:test => :compile) do |t|
  t.libs << 'lib'
  t.libs << 'test'
  t.test_files = FileList['test/**/test_*.rb']
  t.verbose = true
end

desc "Run tests against the compiled extension (run `rake compile` first)"
task :default => :test

desc "Run tests with the pure-Ruby fallback only (hides the compiled extension)"
task :test_pure do
  hidden = Dir[EXT_GLOB].map { |f| [f, "#{f}.off"] }
  hidden.each { |from, to| mv from, to }
  begin
    ruby '-I', 'lib', '-I', 'test', '-e', 'Dir["test/test_*.rb"].each { |f| require "./#{f}" }'
  ensure
    hidden.each { |from, to| mv to, from }
  end
end

desc "Run simple benchmark"
task :benchmark do
  ruby 'simple_benchmark.rb'
end

desc "Run comparative benchmark (requires bson gem)"
task :benchmark_full do
  ruby '-I', 'lib', 'benchmark.rb'
end

desc "Build and publish gem to RubyGems"
task :publish do
  spec = Gem::Specification.load('ruby_xid.gemspec')
  gem_file = "ruby_xid-#{spec.version}.gem"

  # Clean up old gem files
  sh "rm -f *.gem"

  # Build the gem
  sh "gem build ruby_xid.gemspec"

  # Push to RubyGems
  sh "gem push #{gem_file}"
end
