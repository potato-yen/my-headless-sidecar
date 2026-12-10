# Releasing sidecar

The public package is `potato-yen/tap/sidecar`, maintained in
[`potato-yen/homebrew-tap`](https://github.com/potato-yen/homebrew-tap).
It compiles source locally; no bottles are currently published.

## One-time GitHub setup

1. Enable GitHub Actions in `potato-yen/my-headless-sidecar`. The workflow uses
   `contents: read` for verification and `contents: write` only for the publishing
   job, to create the GitHub Release using the built-in `GITHUB_TOKEN`.
2. In GitHub **Settings → Developer settings → Personal access tokens →
   Fine-grained tokens → Generate new token**, create a token with:
   - Resource owner: `potato-yen`.
   - Repository access: **Only select repositories → homebrew-tap**.
   - Repository permissions: **Contents: Read and write**. Metadata read access
     is included automatically. No Actions, Workflows or Administration write
     permission is needed. Set an expiration and arrange renewal.
3. In **my-headless-sidecar → Settings → Secrets and variables → Actions →
   New repository secret**, save it as **`HOMEBREW_TAP_TOKEN`**. Do not put it in
   repository files, command arguments, remote URLs or logs.
4. Ensure the token owner can push to the tap's `main` branch. If branch rules
   require pull requests or block this actor, a maintainer must resolve that
   policy before enabling direct automated updates. The workflow does not bypass
   protections or force-push. Approve organization token access if required.
5. Protect release tags against deletion or movement, and limit who can create
   them. A release tag runs code with publishing access; tag only reviewed source.

GitHub documents [fine-grained token setup](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)
and [Contents permissions](https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens).
The PAT is exposed only to the final tap push step; it is read through an
in-memory Git credential helper and is never persisted by checkout.

## Publish a version

Commit and push the reviewed source, including `.github/workflows/release.yml`,
before tagging it. Choose an unused stable version with no leading zeroes:

```sh
git tag v0.1.1
git push origin v0.1.1
```

Do not edit version strings in the CLI or tests. The tag is the release version.
`release.yml` runs only for version-tag pushes; normal commits and `main` pushes
never publish. A strict validator rejects malformed versions before publishing.
Do not move, overwrite or reuse a published tag.

The macOS workflow:

1. Checks out the tag, validates its version and commit, runs `tests/release.sh`,
   `tests/run.sh`, `scripts/build.sh`, `tests/cli.sh`, `tests/install.sh`, shell
   syntax checks and `git diff --check`. Tests use isolated HOME directories and
   mocked `launchctl`; they do not start a real user service.
2. Creates a GitHub Release with generated release notes, or preserves the
   existing published release on rerun. Draft/prerelease conflicts fail for
   manual inspection. Releases are initially created with `--latest=false`.
   After publishing succeeds, the workflow marks the highest published stable
   `vX.Y.Z` version as Latest. Older reruns cannot move the badge backwards.
3. Downloads the tag archive and calculates SHA-256. Renders
   `packaging/sidecar.rb.in`, replacing only `@VERSION@` and `@SHA256@`.
   `@SIDECAR_RUNTIME@` remains for Homebrew to replace with `opt_libexec` at install.
4. Reads the tap's current `main`. A newer version is left alone; an identical
   same-version formula is a no-op. Different content for the same version fails
   rather than discarding a manual change or revision.
5. For an update, installs the candidate formula from its real tag archive on a
   macOS runner, runs `brew test`, checks CLI help/version and the stable runtime
   path, then commits and pushes only `Formula/sidecar.rb` to the tap.

All release runs share one concurrency group. Numeric version comparison prevents
out-of-order runs from downgrading the tap. If the tap changes during installation,
the run fails; the push is also a normal fast-forward push, never a force push.
No tap update occurs after a test or validation failure. The release may already
exist if a later archive download, installation or push fails.

## Version resolution and local checks

`scripts/version.sh` is the shared version resolver. A checkout at a clean exact
release tag uses that version. Other checkouts use `0.0.0-dev+<commit>`; archives
without Git metadata use `0.0.0-dev`. `scripts/build.sh` stamps the result into the
packaged CLI, which needs neither Git nor the build environment at runtime.

Homebrew archives have no `.git` directory. The formula sets `SIDECAR_VERSION`
from its own `version` before building. Explicit build versions must be valid
`X.Y.Z` and must agree with an exact checkout tag when present. This keeps the
CLI, release tag and formula aligned without changing the tag's source files.

Run local verification before pushing:

```sh
./tests/release.sh
./tests/run.sh
./scripts/build.sh
./tests/cli.sh
./tests/install.sh
for script in bin/sidecar install.sh uninstall.sh sidecar.sh scripts/*.sh tests/*.sh; do
  bash -n "$script"
done
ruby -c scripts/release.rb
git diff --check
.build/package/bin/sidecar --version
```

Use `.build/package/bin/sidecar` for source development. Original
`install.sh`/`sidecar.sh`/`uninstall.sh` entry points remain for compatibility.

## Failed runs and reruns

Open the tag's **Actions → Release** run, inspect the failed step, fix credentials,
permissions or transient network issues, then select **Re-run failed jobs** (or
**Re-run all jobs**). If a queued run was cancelled when several tags were
pushed close together, rerun the cancelled version if it still needs a release.
No new tag is needed for an operational retry. Renew an
expired PAT by replacing the secret. GitHub API failures fail the run instead of
being treated as a missing release.

An existing published release is reused without rewriting notes/assets. An
identical tap formula produces no new commit; a newer formula is preserved. A
same-version content conflict requires a maintainer to inspect the diff. Do not
silently replace its checksum or reset a Homebrew `revision`. If the tap changed
during validation, rerun so its current state is checked again.

If source code or workflow code is broken, commit the correction and publish a
**new** version tag. Rerunning a tag runs its original workflow and source; it
cannot pick up fixes from `main`. Never retag to repair a failed release.

After a successful run, check the GitHub Release and the tap commit, then:

```sh
brew update
brew info potato-yen/tap/sidecar
brew upgrade sidecar
brew test potato-yen/tap/sidecar
sidecar --version
sidecar restart
```

Confirm `brew info` and `sidecar --version` show the intended version. Settings
are retained across upgrades. `sidecar restart` loads the new runtime; the
workflow does not restart users' services.

## Manual fallback

Use this when Actions is unavailable, keeping the same immutable-tag policy:

1. Run all local checks above. Commit and push source, then create and push a new
   `vX.Y.Z` tag. If Actions is enabled this also triggers automation; coordinate
   with or disable the workflow before doing a competing manual tap update.
2. Create the release with `gh release create vX.Y.Z --verify-tag --generate-notes --latest=false`
   if it does not already exist. Inspect errors rather than recreating it blindly.
3. Download and render the formula using the same helper:

   ```sh
   tag=vX.Y.Z # replace with the actual immutable tag
   mkdir -p .build/release
   curl --fail --location --retry 3 \
     "https://github.com/potato-yen/my-headless-sidecar/archive/refs/tags/$tag.tar.gz" \
     --output .build/release/source.tar.gz
   sha=$(shasum -a 256 .build/release/source.tar.gz | cut -d ' ' -f 1)
   ruby scripts/release.rb render "$tag" "$sha" .build/release/sidecar.rb
   ```

4. Find or clone the tap; confirm its remote is
   `https://github.com/potato-yen/homebrew-tap.git` and its branch is current `main`.
   Run `ruby scripts/release.rb check-update "$tag" /path/to/tap/Formula/sidecar.rb
   .build/release/sidecar.rb` from the source checkout (as one command). Proceed
   only for `update`. Copy the rendered formula into the tap; retain the runtime
   placeholder. Never downgrade an existing version.
5. Test the candidate with `brew install --build-from-source potato-yen/tap/sidecar`
   (or `brew reinstall` if installed), `brew test potato-yen/tap/sidecar`,
   `sidecar --help` and `sidecar --version`. Inspect the stable `opt` runtime path.
   On a development machine these commands change the installed package; use a
   disposable macOS runner/account when appropriate. Test setup cancellation and
   real service start/restart only with the machine owner's authorization; confirm
   settings are retained. Review the staged formula, then commit and push the tap
   only after verification. Formula-only installation changes at the same upstream
   version require a Homebrew `revision` and manual review.

After successful manual publishing, mark the release with `gh release edit vX.Y.Z --latest`
only if it is the highest published stable version.

Package removal remains `sidecar uninstall` followed by `brew uninstall sidecar`;
user configuration is retained unless `sidecar uninstall --purge` is used.

## Verification limits

CI validates packaging, installation and service command behavior with mocks. It
does not exercise private Sidecar APIs against a physical iPad, login auto-connect
or monitor removal. The owner previously confirmed those behaviors with the
MacBook lid open. Fresh-account setup and Intel hardware remain unverified.
