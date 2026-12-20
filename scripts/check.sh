#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

LOG_DIR="$ROOT/build/logs"
BIN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/gymcount-check.XXXXXXXX")"
trap 'rm -rf "$BIN_DIR"' EXIT
mkdir -p "$LOG_DIR" "$BIN_DIR"

WATCH_CORE=(
  "GymCount Watch App/Models.swift"
  "GymCount Watch App/WorkoutSession.swift"
  "GymCount Watch App/WatchWorkoutDraft.swift"
  "GymCount Watch App/AppSettings.swift"
  "GymCount Watch App/WorkoutReport.swift"
  "GymCount Watch App/WorkoutSync.swift"
  "GymCount Watch App/WorkoutTimeline.swift"
  "GymCount Watch App/WorkoutSensorArchives.swift"
  "GymCount Watch App/LiveWorkoutState.swift"
  "GymCount Watch App/LiveMotionPacket.swift"
  "GymCount Watch App/TrainingActivity.swift"
  "GymCount Watch App/ActionTiming.swift"
  "GymCount Watch App/Detectors/SquatAnalysis.swift"
  "GymCount Watch App/Detectors/BenchPressAnalysis.swift"
)

PHONE_MODELS=(
  "GymCount iOS/Features/Records/PhoneWorkoutModels.swift"
  "GymCount iOS/Features/Records/RecordFilter.swift"
  "GymCount iOS/Features/Records/RecordTrendMetrics.swift"
  "GymCount iOS/Features/Records/RecordEditorDraft.swift"
  "GymCount iOS/Features/Records/RecordBackup.swift"
)

PHONE_RECORDS=(
  "${PHONE_MODELS[@]}"
  "GymCount iOS/Features/Records/PackedRecordBackup.swift"
  "GymCount iOS/Features/Records/PhoneWorkoutStore.swift"
  "GymCount iOS/Features/Records/PhoneWorkoutStore+BackupExport.swift"
)

run_swift_check() {
  local name="$1"
  shift
  local out="$BIN_DIR/$name"
  local log="$LOG_DIR/fast-$name.log"
  local -a args=()
  if [[ "$name" == counting ]]; then args=(--self-check); fi
  local optimization=-Onone
  if [[ "$name" == companion-3d ]]; then optimization=-O; fi
  if xcrun swiftc "$optimization" -D GYMCOUNT_SYNC -parse-as-library "$@" -o "$out" > "$log" 2>&1 && "$out" "${args[@]}" >> "$log" 2>&1; then
    echo "PASS  fast/$name"
  else
    echo "FAIL  fast/$name (see $log)"
    grep -E ": error:|Fatal error|Precondition failed" "$log" | head -n 20 || tail -n 20 "$log"
    return 1
  fi
}

run_sync() {
  local failed=0
  run_swift_check capture-sync \
    "${WATCH_CORE[@]}" \
    "${PHONE_MODELS[@]}" \
    "GymCount iOS/Features/CaptureSync/VideoCaptureManifest.swift" \
    "scripts/verify-capture-sync.swift" || failed=1

  run_swift_check live-link \
    "GymCount iOS/Features/LiveTraining/LiveWorkoutLink.swift" \
    scripts/verify-live-link.swift || failed=1

  run_swift_check watch-app-presence \
    "GymCount iOS/Features/CaptureSync/WatchAppPresence.swift" \
    "scripts/verify-watch-app-presence.swift" || failed=1

  run_swift_check sync-activity \
    "GymCount iOS/Features/CaptureSync/WorkoutSyncActivity.swift" \
    "scripts/verify-sync-activity.swift" || failed=1

  return "$failed"
}

run_charts() {
  run_swift_check record-charts "${WATCH_CORE[@]}" \
    "GymCount iOS/Features/Records/RepTempo.swift" \
    "GymCount iOS/Features/Records/WorkoutSensorChannel.swift" \
    "GymCount iOS/Features/Records/WorkoutCurve.swift" \
    "GymCount iOS/Features/Trends/MuscleProjection.swift" \
    scripts/verify-record-charts.swift
}

run_history() {
  run_swift_check watch-history "${WATCH_CORE[@]}" \
    "GymCount Watch App/WatchHistorySummary.swift" scripts/verify-watch-history.swift
}

run_storage() {
  run_swift_check storage -D GYMCOUNT_INTERNAL_CAPTURE "${WATCH_CORE[@]}" "${PHONE_RECORDS[@]}" \
    "GymCount iOS/Features/Records/TrainingStorage.swift" \
    "GymCount iOS/Features/CaptureSync/VideoCaptureManifest.swift" \
    "GymCount iOS/Features/CaptureSync/UploadedCaptureCleanup.swift" scripts/verify-storage.swift
}

