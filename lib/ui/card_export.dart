import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../platform/browser_files.dart';
import '../platform/host.dart';
import '../services/language.dart';

/// A shown card (a Wrap card, a lyric card) as a PNG, at [pixelRatio] times its size.
Future<Uint8List> renderCard(GlobalKey key, {double pixelRatio = 3}) async {
  final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) throw StateError('card not on screen');
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final ByteData? data;
  try {
    data = await image.toByteData(format: ui.ImageByteFormat.png);
  } finally {
    image.dispose();
  }
  final bytes = data?.buffer.asUint8List();
  if (bytes == null) throw StateError('no image');
  return bytes;
}

const _galleryChannel = MethodChannel('riflay/gallery');

/// Saves a card (poster, Wrap card, lyric card) to the device's Gallery (`Pictures/Riflay` on Android via
/// MediaStore, `Pictures/Riflay` or Downloads on desktop, browser downloads on web); returns the saved label
/// or null if it failed.
Future<String?> saveCard(
  BuildContext context,
  Future<Uint8List> Function() render,
  String fileName, {
  bool quiet = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final bytes = await render();
    if (BrowserFiles.available) {
      BrowserFiles.save(bytes, fileName, mime: _mimeFor(fileName));
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(fileName))));
      return fileName;
    }
    if (Host.isAndroid) {
      try {
        final saved = await _galleryChannel.invokeMethod<String>('saveImage', {'bytes': bytes, 'name': fileName});
        if (saved != null && saved.isNotEmpty) {
          if (!quiet) messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(saved))));
          return saved;
        }
      } on MissingPluginException {
        // Fallback for unit/widget tests without Android native channel.
      }
    }
    final dir = await _preferredSaveDir();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    if (!quiet) messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(p.basename(file.path)))));
    return p.basename(file.path);
  } catch (e) {
    debugPrint('Saving a card failed: $e');
    messenger.showSnackBar(SnackBar(content: Text(tr.couldntSaveImage)));
    return null;
  }
}

Future<Directory> _preferredSaveDir() async {
  if (Host.isWindows || Host.isLinux || Host.isMacOS) {
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      final pictures = Directory(p.join(home, 'Pictures'));
      if (pictures.existsSync()) {
        final riflayDir = Directory(p.join(pictures.path, 'Riflay'));
        await riflayDir.create(recursive: true);
        return riflayDir;
      }
    }
  }
  return await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
}

String _mimeFor(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'image/png';
}

/// Saves an already-encoded MP4 video file to the device's Gallery (`Movies/Riflay` on Android via MediaStore,
/// `Videos/Riflay` or `Pictures/Riflay` on desktop).
Future<String?> saveVideoFile(
  BuildContext context,
  String filePath,
  String fileName, {
  bool quiet = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (Host.isAndroid) {
      try {
        final saved = await _galleryChannel.invokeMethod<String>('saveVideo', {'path': filePath, 'name': fileName});
        if (saved != null && saved.isNotEmpty) {
          if (!quiet) messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(saved))));
          return saved;
        }
      } on MissingPluginException {
        // Fallback for unit/widget tests without Android native channel.
      }
    }
    final dir = await _preferredSaveDir();
    final dest = File(p.join(dir.path, fileName));
    await File(filePath).copy(dest.path);
    if (!quiet) messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(p.basename(dest.path)))));
    return p.basename(dest.path);
  } catch (e) {
    debugPrint('Saving a video failed: $e');
    messenger.showSnackBar(SnackBar(content: Text(tr.couldntSaveImage)));
    return null;
  }
}

/// Opens the Android system share sheet for an existing file (such as an encoded MP4 video).
Future<bool> shareFile(
  BuildContext context,
  String filePath, {
  required String caption,
  required String subject,
  String? mime,
}) async {
  if (!Host.isAndroid) return false;
  try {
    final shown = await const MethodChannel('riflay/share').invokeMethod<bool>('share', {
      'text': caption,
      'subject': subject,
      'file': filePath,
      'mime': mime ?? _mimeFor(filePath),
    });
    return shown ?? false;
  } catch (e) {
    debugPrint('Sharing file failed: $e');
    return false;
  }
}

/// The phone's share sheet with a card and a caption. A computer has none: the card is saved and the caption
/// copied, to paste beside it.
Future<void> shareCard(
  BuildContext context,
  Future<Uint8List> Function() render,
  String fileName, {
  required String caption,
  required String subject,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (Host.isAndroid) {
    try {
      final bytes = await render();
      // The cache's shared/ folder: the one the share sheet may lend out (res/xml/update_file_paths.xml).
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'shared'))..createSync(recursive: true);
      final file = File(p.join(dir.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      final shown = await const MethodChannel('riflay/share')
          .invokeMethod<bool>('share', {'text': caption, 'subject': subject, 'file': file.path, 'mime': _mimeFor(fileName)});
      if (shown ?? false) return;
    } catch (e) {
      debugPrint('Sharing a card failed: $e');
    }
  }
  if (!context.mounted) return;
  final name = await saveCard(context, render, fileName, quiet: true);
  if (name == null) return;
  await Clipboard.setData(ClipboardData(text: caption));
  messenger.showSnackBar(SnackBar(content: Text(tr.savedCaptionCopied(name))));
}
