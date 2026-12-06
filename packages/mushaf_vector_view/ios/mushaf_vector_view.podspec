Pod::Spec.new do |s|
  s.name = 'mushaf_vector_view'
  s.version = '0.0.1'
  s.summary = 'Native vector view for the local mushaf preview.'
  s.description = 'Displays a local PDF-compatible asset with Core Graphics.'
  s.homepage = 'https://qurancomplex.gov.sa/mushaf-printing'
  s.license = { :type => 'MIT' }
  s.author = { 'Mushaf App' => 'developer@example.invalid' }
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.libraries = 'z'
  s.platform = :ios, '13.0'
  s.swift_version = '5.0'
end