run_records() {
  local failed=0
  run_charts || failed=1
  run_history || failed=1
  run_swift_check equipment-weights \
    "${WATCH_CORE[@]}" \
    "${PHONE_RECORDS[@]}" \
    "GymCount iOS/Features/Trends/RecordTrainingInsights.swift" \
    "scripts/verify-equipment-weights.swift" || failed=1

  return "$failed"
}

run_counting() {
  run_swift_check counting "${WATCH_CORE[@]}" \
    "GymCount Watch App/Detectors/UpperBodyMath.swift" \
    "GymCount Watch App/Detectors/GravityArcStream.swift" \
    "GymCount Watch App/Detectors/CrunchStream.swift" \
    "GymCount Watch App/Detectors/DumbbellPressStream.swift" \
    "GymCount Watch App/Detectors/UpperBodyDetector.swift" \
    scripts/verify-upper-body-replay.swift
}

run_voice() {
  run_swift_check voice "${WATCH_CORE[@]}" \
    "${PHONE_MODELS[@]}" \
    "GymCount iOS/Features/LiveTraining/TrainingPromptFactory.swift" \
    "GymCount iOS/Features/LiveTraining/TrainingCoach.swift" \
    "GymCount iOS/Features/LiveTraining/TrainingSpeechFragments.swift" \
    scripts/verify-voice-fragments.swift
}

