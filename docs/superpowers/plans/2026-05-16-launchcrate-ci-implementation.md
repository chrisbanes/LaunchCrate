# LaunchCrate CI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Set up GitHub Actions CI and release workflows for LaunchCrate.

**Architecture:** Two isolated workflows — a CI workflow that builds and tests on every PR/push to `main`, and a release workflow that archives and publishes a `.zip` artifact when a `v*.*.*` tag is pushed. Both workflows regenerate the Xcode project from `project.yml` using XcodeGen.

**Tech Stack:** GitHub Actions, XcodeGen, `xcodebuild`, macOS runners

---

### Task 1: Create CI Workflow

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: Create the CI workflow file**

Create `.github/workflows/ci.yml` with the following content:

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  build-and-test:
    name: Build and Test
    runs-on: macos-latest

    steps:
      - name: Check out repository
        uses: actions/checkout@v4

      - name: Install XcodeGen
        run: brew install xcodegen

      - name: Generate Xcode project
        run: xcodegen generate

      - name: Build app
        run: |
          xcodebuild build \
            -project LaunchCrate.xcodeproj \
            -scheme LaunchCrate \
            -destination 'platform=macOS' \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO

      - name: Run unit tests
        run: |
          xcodebuild test \
            -project LaunchCrate.xcodeproj \
            -scheme LaunchCrate \
            -destination 'platform=macOS' \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 2: Verify the file was created correctly**

Run: `cat .github/workflows/ci.yml`
Expected: Output matches the YAML above with correct indentation.

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: add CI workflow for build and test"
```

---

### Task 2: Create Release Workflow

**Files:**
- Create: `.github/workflows/release.yml`

- [ ] **Step 1: Create the release workflow file**

Create `.github/workflows/release.yml` with the following content:

```yaml
name: Release

on:
  push:
    tags:
      - 'v[0-9]+.[0-9]+.[0-9]+'

jobs:
  build-and-release:
    name: Build and Release
    runs-on: macos-latest

    steps:
      - name: Check out repository
        uses: actions/checkout@v4

      - name: Extract version from tag
        id: version
        run: echo "version=${GITHUB_REF_NAME#v}" >> "$GITHUB_OUTPUT"

      - name: Install XcodeGen
        run: brew install xcodegen

      - name: Generate Xcode project
        run: xcodegen generate

      - name: Archive app
        run: |
          xcodebuild archive \
            -project LaunchCrate.xcodeproj \
            -scheme LaunchCrate \
            -destination 'platform=macOS' \
            -archivePath "build/LaunchCrate.xcarchive" \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO

      - name: Export .app bundle
        run: |
          xcodebuild -exportArchive \
            -archivePath "build/LaunchCrate.xcarchive" \
            -exportPath "build/export" \
            -exportOptionsPlist /dev/stdin \
            -allowProvisioningUpdates \
            <<EOF
          <?xml version="1.0" encoding="UTF-8"?>
          <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
          <plist version="1.0">
            <dict>
              <key>method</key>
              <string>developer-id</string>
              <key>signingStyle</key>
              <string>automatic</string>
              <key>teamID</key>
              <string></string>
            </dict>
          </plist>
          EOF

      - name: Package .app into .zip
        run: |
          mkdir -p build/release
          cp -R "build/export/LaunchCrate.app" "build/release/"
          cd build/release
          zip -r "LaunchCrate-${{ steps.version.outputs.version }}.zip" LaunchCrate.app

      - name: Create GitHub release
        uses: softprops/action-gh-release@v1
        with:
          files: build/release/LaunchCrate-*.zip
          generate_release_notes: true
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

- [ ] **Step 2: Verify the file was created correctly**

Run: `cat .github/workflows/release.yml`
Expected: Output matches the YAML above with correct indentation.

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/release.yml
git commit -m "ci: add release workflow for automated GitHub releases"
```

---

### Self-Review

- [ ] **Spec coverage:** Does the plan implement every requirement from the spec?
  - ✅ CI workflow runs on PRs and pushes to `main` — Task 1
  - ✅ CI workflow installs XcodeGen, generates project, builds, and tests — Task 1
  - ✅ Release workflow triggers on `v*.*.*` tags — Task 2
  - ✅ Release workflow installs XcodeGen, generates project, archives, packages `.zip`, and creates GitHub release — Task 2
  - ✅ Both workflows use ad-hoc signing (no code signing identity required) — Tasks 1 and 2
  - ✅ No placeholders or TBDs — none present

- [ ] **Placeholder scan:** Any TBD, TODO, or vague steps? — None found.

- [ ] **Consistency check:** Do file paths, step names, and artifact names match across tasks? — Yes, `LaunchCrate.xcodeproj` and `LaunchCrate` scheme are used consistently.
