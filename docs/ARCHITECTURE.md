# Implementation notes

## Main path

The app presents `SCContentSharingPicker.shared.present()` after in-app disclosure. The selected filter is used to construct an iOS 27 `SCStream`. Only a `.screen` output is installed. `UIBackgroundModes` contains `screen-capture`; neither ReplayKit nor audio keep-alive is used.

The serial `FrameSampler.queue` owns the latest CVPixelBuffer and Core Image context. It retains one video frame rather than enqueuing every frame into Tasks. In manual mode there is no periodic encoder. `ScreenPilotControlIntent`, a `LiveActivityIntent` included in both the app and widget targets, is dispatched by iOS into the host app process. The host validates its session ID, sharing state, foreground state, network and pause state, then requests one JPEG snapshot from the existing stream. It never requests new authorization from a background intent.

`AnalysisCoordinator` serializes requests, coalesces a pending request to its newest frame, deduplicates exact manual image digests, applies retries and budget limits, and prevents stale responses from replacing a newer requested question. An optional automatic path samples at 1–5 seconds and waits for two stable thumbnails before analyzing. Thumbnail comparison is heuristic; exact manual captures take precedence over visual similarity.

Responses are decoded with Codable and checked for a consistent root, bounded question count, bounded text, known confidence values and adequate context. Displaying a confidence value does not establish correctness. The UI always labels answers as AI references.

## Isolation

- `SessionModel`, `HistoryStore`, `ScreenCaptureController`, the command router and `LiveActivityManager` are MainActor-owned.
- `AnalysisCoordinator` is an independent actor. Its events carry only Sendable value types into MainActor.
- `FrameSampler` is `@unchecked Sendable` specifically because pixel buffers, CIContext and timers stay on a dedicated serial queue. CMSampleBuffer / CVPixelBuffer never cross an actor boundary. The interruption callback is installed before starting the stream and never mutated during capture.
- Picker and stream callbacks are nonisolated. Immutable callback reference boxes transfer ownership to MainActor before touching capture state, avoiding an assumed callback thread.
- The iOS 27.1 ActivityKit interface declares Activity without Sendable. A narrow `@preconcurrency import ActivityKit` in its manager handles that SDK annotation gap; app state and update scheduling remain MainActor-isolated. No global retroactive Sendable conformance is added.
- URLSession is used through a Sendable transport with an ephemeral configuration. Production provider code is tested by injecting a fixture transport exclusively from the test target.

## Lifecycle and safety boundaries

Starting creates one foreground Live Activity before presenting the system picker, so a quick switch to another app doesn't require starting an activity in the background. Cancelling the picker ends the activity. Network loss, user pause and returning to the app clear retained pixels and cancel requests. System stream termination, Live Activity dismissal, memory warnings and the session deadline stop the session. The app serializes stop versus restart so an earlier asynchronous teardown cannot end a new session.

An App Intent cannot recreate a killed capture session or bypass the system picker. In that case it reports that the session ended. No screen image is written to the filesystem. Default ephemeral history consists only of the latest analysis plus bounded, in-memory digests and summaries; persistent history requires a user action.

Live Activity state is truncated by UTF-8 byte count and checked below 2800 bytes before updating, leaving room for static attributes and system framing under the combined 4 KB limit. Update coalescing is an application policy, not a promise that iOS will render every update on that schedule. There is no forced expansion, remote push server, or background execution guarantee.

## Backend migration

Implement `VisionModelService` with a proxy client, inject it into `AnalysisCoordinator`, and replace `SessionModel.makeService`. Keep provider keys server-side; authenticate the device with short-lived user credentials. The existing protocol passes JPEG data and prior model-generated summaries and returns a validated `VisionResponse`. The application does not include a deployed backend.
