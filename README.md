## Version 1.19.0

Each variable can have an optional default choice. Select Default beside a choice, or No default. New cue forms snapshot configured defaults per position; existing cues retain stored values, including unspecified values. Removing a default choice clears the default, editing its text updates the default, and variable deletion clears its default. Defaults alone never assign a crew member. Protocol 5 requires native companion 1.19.0.

## Version 1.18.1

Crew configuration opens a full-screen, scrollable role editor instead of a multi-field alert. Each variable opens its own full-screen editor with individual choice rows, add/remove controls and validation. Follow spot preset adds only missing variables, preserving custom choices. Save the variable, then crew position, then Show settings to commit. No wire/schema changes; compatible with desktop v1.18.0. Existing cue values are retained when definitions change. Physical iPad layout and keyboard testing still required.

## Version 1.18.0

Configure crew slots in Show settings → Manage crew & variables. Stable numbered slots retain existing cues; name individual roles, optionally assign a person, and define choice lists (e.g. Edge=Soft,Hard; Shot size=Full body,Headshot). Follow spot preset includes edge and shot size. New cues in configured crew sheets start unassigned, select each intended position. Existing cue assignments infer relevance from existing content unless explicitly overridden. Role-specific show mode hides other crew panels, skips unassigned cue stops, preserves act boundaries and displays selected role variables. Shared trigger remains common to assigned roles. Protocol 4 requires matching native companion. No login/access control; role selection is a display filter. Physical cross-device and performance testing required.

## Version 1.17.0

Optional cue entrance location (house left/right, auditorium left/right, stage left/right) with an audience-view stage map in editor and current show trigger row. Auditorium arrows come from the front corners; house arrows are lateral downstage, stage wings lateral upstage. Stage left is audience right. Up Next and list include entrance text. Existing cues have no entrance by default; operator navigation rules unchanged. Protocol 3 requires native companion 1.17 on both sides to avoid older clients dropping entrance metadata. Existing cue content, drawings and show IDs retained. Physical display testing pending.

## Version 1.16.0

Two-way protocol 2 sync by existing stable sheet UUID. The Companion screen lists the union of local/remote IDs once, with Sync now and per-sheet live sync. Foreground polling every 2.5 seconds reconciles one changed sheet per cycle; scene-level conflicts present both versions in a modal reviewer and preserve local edits until explicit resolution. Settings fields and different scenes merge independently. Incoming updates and review are deferred during show mode, active forms, modal alerts, and reordering. No automatic sync of performance position or ink; progress is remapped where possible. New and existing shows default to manual sync. Requires updated native desktop companion; legacy Python companion cannot perform protocol 2 sync. Physical iPad and cross-device testing remain necessary.

## Version 1.14.0

Show setup includes a number of acts (default 2 for new shows, inferred from existing scene plans/cues for existing shows). Manage acts & scenes lists all acts, including empty ones; open an act to add scenes without re-entering the act number. Tap an empty act in the cue sheet or use the act detail button to manage that act. Reduction cannot discard existing scenes/cues. Opening the planner from settings saves the act count immediately; other show settings are saved with Save. Act count is undoable and travels as optional actCount in the sync protocol; update the native companion to retain empty acts on the server. Older records infer or preserve existing act count. Schema 7 backs up pre-upgrade data. Empty acts are planning containers, not extra show-mode stops.

## Version 1.13.0

Unified iPad theme and spacing: shared 16-point margins, 12-point panel gaps, 8-point corners, 48-point form controls, 44-point show controls and equal-width rows of buttons and panels. Consistent neutral surfaces, teal accent, restrained destructive red and light/dark palettes. Forms, list headers, scene picker, search and show mode use shared metrics. Show controls and panels remain separately interactive; cue/scene storage and playback logic unchanged. Layout geometry tests cover iPad portrait/landscape-sized viewports. Physical rendering and compact devices require manual verification.

## Version 1.12.0

