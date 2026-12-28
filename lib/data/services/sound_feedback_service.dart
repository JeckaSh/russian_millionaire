import 'package:flutter/services.dart';

import 'web_audio_beep_stub.dart'
    if (dart.library.js_interop) 'web_audio_beep_web.dart' as web_audio;

class SoundFeedbackService {
  const SoundFeedbackService();

  void unlock({required bool enabled}) {
    if (!enabled) return;
    web_audio.unlockWebAudio();
  }

  void playDiceRoll({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.lightImpact();
    web_audio.playWebTone(
      frequencyHz: 460,
      durationMs: 55,
      waveType: 'triangle',
      volume: 0.22,
    );
    web_audio.playWebTone(
      frequencyHz: 620,
      durationMs: 65,
      waveType: 'triangle',
      volume: 0.20,
      delayMs: 70,
    );
  }

  void playDealChime({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.selectionClick();
    web_audio.playWebTone(
      frequencyHz: 523.25,
      durationMs: 95,
      waveType: 'sine',
      volume: 0.20,
    );
    web_audio.playWebTone(
      frequencyHz: 659.25,
      durationMs: 140,
      waveType: 'sine',
      volume: 0.22,
      delayMs: 85,
    );
  }

  void playAuctionTap({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
    web_audio.playWebTone(
      frequencyHz: 540,
      durationMs: 80,
      waveType: 'triangle',
      volume: 0.20,
    );
  }

  void playAlert({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.heavyImpact();
    web_audio.playWebTone(
      frequencyHz: 260,
      durationMs: 160,
      waveType: 'sawtooth',
      volume: 0.14,
    );
  }

  void playStepTick({required bool enabled}) {
    if (!enabled) return;
    web_audio.playWebTone(
      frequencyHz: 340,
      durationMs: 32,
      waveType: 'sine',
      volume: 0.11,
    );
  }

  void playBuildHammer({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
    web_audio.playWebTone(
      frequencyHz: 392,
      durationMs: 65,
      waveType: 'triangle',
      volume: 0.22,
    );
    web_audio.playWebTone(
      frequencyHz: 587.33,
      durationMs: 110,
      waveType: 'triangle',
      volume: 0.22,
      delayMs: 75,
    );
  }

  void playMonopolyFanfare({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
    const notes = <double>[523.25, 659.25, 783.99, 1046.50];
    for (var i = 0; i < notes.length; i++) {
      web_audio.playWebTone(
        frequencyHz: notes[i],
        durationMs: i == notes.length - 1 ? 220 : 100,
        waveType: 'triangle',
        volume: 0.22,
        delayMs: i * 85,
      );
    }
  }

  void playVictoryFanfare({required bool enabled}) {
    if (!enabled) return;
    HapticFeedback.heavyImpact();
    const notes = <double>[523.25, 659.25, 783.99, 1046.50, 1318.51];
    for (var i = 0; i < notes.length; i++) {
      web_audio.playWebTone(
        frequencyHz: notes[i],
        durationMs: i == notes.length - 1 ? 340 : 115,
        waveType: 'sine',
        volume: 0.24,
        delayMs: i * 105,
      );
    }
  }
}
