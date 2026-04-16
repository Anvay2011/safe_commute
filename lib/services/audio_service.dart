import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'api_service.dart';

class AudioService {
  final AudioRecorder _recorder = AudioRecorder();

  Future<bool> recordAndUploadOneChunk({
    required String sessionId,
    Duration chunkDuration = const Duration(seconds: 60),
  }) async {
    final Directory tempDir = await getTemporaryDirectory();
    final int now = DateTime.now().millisecondsSinceEpoch;
    final String path = '${tempDir.path}/safecommute_${sessionId}_$now.aac';
    final File file = File(path);

    try {
      if (!await _recorder.hasPermission()) {
        return false;
      }
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );
      await Future<void>.delayed(chunkDuration);
      await _recorder.stop();
      if (!await file.exists()) {
        return false;
      }
      final bool ok = await ApiService.uploadAudioChunk(
        sessionId: sessionId,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        file: file,
      );
      if (ok && await file.exists()) {
        await file.delete();
      }
      return ok;
    } catch (e) {
      try {
        await _recorder.stop();
      } catch (_) {}
      return false;
    }
  }

  Future<void> dispose() async {
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }
    await _recorder.dispose();
  }
}
