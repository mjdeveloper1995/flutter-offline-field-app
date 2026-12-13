import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Stores photos and signatures on the device until they are uploaded.
abstract class FileStore {
  Future<String> save(Uint8List bytes, {String ext = 'jpg'});
  Future<Uint8List> read(String id);
  ImageProvider image(String id);
}

class DiskFileStore implements FileStore {
  DiskFileStore(this.dir);
  final Directory dir;
  static const _uuid = Uuid();

  @override
  Future<String> save(Uint8List bytes, {String ext = 'jpg'}) async {
    final id = '${_uuid.v4()}.$ext';
    await dir.create(recursive: true);
    await File(p.join(dir.path, id)).writeAsBytes(bytes, flush: true);
    return id;
  }

  @override
  Future<Uint8List> read(String id) => File(p.join(dir.path, id)).readAsBytes();

  @override
  ImageProvider image(String id) => FileImage(File(p.join(dir.path, id)));
}

/// For tests and screenshots.
class MemoryFileStore implements FileStore {
  final files = <String, Uint8List>{};
  var _next = 0;

  @override
  Future<String> save(Uint8List bytes, {String ext = 'jpg'}) async {
    final id = 'file${_next++}.$ext';
    files[id] = bytes;
    return id;
  }

  @override
  Future<Uint8List> read(String id) async {
    final bytes = files[id];
    if (bytes == null) throw FileSystemException('missing', id);
    return bytes;
  }

  @override
  ImageProvider image(String id) => MemoryImage(files[id]!);
}
