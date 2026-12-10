#!/bin/bash
set -euo pipefail
unset SIDECAR_VERSION
cd "$(dirname "$0")/.."
root=$PWD
task_tmp=$(mktemp -d)
trap 'rm -rf "$task_tmp"' EXIT
fail() { echo "$*" >&2; exit 1; }
reject() { if "$@" >"$task_tmp/rejected.log" 2>&1; then fail "Unexpected success: $*"; fi; }
mkdir -p "$task_tmp/source/scripts"
cp scripts/version.sh "$task_tmp/source/scripts/"
cd "$task_tmp/source"
[[ $(./scripts/version.sh) == 0.0.0-dev ]]
[[ $(SIDECAR_VERSION=1.2.3 ./scripts/version.sh) == 1.2.3 ]]
reject env SIDECAR_VERSION=01.2.3 ./scripts/version.sh
reject env SIDECAR_VERSION='1.2.3;echo bad' ./scripts/version.sh
git init -q
git config user.email test@example.invalid
git config user.name Test
git add scripts/version.sh
git commit -qm fixture
git tag v1.2.3
[[ $(./scripts/version.sh) == 1.2.3 ]]
[[ $(SIDECAR_VERSION=1.2.3 ./scripts/version.sh) == 1.2.3 ]]
reject env SIDECAR_VERSION=1.2.4 ./scripts/version.sh
git tag -a -m fixture v1.2.4
[[ $(SIDECAR_VERSION=1.2.3 ./scripts/version.sh) == 1.2.3 ]]
[[ $(SIDECAR_VERSION=1.2.4 ./scripts/version.sh) == 1.2.4 ]]
echo '# dirty' >> scripts/version.sh
[[ $(./scripts/version.sh) == 0.0.0-dev+* ]]
cd "$root"
ln -s "$root/bin/sidecar" "$task_tmp/linked-sidecar"
[[ $("$task_tmp/linked-sidecar" --version) == "sidecar $(./scripts/version.sh)" ]]
"$task_tmp/linked-sidecar" --help >/dev/null
helper="$root/scripts/release.rb"
ruby "$helper" validate-tag v1.2.3
for tag in v1.2 v1.2.3-rc1 v01.2.3 v1.2.3.4 v1.2.3x; do reject ruby "$helper" validate-tag "$tag"; done
sha=$(printf archive | shasum -a 256 | cut -d ' ' -f 1)
ruby "$helper" render v1.2.3 "$sha" "$task_tmp/new.rb"
grep -Fq '@SIDECAR_RUNTIME@' "$task_tmp/new.rb"
if grep -Eq '@VERSION@|@SHA256@' "$task_tmp/new.rb"; then fail 'Unreplaced formula fields'; fi
ruby -c "$task_tmp/new.rb"
[[ $(ruby "$helper" check-update v1.2.3 "$task_tmp/new.rb" "$task_tmp/new.rb") == unchanged ]]
sed 's/v1.2.3.tar.gz/v1.2.2.tar.gz/' "$task_tmp/new.rb" > "$task_tmp/old.rb"
[[ $(ruby "$helper" check-update v1.2.3 "$task_tmp/old.rb" "$task_tmp/new.rb") == update ]]
sed 's/v1.2.3.tar.gz/v1.10.0.tar.gz/' "$task_tmp/new.rb" > "$task_tmp/newer.rb"
[[ $(ruby "$helper" check-update v1.2.3 "$task_tmp/newer.rb" "$task_tmp/new.rb") == newer ]]
sed 's/desc /desc "Changed" #/' "$task_tmp/new.rb" > "$task_tmp/conflict.rb"
reject ruby "$helper" check-update v1.2.3 "$task_tmp/conflict.rb" "$task_tmp/new.rb"
reject ruby "$helper" render v1.2.3 invalid "$task_tmp/bad.rb"
# Only the highest published stable semantic version may acquire Latest.
cat > "$task_tmp/releases.json" <<'JSON'
[[{"tag_name":"v1.2.3","draft":false,"prerelease":false},{"tag_name":"v1.9.9","draft":false,"prerelease":false}],
 [{"tag_name":"v1.10.0","draft":false,"prerelease":false},{"tag_name":"v9.0.0","draft":true,"prerelease":false},{"tag_name":"v8.0.0","draft":false,"prerelease":true},{"tag_name":"nightly","draft":false,"prerelease":false}]]
