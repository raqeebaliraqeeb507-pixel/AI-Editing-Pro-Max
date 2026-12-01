import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/quota_repository.dart';
import 'models/timeline.dart';

enum AiTool { textToVideo, relight, removeBackground, autoCaptions }

extension AiToolWire on AiTool {
  String get wire => switch (this) {
        AiTool.textToVideo => 'text_to_video',
        AiTool.relight => 'relight',
        AiTool.removeBackground => 'remove_background',
        AiTool.autoCaptions => 'auto_captions',
      };
  String get title => switch (this) {
        AiTool.textToVideo => 'Text to video',
        AiTool.relight => 'Scene relighting',
        AiTool.removeBackground => 'Remove background',
        AiTool.autoCaptions => 'Auto captions',
      };
}

typedef CaptionSeg = ({int startMs, int endMs, String text});

class AiOutcome {
  final bool ok, needsPaywall;
  final String? message, filePath;
  final List<CaptionSeg> captions;
  const AiOutcome._(this.ok, this.needsPaywall, this.message, this.filePath, this.captions);
  factory AiOutcome.file(String path) => AiOutcome._(true, false, null, path, const []);
  factory AiOutcome.captions(List<CaptionSeg> c) => AiOutcome._(true, false, null, null, c);
  factory AiOutcome.paywall() => const AiOutcome._(false, true, null, null, []);
  factory AiOutcome.fail(String m) => AiOutcome._(false, false, m, null, const []);
}

/// Client side of the AI pipeline. Every run first spends one AI unit on the
/// server (VIP is never charged) and refunds it on any failure.
///
///  * [transcribe]  auto captions: extract audio on the phone, upload it, the
///                  `transcribe` edge function calls Whisper and returns timed text.
///  * [run]         text-to-video / relight / background removal: queued as an
///                  `ai_jobs` row for your GPU worker (see supabase/functions/ai-job).
class AiService {
  final SupabaseClient _db;
  final QuotaRepository _quota;
  AiService(this._db, this._quota);

  static String _sec(int ms) => (ms / 1000).toStringAsFixed(3);

  String _explain(Object e) {
    if (e is FunctionException) {
      if (e.status == 501) return 'This AI feature is not set up on the server yet.';
      if (e.status == 402) return 'No AI credit was available for this run.';
      return 'The AI service returned an error (${e.status}).';
    }
    return '$e'.replaceFirst('Exception: ', '');
  }

  // ------------------------------------------------------------ captions
  Future<AiOutcome> transcribe({
    required String projectId,
    required String sourcePath,
    required int inMs,
    required int outMs,
    void Function(String status)? onStatus,
  }) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return AiOutcome.fail('You are signed out. Restart the app and try again.');

    onStatus?.call('Checking your AI credits');
    final grant = await _quota.requestExport(projectId: projectId, kind: 'ai_generation');
    if (!grant.allowed) return AiOutcome.paywall();

