#
# iOS: the core is built ahead of time with `scripts/build_ios.sh`, which places
# emai.xcframework (device + simulator) in ios/Frameworks. CocoaPods embeds it in the
# app; Dart opens emai.framework/emai at runtime. FFmpeg, ONNX Runtime, llama.cpp and
# whisper.cpp are linked into it statically, so only their system dependencies remain.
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
  s.dependency 'Flutter'
  s.platform = :ios, '26.0'
  s.vendored_frameworks = 'Frameworks/emai.xcframework'
  s.frameworks = 'Metal', 'MetalKit', 'Accelerate', 'CoreML', 'VideoToolbox', 'AudioToolbox',
                 'CoreMedia', 'CoreVideo', 'Security', 'UIKit', 'Network'
  s.libraries = 'c++', 'z', 'bz2', 'iconv', 'sqlite3' # sqlite3: the app's library database (Dart FFI)
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