JSON
[[ $(ruby "$helper" check-latest v1.10.0 "$task_tmp/releases.json") == latest ]] || fail 'Highest stable release was not selected'
[[ $(ruby "$helper" check-latest v1.9.9 "$task_tmp/releases.json") == newer ]] || fail 'Numeric ordering allowed a Latest downgrade'
[[ $(ruby "$helper" check-latest v1.2.3 "$task_tmp/releases.json") == newer ]] || fail 'Old rerun allowed a Latest downgrade'
reject ruby "$helper" check-latest v9.0.0 "$task_tmp/releases.json"
reject ruby "$helper" check-latest v8.0.0 "$task_tmp/releases.json"
reject ruby "$helper" check-latest v2.0.0 "$task_tmp/releases.json"
printf '{bad json' > "$task_tmp/bad-releases.json"
reject ruby "$helper" check-latest v1.2.3 "$task_tmp/bad-releases.json"
echo 'Release/version tests passed'

# Exercise the actual workflow shell blocks without contacting GitHub or Homebrew.
workflow="$root/.github/workflows/release.yml"
ruby -ryaml -rtmpdir -e '
  workflow = YAML.load_file(ARGV[0])
  trigger = workflow["on"] || workflow[true] # Psych uses YAML 1.1 booleans.
  abort "Release must only run for tag pushes" unless trigger.keys == ["push"] && trigger.fetch("push").keys == ["tags"]
  abort "Unexpected tag filter" unless trigger.fetch("push").fetch("tags") == ["v[0-9]+.[0-9]+.[0-9]+"]
  publish = workflow.fetch("jobs").fetch("publish")
  abort "Publishing must depend on verification" unless publish.fetch("needs") == "verify"
  steps = publish.fetch("steps")
  install = steps.index { |s| s["name"] == "Install and test candidate from the real tag archive" }
  push = steps.index { |s| s["name"] == "Commit and push verified formula" }
  abort "Push precedes installation" unless install && push && install < push
  latest = steps.index { |s| s["name"] == "Update Latest release without downgrading" }
  abort "Latest update must follow verified tap publishing" unless latest && latest > push
  [install, push].each do |i|
    abort "Missing update gate" unless steps[i].fetch("if") == "steps.policy.outputs.state == '\''update'\''"
  end
  Dir.mktmpdir do |dir|
    workflow.fetch("jobs").each_value do |job|
      job.fetch("steps").each do |step|
        next unless step["run"]
        path = File.join(dir, "step.sh")
        File.write(path, step["run"])
        abort "Invalid workflow shell: #{step["name"]}" unless system("bash", "-n", path)
      end
    end
  end
  File.write(ARGV[1], steps.find { |s| s["name"] == "Create GitHub Release once" }.fetch("run"))
  File.write(ARGV[2], steps[push].fetch("run"))
  File.write(ARGV[3], steps[latest].fetch("run"))
