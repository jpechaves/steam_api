# frozen_string_literal: true

desc "Run the test suite"
task :test do
  ruby "bin/minitest"
end

desc "Run Standard Ruby"
task :lint do
  ruby "bin/lint"
end

task default: %i[test lint]
