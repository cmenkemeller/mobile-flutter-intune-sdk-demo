Pod::Spec.new do |s|
  s.name             = 'flutter_intune_mam'
  s.version          = '1.0.0'
  s.summary          = 'Flutter plugin for Microsoft Intune MAM SDK'
  s.description      = 'Platform channel bridge between Flutter and the native Microsoft Intune MAM SDK (MSAL + MAM enrollment).'
  s.homepage         = 'https://github.com/placeholder'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Author' => 'author@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.ios.deployment_target = '17.0'

  s.dependency 'Flutter'
  s.dependency 'MSAL', '~> 1.3'
  s.dependency 'IntuneMAMSwift', '~> 20.9'
end
