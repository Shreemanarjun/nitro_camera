Pod::Spec.new do |s|
  s.name             = 'nitro_camera_flutter_ui'
  s.version          = '0.0.6'
  s.summary          = 'Flutter preview textures for nitro_camera.'
  s.homepage         = 'https://github.com/Shreemanarjun/nitro_camera'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Shreemanarjun' => 'Shreemanarjunsahu@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'nitro_camera_flutter_ui/Sources/nitro_camera_flutter_ui/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version    = '5.9'
end
