Pod::Spec.new do |s|
  s.name             = 'echo_inspector_native'
  s.version          = '0.2.0'
  s.summary          = 'Optional URLSession traffic metadata capture for ECHO.'
  s.homepage         = 'https://pub.dev/packages/echo_network_inspector'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'ECHO contributors' => 'https://github.com/Anurag-Dubey12' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
end
