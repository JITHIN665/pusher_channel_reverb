Pod::Spec.new do |s|
  s.name             = 'pusher_channel_reverb'
  s.version          = '1.1.0'
  s.summary          = 'Flutter client for Laravel Reverb and Pusher Channels.'
  s.homepage         = 'https://github.com/JITHIN665/pusher_channel_reverb'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = 'JITHINRAJ'
  s.source           = { :path => '.' }
  s.source_files     = 'pusher_channel_reverb/Sources/pusher_channel_reverb/**/*.swift'
  s.dependency 'Flutter'
  s.dependency 'PusherSwift', '~> 10.1.5'
  s.platform = :ios, '13.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
