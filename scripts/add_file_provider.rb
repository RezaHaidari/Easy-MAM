# Adds the Easy MAM Cloud File Provider extension (Finder / Files app) to the macOS or iOS
# Xcode project, embeds it in the app, and signs both with the team (automatic signing).
# Run with CocoaPods' Ruby: scripts/add_file_provider.sh macos|ios
require 'xcodeproj'

platform = ARGV[0] or abort 'usage: add_file_provider.rb macos|ios'
team = ENV.fetch('EM_TEAM', 'W8628V4446')
root = File.expand_path('../app', __dir__)
project_path = File.join(root, platform, 'Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)
osx = platform == 'macos'
name = 'CloudFileProvider'
group_id = osx ? '$(TeamIdentifierPrefix)dev.easymam.easyMam' : 'group.dev.easymam.easyMam'

runner = project.targets.find { |t| t.name == 'Runner' } or abort 'no Runner target'
ext = project.targets.find { |t| t.name == name }
unless ext
  ext = project.new_target(:app_extension, name, osx ? :osx : :ios, osx ? '14.0' : '26.0', nil, :swift)
end

# Sources: one shared copy for both platforms (app/native/CloudFileProvider).
shared = project.main_group.find_subpath('CloudFileProviderShared', true)
shared.set_source_tree('<group>')
shared.set_path('../native/CloudFileProvider')
Dir[File.join(root, 'native', name, '*.swift')].sort.each do |file|
  base = File.basename(file)
  ref = shared.files.find { |f| f.path == base } || shared.new_reference(base)
  ext.source_build_phase.add_file_reference(ref, true) unless ext.source_build_phase.files_references.include?(ref)
end
# The platform's Info.plist and entitlements (not compiled; shown in the project).
local = project.main_group.find_subpath(name, true)
local.set_source_tree('<group>')
local.set_path(name)
%w[Info.plist CloudFileProvider.entitlements].each do |f|
  local.files.find { |r| r.path == f } || local.new_reference(f)
end
ext.frameworks_build_phase.add_file_reference(project.frameworks_group.new_file('System/Library/Frameworks/FileProvider.framework', :sdk_root)) unless ext.frameworks_build_phase.files_references.any? { |r| r.path&.include?('FileProvider.framework') }

ext.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_NAME'] = name
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "dev.easymam.easyMam.#{name}"
  s['INFOPLIST_FILE'] = "#{name}/Info.plist"
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = "#{name}/#{name}.entitlements"
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['CODE_SIGN_IDENTITY'] = 'Apple Development'
  s['DEVELOPMENT_TEAM'] = team
  s['EM_APP_GROUP'] = group_id
  s['SWIFT_VERSION'] = '5.0'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['SKIP_INSTALL'] = 'YES'
  # Not Flutter's or CocoaPods' (inherited from the project-wide xcconfig): the extension
  # links only the system's frameworks.
  s['OTHER_LDFLAGS'] = ''
  s['FRAMEWORK_SEARCH_PATHS'] = ''
  s['LIBRARY_SEARCH_PATHS'] = ''
  s['HEADER_SEARCH_PATHS'] = ''
  s['OTHER_SWIFT_FLAGS'] = ''
  s['ENABLE_HARDENED_RUNTIME'] = 'YES' if osx
  s['TARGETED_DEVICE_FAMILY'] = '1,2' unless osx
  s['LD_RUNPATH_SEARCH_PATHS'] = osx ? ['$(inherited)', '@executable_path/../Frameworks', '@executable_path/../../../../Frameworks'] : ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
end

runner.build_configurations.each do |config|
  s = config.build_settings
  s['DEVELOPMENT_TEAM'] = team
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['CODE_SIGN_IDENTITY'] = 'Apple Development'
  s.delete('PROVISIONING_PROFILE_SPECIFIER')
  s['EM_APP_GROUP'] = group_id
  if !osx && !s['CODE_SIGN_ENTITLEMENTS']
    s['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
  end
end
# Project-level "-" (sign for this Mac only) would override nothing at target level, but
# keep the two consistent.
project.build_configurations.each { |c| c.build_settings.delete('CODE_SIGN_IDENTITY') if c.build_settings['CODE_SIGN_IDENTITY'] == '-' }

# The app's side (the domain, the shared session): Runner/CloudFolder.swift.
runner_group = project.main_group.children.find { |g| g.display_name == 'Runner' }
folder_ref = runner_group.files.find { |f| f.path == 'CloudFolder.swift' } || runner_group.new_reference('CloudFolder.swift')
runner.source_build_phase.add_file_reference(folder_ref, true) unless runner.source_build_phase.files_references.include?(folder_ref)

# macOS: Finder names the app (and its location under Locations) by its localized display
# name, "Easy MAM" (Runner/en.lproj/InfoPlist.strings; LSHasLocalizedDisplayName in Info.plist).
if osx
  strings = runner_group.children.find { |c| c.display_name == 'InfoPlist.strings' }
  unless strings
    strings = runner_group.new_variant_group('InfoPlist.strings')
    strings.new_reference('en.lproj/InfoPlist.strings').name = 'en'
  end
  runner.resources_build_phase.add_file_reference(strings, true) unless runner.resources_build_phase.files_references.include?(strings)
end

runner.add_dependency(ext) unless runner.dependencies.any? { |d| d.target == ext }
embed = runner.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' }
unless embed
  embed = runner.new_copy_files_build_phase('Embed Foundation Extensions')
  embed.dst_subfolder_spec = '13' # PlugIns
end
unless embed.files_references.include?(ext.product_reference)
  bf = embed.add_file_reference(ext.product_reference, true)
  bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end
# The extension is embedded before the app is signed (and before Flutter's own phases).
runner.build_phases.move(embed, runner.build_phases.index(runner.frameworks_build_phase) + 1)

attrs = project.root_object.attributes['TargetAttributes'] ||= {}
[runner, ext].each { |t| (attrs[t.uuid] ||= {})['DevelopmentTeam'] = team; attrs[t.uuid]['ProvisioningStyle'] = 'Automatic' }

project.save
puts "#{name} added to #{platform}"
