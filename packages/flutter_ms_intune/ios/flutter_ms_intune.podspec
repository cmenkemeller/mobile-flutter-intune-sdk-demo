#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'flutter_ms_intune'
  s.version          = '0.0.1'
  s.summary          = 'Flutter plugin for Microsoft Intune MAM SDK'
  s.description      = 'Platform channel bridge between Flutter and the native Microsoft Intune MAM SDK (MSAL + MAM enrollment).'
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.platform         = :ios, '17.0'

  s.dependency 'Flutter'
  s.dependency 'MSAL', '~> 1.3'
  s.dependency 'IntuneMAMSwift', '~> 20.9'

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
