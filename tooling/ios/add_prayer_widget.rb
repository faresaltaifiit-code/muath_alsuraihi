require 'xcodeproj'
require 'fileutils'

root = File.expand_path('../..', __dir__)
ios = File.join(root, 'ios')
version = File.read(File.join(root, 'pubspec.yaml'), encoding: 'UTF-8')[/^version:\s*(\d+\.\d+\.\d+)/, 1] or abort 'App version missing'
source = File.join(root, 'tooling/ios/PrayerWidget')
destination = File.join(ios, 'PrayerWidget')
FileUtils.mkdir_p(destination)
%w[PrayerWidget.swift StarWidgets.swift Info.plist Widget.entitlements PrivacyInfo.xcprivacy].each { |name| FileUtils.cp(File.join(source, name), destination) }
fonts = %w[Amiri-Bold.ttf Tajawal-Bold.ttf Tajawal-Medium.ttf] # The app's own fonts, also listed in Info.plist
fonts.each { |name| FileUtils.cp(File.join(root, 'assets/fonts', name), destination) }
FileUtils.cp(File.join(source, 'Runner.entitlements'), File.join(ios, 'Runner', 'PrayerWidget.entitlements'))
project = Xcodeproj::Project.open(File.join(ios, 'Runner.xcodeproj'))
runner = project.targets.find { |target| target.name == 'Runner' } or abort 'Runner target missing'
carplay_source = File.join(root, 'tooling/ios/CarPlay')
runner_group = project.main_group.find_subpath('Runner', false) or abort 'Runner group missing'
%w[CarPlayCatalog.swift CarPlaySceneDelegate.swift].each do |name|
  FileUtils.cp(File.join(carplay_source, name), File.join(ios, 'Runner', name))
  reference = runner_group.new_file(name)
  runner.source_build_phase.add_file_reference(reference)
end
FileUtils.cp(File.join(root, 'tooling/ios/MuathSceneDelegate.swift'), File.join(ios, 'Runner', 'MuathSceneDelegate.swift'))
runner.source_build_phase.add_file_reference(runner_group.new_file('MuathSceneDelegate.swift'))
FileUtils.cp(File.join(root, 'tooling/ios/ClipMaker.swift'), File.join(ios, 'Runner', 'ClipMaker.swift'))
runner.source_build_phase.add_file_reference(runner_group.new_file('ClipMaker.swift'))
# Apple requires each bundle to declare the system APIs it uses.
FileUtils.cp(File.join(root, 'tooling/ios/PrivacyInfo.xcprivacy'), File.join(ios, 'Runner', 'PrivacyInfo.xcprivacy'))
runner.resources_build_phase.add_file_reference(runner_group.find_file_by_path('PrivacyInfo.xcprivacy') || runner_group.new_file('PrivacyInfo.xcprivacy'), true)
abort 'PrayerWidget target already exists' if project.targets.any? { |target| target.name == 'PrayerWidget' }
widget = project.new_target(:app_extension, 'PrayerWidget', :ios, '16.0')
group = project.main_group.new_group('PrayerWidget', 'PrayerWidget')
swift = group.new_file('PrayerWidget.swift')
group.new_file('Info.plist')
group.new_file('Widget.entitlements')
widget.source_build_phase.add_file_reference(swift)
widget.source_build_phase.add_file_reference(group.new_file('StarWidgets.swift'))
fonts.each { |name| widget.resources_build_phase.add_file_reference(group.new_file(name)) }
widget.resources_build_phase.add_file_reference(group.new_file('PrivacyInfo.xcprivacy'))
widget.frameworks_build_phase.add_file_reference(project.frameworks_group.new_file('System/Library/Frameworks/WidgetKit.framework', :sdk_root))
widget.frameworks_build_phase.add_file_reference(project.frameworks_group.new_file('System/Library/Frameworks/SwiftUI.framework', :sdk_root))
widget.build_configurations.each do |config|
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.faresaltaifi.muathalsuraihi.PrayerWidget',
    'PRODUCT_NAME' => 'PrayerWidget',
    'INFOPLIST_FILE' => 'PrayerWidget/Info.plist',
    'CODE_SIGN_ENTITLEMENTS' => 'PrayerWidget/Widget.entitlements',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '16.0',
    'TARGETED_DEVICE_FAMILY' => '1',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'SKIP_INSTALL' => 'YES',
    'MARKETING_VERSION' => version,
    'CURRENT_PROJECT_VERSION' => ENV.fetch('GITHUB_RUN_NUMBER', '1'),
    'FLUTTER_BUILD_NAME' => version,
    'FLUTTER_BUILD_NUMBER' => ENV.fetch('GITHUB_RUN_NUMBER', '1')
  )
end
# iPhone only: the iPad can be added after the release, but never taken back.
runner.build_configurations.each do |config|
  config.build_settings['TARGETED_DEVICE_FAMILY'] = '1'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/PrayerWidget.entitlements'
end
runner.add_dependency(widget)
embed = runner.new_copy_files_build_phase('Embed App Extensions')
embed.dst_subfolder_spec = '13'
embed.add_file_reference(widget.product_reference, true)
runner.build_phases.move(embed, runner.build_phases.index { |phase| phase.display_name == 'Thin Binary' } || runner.build_phases.length - 1)
project.save
