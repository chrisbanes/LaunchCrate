## LaunchCrate Design Spec

### Summary

LaunchCrate is a Mac-native SwiftUI application for browsing, controlling, creating, editing, and diagnosing `launchd` services. The v1 product is designed to serve three overlapping audiences at once: personal use on the developer's own machine, less technical Mac users who need a safer GUI, and developers who want direct visibility into LaunchAgents and LaunchDaemons.

The product should optimize for a balanced experience rather than a single audience extreme. The default experience should stay approachable, while progressively revealing the raw service details, plist structure, and system output that advanced users expect.

### Goals

- Provide a trustworthy GUI for understanding what `launchd` services exist on a Mac and what state they are in.
- Support the core control actions users expect: enable, disable, start, stop, and restart.
- Let users create new LaunchAgents from the GUI.
- Let users edit existing plist definitions without becoming a lossy form-only editor.
- Help users diagnose why a service is not running without immediately forcing them into Terminal.

### Non-Goals

- Import and export workflows for plist files are out of scope for v1.
- Full observability, log aggregation, or historical analytics are out of scope for v1.
- Background sync, cloud features, or remote machine management are out of scope for v1.
- A fragile privileged-write workaround is out of scope for v1. Privileged mutation must be implemented honestly or not exposed.

### Product Shape

LaunchCrate v1 should use a layered manager shape.

- The primary surface is a browsable list of services.
- The secondary surface is a selected-service inspector that combines status, plist details, editing, and diagnostics.
- Advanced information should be present but not forced into the user's first path through the app.

This structure supports the balanced UX target: approachable enough for less technical users, while still being useful for developers who need direct control and visibility.

### Supported Service Scopes

The app should model and label these scopes explicitly:

- `~/Library/LaunchAgents`
- `/Library/LaunchAgents`
- `/Library/LaunchDaemons`

The UI should allow viewing all three scopes in one app while clearly distinguishing them through labels, filters, and per-item scope indicators.

Privileged scopes must not be presented as equivalent to user scopes. The app should make it obvious when an action requires elevated access or is unavailable because the required authorization path has not been implemented.

### User Experience Principles

- Optimize for a balanced interface that serves both approachable and power-user workflows.
- Keep routine control actions fast.
- Validate edits and warn on risky operations without turning every interaction into a confirmation maze.
- Surface the likely problem first, with raw details available nearby for advanced users.
- Preserve user trust by never silently overwriting or auto-fixing service configuration.

### Primary Workflows

#### 1. Browse and Inspect Services

Users can browse services across the supported scopes, search and filter the list, and inspect the currently selected service in detail.

The selected-service experience should show:

- scope
- label
- loaded and enabled state
- health or warning badge
- file location
- key plist fields
- recent diagnostic information and raw system details when relevant

#### 2. Control Service State

Users can perform these control actions from the GUI:

- enable
- disable
- start
- stop
- restart

Routine actions should be fast. Riskier actions should show a warning when appropriate, especially when they affect privileged scopes or could leave a service unavailable.

#### 3. Create New LaunchAgents

V1 should support creating new LaunchAgents from the GUI.

The creation experience should start with user-level LaunchAgents and use a guided editor for the most common fields. Creation of privileged services can be considered later, after the authorization flow is reliable.

#### 4. Edit Existing Plists

The editing model must have two layers:

- a guided editor for common fields
- a raw plist view for advanced inspection and edge cases

The guided editor should support these fields first:

- label
- program or executable path
- program arguments
- run at load
- keep alive
- working directory
- environment variables
- standard out log path
- standard error log path
- start interval or basic schedule fields

The app must preserve unknown keys instead of dropping them when saving. This is a hard requirement, because many real-world plists include keys outside a simplified GUI schema.

After save, the app should write the changes back to the plist file and then reconcile service state so the user can see the operational effect.

#### 5. Diagnose Failures

Diagnostics should be lightweight but concrete.

Each service should expose a readable status summary that includes:

- loaded or unloaded state
- enabled or disabled state
- last known exit status when available
- a derived health badge such as healthy, warning, failed, or unknown

The selected-service diagnostics panel should surface:

- plist validation issues
- missing executable or unreadable path checks
- permission or ownership issues where detectable
- recent stdout or stderr file locations if configured
- distilled `launchctl` state details
- the raw underlying error output close to the friendly explanation

The goal is to answer, "Why is this not running?" without pretending the app is a full observability platform.

### Main Screens

V1 should stay compact and centered on a few primary screens or modes:

