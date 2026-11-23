import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The public Gemma 4 E2B `.litertlm` file (open point O5). Hosted on
/// Hugging Face (`litert-community/gemma-4-E2B-it-litert-lm`, not gated).
/// It holds model weights only, never user data.
class GemmaModelFile {
  static const String fileName = 'gemma-4-E2B-it.litertlm';
  static const String url =
      'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/$fileName';

  /// From the Hugging Face API (LFS oid) on 23 Nov 2026.
  static const int expectedBytes = 2588147712;
  static const String expectedSha256 =
      '181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c';

  final Future<Directory> Function() _baseDir;

  GemmaModelFile({Future<Directory> Function()? baseDir})
    : _baseDir = baseDir ?? getApplicationSupportDirectory;

  Future<File> file() async =>
      File(p.join((await _baseDir()).path, 'models', fileName));

  Future<File> _marker() async =>
      File(p.join((await _baseDir()).path, 'models', '$fileName.sha256ok'));

  /// Fast check used by the device check: right size and previously hashed.
  Future<bool> isVerified() async {
    try {
      final f = await file();
      final m = await _marker();
      if (!f.existsSync() || !m.existsSync()) return false;
      final len = f.lengthSync();
      return len == expectedBytes &&
          m.readAsStringSync().trim() == '$expectedSha256 $len';
    } catch (_) {
      return false;
    }
  }

  /// Hashes the file (off the UI isolate) and writes the marker on success.
  /// A mismatched file is deleted. Returns whether it verified.
  Future<bool> verify({String expected = expectedSha256}) async {
    final f = await file();
    if (!f.existsSync()) return false;
    final path = f.path;
    final digest = await Isolate.run(() async {
      final sink = _DigestSink();
      final input = sha256.startChunkedConversion(sink);
      await for (final chunk in File(path).openRead()) {
        input.add(chunk);
      }
      input.close();
      return sink.value.toString();
    });
    final m = await _marker();
    if (digest != expected) {
      if (m.existsSync()) m.deleteSync();
      f.deleteSync();
      return false;
    }
    m.writeAsStringSync('$expected ${f.lengthSync()}');
    return true;
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
