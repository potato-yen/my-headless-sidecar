#!/usr/bin/env ruby
# Release policy only; no network calls or credentials.
require 'json'
TAG = /\Av(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z/

def version(tag)
  abort "Invalid release tag: #{tag.inspect}; expected vX.Y.Z (no leading zeroes)" unless TAG.match(tag)
  tag.delete_prefix('v')
end

def formula_version(contents)
  tag = contents[/^  url "https:\/\/github\.com\/potato-yen\/my-headless-sidecar\/archive\/refs\/tags\/(v[^"]+)\.tar\.gz"$/, 1]
  abort 'Cannot identify the current formula version; inspect it manually.' unless tag
  version(tag).split('.').map(&:to_i)
end

case ARGV.shift
when 'validate-tag'
  abort 'Usage: release.rb validate-tag TAG' unless ARGV.length == 1
  puts version(ARGV[0])
when 'render'
  abort 'Usage: release.rb render TAG SHA256 OUTPUT' unless ARGV.length == 3
  tag, sha, output = ARGV
  release_version = version(tag)
  abort 'Invalid SHA-256' unless /\A[0-9a-f]{64}\z/.match(sha)
  template = File.read(File.expand_path('../packaging/sidecar.rb.in', __dir__))
  rendered = template.gsub('@VERSION@', release_version).gsub('@SHA256@', sha)
  abort 'Runtime placeholder missing' unless rendered.include?('@SIDECAR_RUNTIME@')
  File.write(output, rendered)
when 'check-latest'
  abort 'Usage: release.rb check-latest TAG RELEASES_JSON' unless ARGV.length == 2
  tag, path = ARGV
  version(tag)
  releases = JSON.parse(File.read(path))
  abort 'Invalid release list' unless releases.is_a?(Array)
  releases = releases.flatten(1) # gh api --paginate --slurp returns one array per page.
  abort 'Invalid release metadata' unless releases.all? do |release|
    release.is_a?(Hash) && release['tag_name'].is_a?(String) &&
      [true, false].include?(release['draft']) && [true, false].include?(release['prerelease'])
  end
  stable = releases.select { |release| !release['draft'] && !release['prerelease'] && TAG.match?(release['tag_name']) }
  abort 'Candidate is not a published stable release' unless stable.any? { |release| release['tag_name'] == tag }
  highest = stable.max_by { |release| version(release['tag_name']).split('.').map(&:to_i) }
  puts highest['tag_name'] == tag ? 'latest' : 'newer'
when 'check-update'
  abort 'Usage: release.rb check-update TAG CURRENT CANDIDATE' unless ARGV.length == 3
  tag, current_path, candidate_path = ARGV
  target = version(tag).split('.').map(&:to_i)
  current, candidate = [current_path, candidate_path].map { |path| File.read(path) }
  abort 'Candidate version mismatch' unless formula_version(candidate) == target
  comparison = formula_version(current) <=> target
  if comparison.positive?
    puts 'newer'
  elsif comparison.zero?
    abort 'Same version has different formula content; refusing to overwrite it.' unless current == candidate
    puts 'unchanged'
  else
    puts 'update'
  end
else
  abort 'Expected validate-tag, render, check-update or check-latest'
end