- `Services`: the default view, containing the service list and selected-service detail experience
- `Create Service`: a guided flow for creating new user LaunchAgents
- `Preferences`: app-level settings only

Diagnostics should live inside the selected-service experience rather than as a separate top-level screen. A cross-service problems dashboard can be deferred until a later version.

### Technical Direction

The product should be designed as a Mac-only native app using `SwiftUI`, with selective `AppKit` interop where SwiftUI is not sufficient.

This choice is driven by the product being explicitly macOS-only. Native platform conventions, window behavior, tables, settings flows, and authorization interactions matter more than cross-platform reuse.

### Application Architecture

The implementation should be organized into a small number of clearly separated layers.

#### Service Discovery Layer

- Enumerates plist files in the supported scopes.
- Parses and maps them into app models.
- Tracks file location, scope, and parsed plist content.

#### Launchctl Integration Layer

- Performs read and control operations against `launchctl`.
- Fetches loaded state, enabled state, and detailed state output.
- Encapsulates privilege-sensitive behavior so UI code does not need to reason about shell interactions directly.

#### Validation and Diagnostics Layer

- Validates plist structure and common semantic errors.
- Derives user-facing health state and likely failure reasons.
- Keeps raw command errors and system details available for advanced users.

#### Desktop UI Layer

- Renders the service list, filters, badges, inspector, editor, and diagnostics panels.
- Hosts creation and edit workflows.
- Presents warnings for risky operations and clear states for unavailable privileged actions.

#### Preferences Layer

- Stores local UI preferences only, such as filters, sort mode, last selected scope, visibility of advanced fields, and other presentation settings.
- Does not require a database in v1.

### Privilege Strategy

Privilege handling is a core product boundary.

V1 should be fully capable for user-level LaunchAgents in `~/Library/LaunchAgents`.

For system locations:

- the app should provide read visibility where feasible
- privileged edits or controls should only be exposed when the proper macOS authorization flow is implemented and reliable
- if that flow is not yet solid, the app should clearly show those actions as unavailable rather than pretending to support them

This allows the first release to be genuinely useful while avoiding fragile elevated behavior.

### Safety Model

LaunchCrate v1 should use moderate safeguards:

- validate edits before save
- warn on risky operations
- avoid unnecessary confirmations for routine control actions

The operational rule is:

- block clearly invalid edits
- warn on risky but potentially valid changes
- expose raw system details when the underlying system behavior is messy or ambiguous

### Failure Handling

The app must explicitly handle these failure cases:

- malformed or unreadable plist files
- plists that parse but are semantically invalid for `launchd`
- missing executable or script paths
- services that load but immediately exit or repeatedly fail
- permissions or ownership issues
- incomplete or confusing `launchctl` output
- privileged actions attempted without the required authorization path

For these cases, the user experience should follow this order:

1. show a concise status summary
2. show the likely cause in plain language
3. keep raw technical details nearby

The app must never silently repair configuration or make invisible corrective edits.

### Data Preservation Rules

- Unknown plist keys must be preserved during guided edits.
- Raw plist inspection must remain available for advanced cases.
- The app should not coerce all services into a reduced internal schema that discards unsupported configuration.

These rules are necessary to keep the editor trustworthy for both novice and advanced users.

### Testing Strategy

The implementation plan should include tests for:

- plist parsing and round-tripping behavior
- preservation of unknown keys during guided edits
- validation rules for common invalid configurations
- service state mapping from `launchctl` output to app models
- diagnostics derivation for known failure cases
- UI behavior for unavailable privileged actions and warning states

The design assumes that system integration should be isolated enough that most logic can be tested without depending on a live privileged environment.

### Open Boundaries for Planning

These decisions are intentionally set for planning and should not be reopened unless implementation evidence forces it:

- SwiftUI is the primary UI technology.
- The app is Mac-only.
- User LaunchAgents are the first fully supported mutation scope.
- Diagnostics live within the selected-service experience.
- Guided editing must coexist with raw plist visibility.
- Moderate safeguards are the target safety posture.

### Recommended Implementation Framing

The first implementation plan should treat LaunchCrate as a single focused desktop app with these milestones:

1. establish the native app shell and core models
2. build service discovery and read-only inspection
3. add service control actions for supported scopes
4. add guided creation and editing with safe round-tripping
5. add diagnostics and failure presentation
6. add privileged capability gates and preferences polish

This is intentionally scoped as one product with layered capabilities, not as a multi-product platform.
