[README.md](https://github.com/user-attachments/files/28811462/README.md)
# ambient listening with neural core

An experimental native iOS app for local ambient clinical voice capture, transcription, and structured summarization.

The app is designed around a simple privacy-first workflow:

1. Record a full conversation or monologue on device.
2. Transcribe the complete recording session locally.
3. Store chronological transcript segments and the merged transcript.
4. Generate structured clinical outputs with Apple Foundation Models.

The current build includes general clinical, dental, and maxillofacial output formats.

## Features

- Native SwiftUI interface
- Local audio capture with full-session transcript reconstruction
- Apple Speech live preview for supported languages
- WhisperKit-based transcription path for recorded audio
- Apple Foundation Models for on-device summarization on supported devices
- Local history with saved transcript records
- Export as text or PDF through the iOS share sheet
- Specialist output formats:
  - Structured clinical note
  - Doctor letter draft
  - Dental note with anamnesis, current problems, fillings/crowns, and FDI schema
  - Maxillofacial/oral cavity findings
  - Free-text summary
  - Task list

## Requirements

- Xcode 16 or newer recommended
- iOS 17+ for the app target
- iOS 26+ and Apple Intelligence availability for Apple Foundation Models summaries
- A physical iPhone is recommended for realistic microphone and on-device model behavior

## Getting Started

Open the project in Xcode:

```bash
open UMRTranscribe.xcodeproj
```

Then:

1. Select the `UMRTranscribe` target.
2. Configure your own Apple Developer Team under Signing & Capabilities.
3. Adjust the bundle identifier if needed.
4. Run on a physical iPhone.

## Privacy

The intended architecture is local-first:

- Audio is recorded and processed on device.
- Transcripts are stored locally.
- No analytics or tracking is included.
- No server backend is required for the core workflow.

Review all dependencies, signing settings, and model behavior before using this in sensitive clinical environments.

## Clinical Disclaimer

This project is an experimental prototype and is not a certified medical device.

Generated summaries may be incomplete or incorrect. Clinicians remain responsible for reviewing, correcting, and validating all documentation before clinical use.

## Project Structure

```text
UMRTranscribe/
├── UMRTranscribeApp.swift
├── ContentView.swift
├── AmbientListeningView.swift
├── AmbientViewModel.swift
├── SpeechEngine.swift
├── AudioRecorder.swift
├── SummaryEngine.swift
├── GemmaEngine.swift
├── TranscriptSegment.swift
├── TranscriptionRecord.swift
├── HistoryView.swift
├── ExportManager.swift
└── ShareProxy.swift
```

## License

Apache License 2.0. See [LICENSE](LICENSE).