Plan acts/scenes in Sheet settings → Manage acts & scenes, or tap + on an empty show. Scenes exist before cues and remain when their final cue is deleted. Scene identifiers support uppercase ASCII letters and digits (1–16 characters; numeric-only 1–999), naturally sorted within numeric acts. Existing numeric scenes, labels, annotations and cue progress are retained; schema 6 backs up the pre-upgrade library. Add/edit cues via searchable scene picker. Empty scenes can be renamed, renumbered or removed; occupied scenes can be renamed, and cues can move through the editor. Normal list shows empty scenes; drag mode shows nonempty scenes only. Scene edits are undoable. New optional scenePlan field and alphanumeric scene strings require a compatible desktop companion for full sync; older numeric clients cannot accept alphanumeric cues. Physical UI testing pending.

## Version 1.11.1

Avoid iOS 9 native swipe editing transitions on cue rows. Custom clipped foreground reveals a red Delete button on horizontal drag; vertical scrolling and taps remain separate. No full-swipe automatic deletion. Confirm before removing by cue identity, retain undo and current progress. Edit mode uses explicit reorder-only controls; exit Edit to swipe-delete. Defensive row bounds checks, reset swipes on cell reuse. Retains 1.11 saving and navigation improvements. Physical swipe regression testing still required.

## Version 1.11.0

- Lightweight per-show progress saves avoid writing the full library on each tap. Full library writes are coalesced for 120 ms and dispatched to a serial writer; undo history snapshots and disk trimming run off the UI thread. Pending writes flush at application lifecycle transitions. An abrupt process kill before the coalesced write may lose the most recent edit. Progress epochs prevent stale position overlays after timeline edits. Existing library and history format remain readable.
- Show mode advances/rewinds to actual action changes for visible positions (or a newly changed nonempty operator note). Repeated inherited actions and empty actions are skipped; Off is a real action. Shared trigger alone does not count as a change. Cue 1 remains the entry point, all act breaks and end-of-show remain mandatory, and the Up Next preview uses the same filtered event. Original cue numbers, manual Jump and saved drawings stay intact. Switching visibility does not move the current cue. Changes are local to the iPad; wire protocol unchanged.
- Explicit red iOS 9 swipe-delete row actions; cue text clipped to content during swipe; estimated heights and cached attributed row text/height. Physical performance and swipe appearance testing pending.

## Version 1.10.0

Draw directly on YOUR position during show mode. Single-finger taps with movement under 22 logical points and duration up to 550 ms navigate using the original screen thirds; after crossing the radius the gesture is exclusively a drawing, even if it returns to the start. Long stationary presses and cancelled/multitouch gestures do neither. Other panels and controls retain their previous behavior. Undo Ink removes the last stroke; Clear Ink is confirmed. Scroll notes temporarily hides ink and enables scrolling; Draw over cue returns to the top. Local annotation data is saved per exact cue content, duplicate occurrence and selected position; changed cues may no longer show old annotations. No network or show-edit-history changes. Normalized panel coordinates adapt to resizing, but text may reflow. 64 strokes/cue-position, 512 points/stroke, 2 MiB raw ink per show. No automatic eviction. Physical iPad gesture testing required.

## Version 1.9.0

End-of-act intermission screen between acts, with explicit Start Act button, previous cue navigation and persistent intermission state. Final cue advances to Show complete. Up Next announces end of act. Content taps are disabled on intermission to prevent accidental advancement; restart/jump and timeline edits clear the break. Scene boundaries within an act remain uninterrupted. Local state only; wireless protocol unchanged.

## Version 1.8.0

- Sync scene labels with native Rust Companion 1.8.0 via optional sceneNames map. Older servers can omit the field; local labels are retained and unsent labels remain dirty. Newer clients can explicitly clear labels. Existing QR pairing, revision checking, local storage and library-only auto-refresh unchanged. Includes cross-act/scene cue dragging from 1.7.1.

## Version 1.7.1

- Edit mode expands all existing acts/scenes into a single reorderable list, allowing native drag handles to move cues between sections. Drop onto a scene heading to insert at its start; drop onto an act heading to target its first scene. Dragging onto a cue inserts before it when moving up or after it when moving down. The cue adopts the destination act/scene, retains trigger and all position instructions, and is renumbered automatically. Empty source sections disappear; labels remain associated with their original section number. Exit Edit to return to the saved folding layout (destination unfolds). A move is one undo/redo operation, and current cue progress follows the moved cue or remains associated with the other current cue through undo/redo. No wire/schema change. Physical iPad drag testing pending.

## Version 1.7.0

