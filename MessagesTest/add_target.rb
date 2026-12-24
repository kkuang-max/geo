# Adds the test to a throwaway copy of the project, so the one people open in Xcode stays simple.
require 'xcodeproj'
p = Xcodeproj::Project.open('Geodrop.xcodeproj')
app = p.targets.find { |t| t.name == 'Geodrop' }
test = p.new_target(:ui_test_bundle, 'MessagesTest', :ios, '16.0', nil, :swift)
test.frameworks_build_phase.files.to_a.each(&:remove_from_project)
test.add_file_references([p.main_group.new_file('MessagesTest/MessagesTest.swift')])
test.add_dependency(app)
test.build_configurations.each do |c|
  c.build_settings.merge!('TEST_TARGET_NAME' => 'Geodrop', 'GENERATE_INFOPLIST_FILE' => 'YES', 'SWIFT_VERSION' => '5.0',
                          'PRODUCT_BUNDLE_IDENTIFIER' => 'com.kkuangmax.geodrop.uitest', 'PRODUCT_NAME' => '$(TARGET_NAME)')
end
p.build_configurations.each { |c| c.build_settings['ENABLE_DEBUG_DYLIB'] = 'NO' } if ENV['NO_DEBUG_DYLIB']
p.save
s = Xcodeproj::XCScheme.new
s.add_build_target(app)
s.add_test_target(test)
s.set_launch_target(app)
s.save_as(p.path, 'MessagesTest', true)
