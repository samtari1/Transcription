//
//  ContentView.swift
//  Transcription
//
//  Created by Quanpeng Yang on 4/1/26.
//

import SwiftUI
import Speech
import AVFoundation

@Observable
class TranscriptionManager {
    @MainActor var transcript: String = "Press start to talk..."
    
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer = SFSpeechRecognizer(locale: .current)

    @MainActor
    func startTranscribing() async {
        // 1. Request permissions
        let speechAuth = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard speechAuth == .authorized else {
            transcript = "Speech recognition not authorized."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            transcript = "Audio session error: \(error.localizedDescription)"
            return
        }

        // 2. Create recognition request
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.recognitionRequest = request

        // 3. Tap the microphone and feed buffers into the request
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        // 4. Start the audio engine
        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            transcript = "Audio engine error: \(error.localizedDescription)"
            return
        }

        // 5. Start recognition task and stream results
        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                Task { @MainActor in
                    self.transcript = result.bestTranscription.formattedString
                }
            }
            if error != nil || result?.isFinal == true {
                self.stopTranscribing()
            }
        }
    }

    func stopTranscribing() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
}

struct ContentView: View {
    @State private var manager = TranscriptionManager()
    @State private var isRecording = false

    var body: some View {
        VStack(spacing: 20) {
            Text(manager.transcript)
                .font(.title3)
                .padding()

            Button(isRecording ? "Stop" : "Start Transcribing") {
                if isRecording {
                    manager.stopTranscribing()
                } else {
                    Task { await manager.startTranscribing() }
                }
                isRecording.toggle()
            }
            .buttonStyle(.borderedProminent)
            .tint(isRecording ? .red : .blue)
        }
    }
}
