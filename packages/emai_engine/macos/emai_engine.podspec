#
# macOS: the core is built ahead of time with `scripts/build_core.sh macos`,
# which places libemai.dylib and its runtime dependencies in macos/Libraries.
# The app's "Embed emai core" build phase copies them into the app bundle;
# Dart loads them at runtime, so nothing is linked here.
#
Pod::Spec.new do |s|
  s.name             = 'emai_engine'
  s.version          = '0.1.0'
  s.summary          = 'Easy MAM AI core bindings.'
  s.description      = 'Offline video indexing, search and VLM verification (C++ core).'
  s.homepage         = 'https://github.com/RezaHaidari/easy-mam-ai'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'Easy MAM AI' => 'dev@easymam.dev' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '10.15'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