run_journey() {
  local base="GymCount iOS/Features/FitnessCompanion"
  run_swift_check companion-journey "${WATCH_CORE[@]}" "${PHONE_RECORDS[@]}" \
    "GymCount iOS/Features/TrainingPlan/TrainingPlan.swift" "$base/Core/CompanionCharacter.swift" "$base/Core/CompanionBond.swift" "$base/Core/CompanionEmotion.swift" \
    "$base"/Journey/*.swift scripts/verify-companion-journey.swift
}

run_companion() {
  local base="GymCount iOS/Features/FitnessCompanion"
  local -a model=("$base"/Core/*.swift "$base"/Mesh/*.swift "$base"/Animation/*.swift)
  local failed=0
  run_journey || failed=1
  run_swift_check companion-3d "${model[@]}" scripts/verify-companion-3d.swift scripts/verify-companion-social.swift || failed=1
  run_swift_check companion-lips "${model[@]}" \
    "$base"/Rendering/{CompanionRenderer,CompanionShaders,CompanionAngleShapes,CompanionPortraitMaterials,CompanionFeiyuMaterials,CompanionWatchFace}.swift \
    scripts/verify-companion-lips.swift || failed=1
  run_swift_check companion-playback "${WATCH_CORE[@]}" "$base"/{Core,Animation,Playback}/*.swift \
    "GymCount iOS/Features/LiveTraining/PhoneLiveMotion.swift" scripts/verify-companion-playback.swift || failed=1
  return "$failed"
}

run_architecture() {
  python3 -B scripts/architecture.py architecture "${WATCH_CORE[@]}"
}

run_fast() {
  local failed=0
  run_architecture || failed=1
  run_sync || failed=1
  run_records || failed=1
  run_storage || failed=1
  run_counting || failed=1
  run_voice || failed=1
  run_swift_check training-plan \
    "${WATCH_CORE[@]}" \
    "${PHONE_RECORDS[@]}" \
    "GymCount iOS/Features/TrainingPlan/TrainingPlan.swift" \
    "scripts/verify-training-plan.swift" || failed=1

  run_companion || failed=1

  return "$failed"
}

run_xcode_build() {
  local label="$1"
  local project="$2"
  local scheme="$3"
  local config="$4"
  local destination="$5"
  local log="$LOG_DIR/build-$label.log"
  if xcodebuild build \
      -project "$project" \
      -scheme "$scheme" \
      -configuration "$config" \
      -destination "$destination" \
      CODE_SIGNING_ALLOWED=NO \
      -quiet > "$log" 2>&1; then
    local warns
    warns=$(grep -c ": warning:" "$log" || true)
    echo "PASS  build/$label (warnings: $warns, log: build/logs/build-$label.log)"
  else
    echo "FAIL  build/$label (log: build/logs/build-$label.log)"
    grep -E ": error:|BUILD FAILED" "$log" | sort -u | head -n 30
    return 1
  fi
}

run_build() {
  local target="${1:-sync}"
  local failed=0
  case "$target" in
    sync)
      run_xcode_build sync-release GymCountSync.xcodeproj "GymCount Capture" Release "generic/platform=iOS" || failed=1
      ;;
    internal)
      run_xcode_build sync-internal GymCountSync.xcodeproj "GymCount Internal TestFlight" InternalTestFlight "generic/platform=iOS" || failed=1
      ;;
    standalone)
      run_xcode_build standalone-release GymCount.xcodeproj "GymCount" Release "generic/platform=iOS" || failed=1
      ;;
    capture)
      run_xcode_build capture-release GymCountCapture.xcodeproj "GymCount Capture" Release "generic/platform=iOS" || failed=1
      ;;
    all)
      run_xcode_build sync-release GymCountSync.xcodeproj "GymCount Capture" Release "generic/platform=iOS" || failed=1
      run_xcode_build sync-internal GymCountSync.xcodeproj "GymCount Internal TestFlight" InternalTestFlight "generic/platform=iOS" || failed=1
      run_xcode_build standalone-release GymCount.xcodeproj "GymCount" Release "generic/platform=iOS" || failed=1
      ;;
    *)
      echo "Unknown build target: $target (use: sync | internal | standalone | capture | all)" >&2
      return 2
      ;;
  esac
  return "$failed"
}

run_watch_tests() {
  local scope="${1:-unit}"
  local watch_udid="${GYMCOUNT_WATCH_SIM_ID:-F5D4F639-C91D-409A-BD9D-F0AC291A6D31}"
  local log="$LOG_DIR/watch-tests-$scope.log"
  if ! xcrun simctl list devices | grep -q "$watch_udid"; then
    echo "FAIL  watch-tests: designated reusable Watch simulator $watch_udid not found." >&2
    return 2
  fi
  local scope_args=()
  case "$scope" in
    unit)
      scope_args=(
        -only-testing:"GymCount Watch AppTests"
        -skip-testing:"GymCount Watch AppTests/WholeWorkoutPersistenceTests"
      )
      ;;
    unit-all)
      scope_args=(-only-testing:"GymCount Watch AppTests")
      ;;
    ui)
      scope_args=(-only-testing:"GymCount Watch AppUITests")
      ;;
    all)
      scope_args=()
      ;;
    *)
      echo "Unknown watch-tests scope: $scope (use: unit | unit-all | ui | all)" >&2
      return 2
      ;;
  esac
  if xcodebuild test \
      -project GymCountSync.xcodeproj \
      -scheme "GymCount Watch Tests" \
      -configuration Debug \
      -destination "platform=watchOS Simulator,id=$watch_udid" \
      -parallel-testing-enabled NO \
      "${scope_args[@]}" > "$log" 2>&1; then
    local summary
    summary=$(grep -E "Executed [0-9]+ tests?|Test run with [0-9]+ tests? .* passed" "$log" | tail -n 1 || echo "passed")
    echo "PASS  watch-tests/$scope ($summary, log: build/logs/watch-tests-$scope.log)"
  else
    echo "FAIL  watch-tests/$scope (log: build/logs/watch-tests-$scope.log)"
    grep -E "✘|recorded an issue|: error:|TEST FAILED" "$log" | head -n 30
    return 1
  fi
}

case "${1:-help}" in
  architecture) run_architecture ;;
  locate)      shift; python3 -B scripts/architecture.py locate "$@" ;;
  fast)        run_fast ;;
  counting)    run_counting ;;
  voice)       run_voice ;;
  journey)     run_journey ;;
  companion)   run_companion ;;
  sync)        run_sync ;;
  charts)      run_charts ;;
  history)     run_history ;;
  records|trends) run_records ;;
  storage)     run_storage ;;
  build)       run_build "${2:-sync}" ;;
  watch-tests) run_watch_tests "${2:-unit}" ;;
  all)         run_fast && run_build all && run_watch_tests unit ;;
  *)
    cat <<'USAGE'
Usage: ./scripts/check.sh <command> [args]
  architecture          Check task index, shared targets, capture guards and file sizes
  locate [keyword]      Find module sources and verification commands
  fast                  Run architecture and standalone macOS Swift verification suites (no simulator)
  counting | voice | companion | journey | sync | charts | history | storage | records | trends    Focused checks (records and trends share fixtures)
  build [target]        Unsigned xcodebuild with concise output (sync | internal | standalone | capture | all)
  watch-tests [scope]   Run Watch tests on reusable simulator (unit [default, skips external-draft WholeWorkoutPersistenceTests] | unit-all | ui | all)
  all                   Run fast + build all + watch-tests unit
USAGE
    exit 1
    ;;
esac