' "$workflow" "$task_tmp/create-release.sh" "$task_tmp/push-tap.sh" "$task_tmp/update-latest.sh"
mkdir -p "$task_tmp/mock-bin"
cat > "$task_tmp/mock-bin/gh" <<'MOCK'
#!/bin/bash
if [[ $1 == api ]]; then
    [[ ${API_FAIL:-0} == 0 ]] || exit 42
    if [[ -n ${LATEST_RELEASES_JSON:-} ]]; then
        [[ " $* " == *" --paginate "* && " $* " == *" --slurp "* ]] || exit 99
        [[ ${!#} == "repos/$GITHUB_REPOSITORY/releases" ]] || exit 99
        cat "$LATEST_RELEASES_JSON"
    else
        printf '%s' "${EXISTING_RELEASE:-}"
    fi
elif [[ $1 == release && ( $2 == create || $2 == edit ) ]]; then
    printf '%s\n' "$*" >> "$GH_CALLS"
else
    exit 99
fi
MOCK
chmod +x "$task_tmp/mock-bin/gh"
export GH_CALLS="$task_tmp/gh-calls" GITHUB_REPOSITORY=example/source RELEASE_TAG=v1.2.3
PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/create-release.sh"
grep -Eq -- '--verify-tag.*--generate-notes.*--latest=false' "$GH_CALLS"
rm "$GH_CALLS"
EXISTING_RELEASE=$'false\tfalse' PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/create-release.sh"
[[ ! -e "$GH_CALLS" ]]
reject env API_FAIL=1 PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/create-release.sh"
reject env EXISTING_RELEASE=$'true\tfalse' PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/create-release.sh"
[[ ! -e "$GH_CALLS" ]]

# Exercise the real final step: newest stable release only; API failures cannot edit.
mkdir -p "$task_tmp/latest/scripts" "$task_tmp/latest/.build/release"
cp "$helper" "$task_tmp/latest/scripts/release.rb"
cd "$task_tmp/latest"
export LATEST_RELEASES_JSON="$task_tmp/releases.json"
RELEASE_TAG=v1.10.0 PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/update-latest.sh"
grep -q '^release edit v1.10.0 --repo example/source --latest$' "$GH_CALLS"
rm "$GH_CALLS"
RELEASE_TAG=v1.2.3 PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/update-latest.sh"
[[ ! -e "$GH_CALLS" ]] || fail 'Old rerun changed Latest'
reject env API_FAIL=1 RELEASE_TAG=v1.10.0 PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/update-latest.sh"
reject env RELEASE_TAG=v2.0.0 PATH="$task_tmp/mock-bin:$PATH" bash "$task_tmp/update-latest.sh"
[[ ! -e "$GH_CALLS" ]] || fail 'Failed Latest check still edited release'
unset LATEST_RELEASES_JSON
cd "$root"

# A local bare remote proves normal push, no duplicate commit and racing edits.
mkdir -p "$task_tmp/publish/.build/release" "$task_tmp/seed/Formula"
git init --bare -q "$task_tmp/remote.git"
git init -q -b main "$task_tmp/seed"
git -C "$task_tmp/seed" config user.email test@example.invalid
git -C "$task_tmp/seed" config user.name Test
cp "$task_tmp/old.rb" "$task_tmp/seed/Formula/sidecar.rb"
git -C "$task_tmp/seed" add Formula/sidecar.rb
git -C "$task_tmp/seed" commit -qm fixture
git -C "$task_tmp/seed" remote add origin "$task_tmp/remote.git"
git -C "$task_tmp/seed" push -q origin main
git clone -q --branch main "$task_tmp/remote.git" "$task_tmp/publish/.build/tap"
cp "$task_tmp/new.rb" "$task_tmp/publish/.build/release/sidecar.rb"
cd "$task_tmp/publish"
SIDECAR_VERSION=1.2.3 bash "$task_tmp/push-tap.sh"
pushed=$(git -C .build/tap rev-parse HEAD)
SIDECAR_VERSION=1.2.3 bash "$task_tmp/push-tap.sh"
[[ $(git -C .build/tap rev-parse HEAD) == "$pushed" ]]
[[ $(git --git-dir="$task_tmp/remote.git" show main:Formula/sidecar.rb) == $(cat "$task_tmp/new.rb") ]]
git -C "$task_tmp/seed" pull -q --ff-only origin main
echo unrelated > "$task_tmp/seed/README.md"
git -C "$task_tmp/seed" add README.md
git -C "$task_tmp/seed" commit -qm 'concurrent edit'
git -C "$task_tmp/seed" push -q origin main
raced=$(git --git-dir="$task_tmp/remote.git" rev-parse main)
reject env SIDECAR_VERSION=1.2.3 bash "$task_tmp/push-tap.sh"
[[ $(git --git-dir="$task_tmp/remote.git" rev-parse main) == "$raced" ]]
echo 'Workflow shell and local tap push tests passed'
