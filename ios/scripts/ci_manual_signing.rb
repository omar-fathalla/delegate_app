#!/usr/bin/env ruby
# frozen_string_literal: true

# TAS-675: CI-only manual signing for the App Store build.
#
# Since Flutter 3.50.1 the plugins build through Swift Package Manager.
# Signing settings passed on the xcodebuild command line apply to every
# target, so the Swift package targets got the app profile and failed with
# "conflicting provisioning settings". Instead, this script sets manual
# signing on the Runner target, in one build configuration only, in the CI
# checkout. The committed project keeps automatic signing for local builds.
#
# Usage (from the repo root, CI only, never commit the result):
#   ruby ios/scripts/ci_manual_signing.rb [configuration] [profile name]
# Defaults: Release-prod, Tashil_Delegates.
require 'xcodeproj'

config_name = ARGV[0] || 'Release-prod'
profile = ARGV[1] || 'Tashil_Delegates'
team = 'TX5G7GZL6T'
project_path = File.expand_path('../Runner.xcodeproj', __dir__)

project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |t| t.name == 'Runner' }
abort 'ci_manual_signing: no Runner target' unless target

config = target.build_configurations.find { |c| c.name == config_name }
abort "ci_manual_signing: Runner has no #{config_name} configuration" unless config

settings = config.build_settings
settings['CODE_SIGN_STYLE'] = 'Manual'
settings['DEVELOPMENT_TEAM'] = team
settings['CODE_SIGN_IDENTITY'] = 'Apple Distribution'
settings['CODE_SIGN_IDENTITY[sdk=iphoneos*]'] = 'Apple Distribution'
settings['PROVISIONING_PROFILE_SPECIFIER'] = profile
settings.delete('PROVISIONING_PROFILE')
project.save

puts "ci_manual_signing: Runner/#{config_name} -> Manual, Apple Distribution, #{profile}"
