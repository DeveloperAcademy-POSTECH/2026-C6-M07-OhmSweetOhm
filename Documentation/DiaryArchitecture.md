# Diary generation boundaries

This refactor isolates responsibilities without changing prompts, decoding settings,
storage format, explicit retry behavior, or captured transcripts.

- `ObservationDiaryGenerator`: observable UI state, availability, and serial gate ownership.
- `DiaryGenerationPipeline`: summary, reaction validation, review, optional title, and body checkpoint. Receives an async text-generation function; imports neither SwiftUI nor FoundationModels.
- `OnDeviceDiaryModel`: the only production diary adapter calling FoundationModels, including response normalization and framework-error translation.
- `DiaryModelFailure`: framework-independent failure categories passed to the pipeline.
- `ObservationDiaryService`: session task ownership, explicit retries, and saving successful results or failed-state messages.
- `MemoryStore`: persistence, immutable original speech, separate edited input, and explicit replacement policy.

The stage algorithm is preserved. A pipeline attempt clears prior output/error before
starting. Accepted body output is published before optional title generation. Title
failure retains that body. Body/review failure has no fallback diary. Cancellation
clears output and is not presented as a completed diary.

Run `bash Support/Tests/run_diary_pipeline_checks.sh` for deterministic stage tests
without invoking Apple Intelligence. Covered paths: accepted body, failed title,
failed writer, rejected review, bounded retries, cancellation, and stale-output
isolation across successive attempts. The existing reliability and storage scripts
remain separate checks.

Passing these tests verifies application control flow. It does not establish the
quality or availability of the actual device model. No new synthetic device runs,
user-data rewrites, or prompt tuning are part of this refactor.