- Undo/Redo in each cue sheet and separately in the show library. Saved cue additions, edits (including scene splitting), deletions, reorder, settings and scene labels are undoable. Show creation/import/deletion can be undone from the library. History persists across launches, limited to 30 operations per scope and 6 MB total, oldest trimmed first. A new edit clears redo in its scope. Show navigation, appearance and fold state are not edits. Incoming companion revisions that change show content clear that show's local edit history to avoid stale undo; publication is not rolled back remotely.
- Tap the information button on a scene header to name it or remove its label. Scene numbers remain; names appear in cue list, scene jump, current show heading and next cue preview. Scene names are saved locally by act/scene number, not transmitted to the current companion protocol. Moving a cue does not move its scene label.

## Version 1.6.1

- Replace per-position next-action text in the main show panels with a compact bottom preview: next shared trigger, selected position action, and other positions. The preview follows the immediately upcoming global cue (no skipping), labels its act/scene and cue number, scrolls long text independently, and respects the Hide others setting. More than two operators are grouped in the third column. Final cue displays end-of-show preview.
- Fix v1.6.0 compilation error (local variable shadowed index-path argument). Includes resume, tap navigation and app-wide themes.

## Version 1.6.0

- Resume the last cue per show, including relaunch into an active show. Explicitly backing out leaves progress saved but returns to the library on next launch. Reordering preserves current cue identity; deleting the current cue advances to the following cue. Safe remote revisions preserve progress; ambiguous revisions are not auto-applied and require manual confirmation.
- Tap the left third of show content to go back, right two thirds to advance. Explicit buttons remain, controls and scrolling do not advance cues.
- App-wide saved dark/light palette (default dark). Library Filter / Sort → Appearance. iOS 9 system dialogs remain system styled. No saved show schema changes.

# CueSheet

An offline theatre cue-sheet manager for jailbroken iPads (iOS 9, ARMv7, rootful).

## Version 1.5.0

Native Rust companion: https://github.com/RyvorSoftwares/CueSheet-Companion. Pair by scanning its QR code or typing its CS1 pairing code (private IPv4, port and random key, base64url encoded). Manual address and key remains available for the legacy Python companion. Camera scanning uses AVFoundation available on iOS 9. No changes to the saved show schema. Trusted Wi-Fi only; local HTTP remains unencrypted. Physical QR testing required.

## Version 1.4.0

Optional local-network companion for Windows, macOS and Linux (Python 3.10+ and a modern desktop browser). See companion/README.md. The iPad remains fully offline-capable. Pair from Companion in the library, download a show or publish an existing iPad show. Enable auto-refresh to receive clean linked revisions while the library is visible; no network-driven changes occur during show mode or editing. Updates reset cue progress; local edits require explicit resolution and are kept as a copy when downloading. HTTP on trusted private IPv4 Wi-Fi only, pairing key required; no encryption or internet access. Schema 5 stores stable IDs and sync baselines; a pre-1.4 migration backup is retained.

## Version 1.3.0

- Show library search by name, year, type, position and creation date; sorting by creation date, name, year or type; filters for date range, show year and show type. Filtered deletion uses the selected sheet identity, not its original array index.
- Dedicated full-screen New show / Show settings editor with optional year and type, required name, position type and quantity, live position preview and automatic creation timestamp. New forms have blank position type and quantity. Existing shows have unknown creation dates unless already recorded; migration never invents dates.
- Independently collapsible act and scene rows, with per-sheet persisted fold state. Global cue numbering and live show timeline stay unchanged. Reorder within visible scenes; adding a cue unfolds its destination.
- Schema 4 retains old positions, actions and progress and stores an untouched pre-1.3 backup. Upgrade in place; physical iPad testing pending.

## Version 1.2.0

- Each sheet configures a free-text position type and quantity (1–24). Edit via Sheet settings or on creation. All editor, list and show labels are generated from the configured type and count. Reducing quantity hides excess positions without discarding their actions or notes; increasing restores them.
- New cues prefill editable actions from the last nonblank recorded action for each position at the insertion section, including across act/scene boundaries. Trigger and notes start blank. Changing act/scene recalculates untouched suggestions; manual edits are preserved. Blank means no new action; explicit text such as Off records a real state.
- Select your own position in show mode and hide/show the scrollable panel containing all other positions.
- Schema 3 migrates old Spot 1/2 entries into numbered position records, with an internal pre-1.2 backup, same package identifier, same preferences key. No uninstall needed. Physical device migration tests pending.