    File? audio;
    try {
      onStatus?.call('Extracting audio');
      final dir = await getTemporaryDirectory();
      audio = File('${dir.path}/cap_${DateTime.now().millisecondsSinceEpoch}.m4a');
      final session = await FFmpegKit.executeWithArguments([
        '-y', '-ss', _sec(inMs), '-t', _sec(outMs - inMs), '-i', sourcePath,
        '-vn', '-ac', '1', '-ar', '16000', '-c:a', 'aac', '-b:a', '48k', audio.path,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode()) || !audio.existsSync()) {
        throw Exception('This clip has no audio to transcribe.');
      }
      if (await audio.length() > 24 * 1024 * 1024) {
        throw Exception('That clip is too long. Select a shorter one (under about an hour).');
      }

      onStatus?.call('Uploading audio');
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _db.storage.from('ai-input').upload(path, audio);

      onStatus?.call('Transcribing speech');
      final res = await _db.functions.invoke('transcribe', body: {
        'input_path': path,
        'export_id': grant.exportId,
      });
      final segs = ((res.data as Map)['segments'] as List? ?? const []);
      final out = <CaptionSeg>[];
      for (final s in segs) {
        out.addAll(_chunk((s['start_ms'] as num).round(), (s['end_ms'] as num).round(), (s['text'] as String).trim()));
      }
      if (out.isEmpty) throw Exception('No speech was found in this clip.');
      await _quota.completeExport(grant.exportId!, 'captions:${DateTime.now().millisecondsSinceEpoch}');
      return AiOutcome.captions(out);
    } catch (e) {
      if (grant.exportId != null) await _quota.refundExport(grant.exportId!);
      return AiOutcome.fail(_explain(e));
    } finally {
      try {
        await audio?.delete();
      } catch (_) {}
    }
  }

  /// Long sentences become several short on-screen captions (max ~6 words each).
  List<CaptionSeg> _chunk(int startMs, int endMs, String text, {int maxWords = 6}) {
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    if (words.length <= maxWords) return [(startMs: startMs, endMs: endMs, text: words.join(' '))];
    final parts = (words.length / maxWords).ceil();
    final per = (words.length / parts).ceil();
    final span = endMs - startMs;
    final out = <CaptionSeg>[];
    for (var i = 0; i < words.length; i += per) {
      final j = math.min(i + per, words.length);
      out.add((
        startMs: startMs + (span * i / words.length).round(),
        endMs: startMs + (span * j / words.length).round(),
        text: words.sublist(i, j).join(' '),
      ));
    }
    return out;
  }

  // ------------------------------------------------- queued (GPU) tools
  Future<AiOutcome> run({
    required AiTool tool,
    required String projectId,
    Map<String, dynamic> params = const {},
    String? sourcePath,
    void Function(String status)? onStatus,
  }) async {
    if (tool == AiTool.autoCaptions) {
      return AiOutcome.fail('Auto captions use transcribe(), not run().');
    }
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return AiOutcome.fail('You are signed out. Restart the app and try again.');

    onStatus?.call('Checking your AI credits');
    final grant = await _quota.requestExport(projectId: projectId, kind: 'ai_generation');
    if (!grant.allowed) return AiOutcome.paywall();

    try {
      String? inputPath;
      if (sourcePath != null) {
        onStatus?.call('Uploading media');
        final ext = sourcePath.contains('.') ? sourcePath.split('.').last : 'bin';
        inputPath = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
        await _db.storage.from('ai-input').upload(inputPath, File(sourcePath));
      }

      onStatus?.call('Starting ${tool.title.toLowerCase()}');
      final res = await _db.functions.invoke('ai-job', body: {
        'tool': tool.wire,
        'params': params,
        'input_path': inputPath,
        'export_id': grant.exportId,
      });
      final jobId = (res.data as Map)['job_id'] as String;

      Map<String, dynamic>? job;
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        final row = await _db.from('ai_jobs').select().eq('id', jobId).single();
        final status = row['status'] as String;
        onStatus?.call(status == 'queued' ? 'Waiting in queue' : 'AI is working');
        if (status == 'done' || status == 'failed') {
          job = Map<String, dynamic>.from(row);
          break;
        }
      }
      if (job == null) throw Exception('The AI job took too long.');
      if (job['status'] == 'failed') throw Exception(job['error'] ?? 'The AI job failed.');

      onStatus?.call('Downloading result');
      final path = job['result_path'] as String;
      final url = await _db.storage.from('ai-output').createSignedUrl(path, 600);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/ai_${tool.wire}_${DateTime.now().millisecondsSinceEpoch}.mp4');
      final client = HttpClient();
      final resp = await (await client.getUrl(Uri.parse(url))).close();
      if (resp.statusCode != 200) throw Exception('Could not download the result.');
      await resp.pipe(file.openWrite());
      client.close();
      await _quota.completeExport(grant.exportId!, path);
      return AiOutcome.file(file.path);
    } catch (e) {
      if (grant.exportId != null) await _quota.refundExport(grant.exportId!);
      return AiOutcome.fail(_explain(e));
    }
  }
}
