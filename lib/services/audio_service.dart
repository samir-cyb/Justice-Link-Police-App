import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'dart:developer' as developer;

class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal();

  AudioPlayer? _audioPlayer;
  bool _isPlaying = false;
  Timer? _loopTimer;

  Future<void> initialize() async {
    _audioPlayer = AudioPlayer();
    await _audioPlayer!.setReleaseMode(ReleaseMode.stop);
    developer.log('🔊 Audio service initialized');
  }

  /// Play emergency alarm continuously
  Future<void> playEmergencyAlarm() async {
    if (_isPlaying) return;

    developer.log('🚨 Playing emergency alarm');
    _isPlaying = true;

    try {
      // Loop the alarm
      await _audioPlayer!.play(AssetSource('sounds/emergency_alarm.mp3'));

      _loopTimer = Timer.periodic(const Duration(seconds: 4), (timer) async {
        if (!_isPlaying) {
          timer.cancel();
          return;
        }
        await _audioPlayer!.seek(Duration.zero);
        await _audioPlayer!.resume();
      });
    } catch (e) {
      developer.log('❌ Error playing alarm: $e');
    }
  }

  /// Stop alarm
  Future<void> stopAlarm() async {
    if (!_isPlaying) return;

    developer.log('✋ Stopping emergency alarm');
    _isPlaying = false;
    _loopTimer?.cancel();
    _loopTimer = null;
    await _audioPlayer?.stop();
  }

  bool get isPlaying => _isPlaying;

  void dispose() {
    _loopTimer?.cancel();
    _audioPlayer?.dispose();
    _audioPlayer = null;
  }
}