Pod::Spec.new do |s|
  s.name             = 'nitro_camera_dn_ui'
  s.version          = '0.0.5'
  s.summary          = 'DartNative preview hosting for nitro_camera.'
  s.homepage         = 'https://github.com/Shreemanarjun/nitro_camera'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Shreemanarjun' => 'Shreemanarjunsahu@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.swift'
  s.platform         = :ios, '15.0'
  s.frameworks       = 'AVFoundation', 'CoreMedia', 'CoreVideo', 'QuartzCore'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
  }
  s.swift_version    = '5.9'
end
