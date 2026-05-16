## LaunchCrate CI Design Spec

### Summary

Set up GitHub Actions to build, test, and automatically release LaunchCrate on every PR and version tag.

### Goals

- Run a CI check (build + test) on every PR and push to `main`.
- Automatically create a GitHub release with a downloadable `.zip` artifact when a version tag (`v*.*.*`) is pushed.
- Keep CI fast and focused — no unnecessary complexity.

### Non-Goals

- macOS code signing and notarization are out of scope for this initial CI setup. Releases will be unsigned (ad-hoc signed), and a follow-up issue will track proper signing.
- Homebrew publishing is out of scope for this initial CI setup. It will be tackled in a later iteration.
- Changelog automation is out of scope for v1 — release notes will be written manually.

### Workflow Architecture

Two isolated workflows:

| Workflow | File | Trigger | Purpose |
|----------|------|---------|---------|
| **CI** | `.github/workflows/ci.yml` | PRs to `main`, pushes to `main` | Install XcodeGen, generate project, build app, run unit tests |
| **Release** | `.github/workflows/release.yml` | Push tags matching `v[0-9]+.[0-9]+.[0-9]+` | Install XcodeGen, generate project, archive app, package `.zip`, create GitHub release with artifact |

### CI Workflow Details

**`.github/workflows/ci.yml`**

- **Runner:** `macos-latest`
- **Steps:**
  1. Check out repository
  2. Install XcodeGen via Homebrew (`brew install xcodegen`)
  3. Generate the Xcode project from `project.yml` (`xcodegen generate`)
  4. Build the app using `xcodebuild build` with the generated `LaunchCrate.xcodeproj`
  5. Run unit tests using `xcodebuild test` with the `LaunchCrate` scheme

**Notes:**
- The `.xcodeproj` is gitignored and must be regenerated fresh on every CI run. This validates that `project.yml` is always correct.
- The build uses ad-hoc signing by default (no signing identity required).

### Release Workflow Details

**`.github/workflows/release.yml`**

- **Runner:** `macos-latest`
- **Trigger:** Push tags matching `v[0-9]+.[0-9]+.[0-9]+`
- **Steps:**
  1. Check out repository
  2. Extract version from tag (strip leading `v`)
  3. Install XcodeGen via Homebrew
  4. Generate the Xcode project
  5. Build and archive the app using `xcodebuild archive` into a `.xcarchive`
  6. Export the `.app` bundle from the archive
  7. Package the `.app` into a `.zip` file named `LaunchCrate-<version>.zip`
  8. Create a GitHub release and upload the `.zip` artifact using `softprops/action-gh-release`

**Notes:**
- Releases are unsigned (ad-hoc signed). A follow-up GitHub issue will track adding Developer ID signing and notarization.
- No changelog automation — release notes are written manually when the tag is pushed.

### Follow-Up Items (Tracked as GitHub Issues)

1. **macOS Code Signing & Notarization** — Add Developer ID certificate and notarization credentials to repository secrets, update the release workflow to sign and notarize the `.app` before packaging.
2. **Homebrew Publishing** — Set up a Homebrew tap or submit to `homebrew/cask` so users can install LaunchCrate via `brew install`.

### Files Changed

- `.github/workflows/ci.yml` — new CI workflow
- `.github/workflows/release.yml` — new release workflow