## Version 1.1.1

- Cue-list rows are explicitly measured to fit full multiline actions, notes and shared trigger text on legacy UIKit. Heights recalculate on rotation and when editing.
- Shared trigger / standby appears above both spots in the editor, cue list and live show. Show mode displays it once in a full-width panel, independently scrollable for very long text.
- No changes to the stored cue schema or package identity.

## Version 1.1.0

- Acts and scenes are numeric sections sorted in show order. Tap + to add a cue, new scene or new act. Edit a cue to move it; enable the following-cues switch to split an existing scene. Drag within a section to reorder. Cue numbers remain global.
- Each timeline cue has a primary spotlight, shared trigger, optional other spotlight action and independent notes. The show uses one shared timeline; GO advances both panels, never two unrelated counters. Missing actions show no new action, with the last recorded action clearly marked as reference.
- In show mode select Spot 1 or Spot 2, show/hide the other panel, and jump to the first cue of a scene. Preferences and position are stored per sheet.
- In-place migration retains the same package ID, bundle ID and preference key. A one-time untouched backup of legacy data is saved under CueSheet.Library.before1.1. Old cues default to Act 1 Scene 1 and Spot 2, except sheets with 'Spot 1' in their name. Existing cue text and progress are retained. No cross-device sync.
- Upgrade from 1.0.0 without uninstalling. Test migration on a rehearsal copy before live use.

## Use

- Tap + to create a named show / cue sheet.
- Open a sheet, tap + to add action, optional standby/trigger and multiline notes.
- Cue 1, Cue 2, etc. are assigned by order. Edit mode supports dragging and deleting; changes to order reset live progress to Cue 1.
- Tap Show mode to read one cue at a time with dark background, next cue preview and large Previous / GO controls. Restart returns to Cue 1 after confirmation. The screen stays awake while show mode is open.
- Sheets and show progress persist locally. No network, account or cloud access required. Data is device-local, not synced between iPads.

## Build

Use Theos with an ARMv7-capable toolchain and a complete device iPhoneOS9.3.sdk. The patched Theos SDKs omitted required ARMv7 runtime symbols; CI uses the complete archived device SDK rather than the mixed simulator/device stubs. See https://theos.dev/docs/32-bit-deployment and https://theos.dev/docs/installation-linux.

    export THEOS="$HOME/theos"
    python3 scripts/resources.py
    make package FINALPACKAGE=1 THEOS_PACKAGE_COMPRESSION=gzip
    python3 scripts/verify_package.py

GitHub Actions builds the .deb and verifies the package, architecture and signature. Download the CueSheet-iphoneos-arm artifact from a successful run. A package must be tested on an actual jailbroken iPad before show use.

## Repository publication

Target: https://github.com/RyvorSoftwares/Zebra-Repo and https://zebra.ryvor.co.uk/.

Copy the verified .deb into the ZebraRepo package directory, regenerate Packages / Packages.gz / Packages.bz2 and Release using that repository's indexing script, then deploy the updated repository to its Cloudflare Pages project. Never publish an unsuccessful or unverified build. Set a fine-grained GitHub token with Contents read/write for Zebra-Repo as ZEBRA_REPO_TOKEN in CueSheet to automate transfer after package verification. Zebra-Repo requires CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID for its deployment workflow.

## Manual acceptance test

Upgrade a populated 1.0.0 install and verify cue count, text, notes and progress. Split a scene midway using the following-cues option; edit spot assignments; set both spots on one cue; switch operator role and hide/show the other panel; jump between scenes and confirm persisted preferences after relaunch. Test both orientations and long notes.

1. Install on a jailbroken iPad 2; launch from the Home Screen.
2. Create two sheets, add three cues to each, edit notes and reorder/delete.
3. Check numbering and separate sheet contents.
4. Enter show mode, advance/back, restart, rotate device and check idle timer.
5. Force-close and reopen, confirm sheets and show position persist.
6. Enable airplane mode and repeat cue navigation. Test with a rehearsal before relying on it during a show.
