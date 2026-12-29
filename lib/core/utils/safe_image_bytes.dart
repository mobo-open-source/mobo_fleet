import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Returns [bytes] only if they're plausibly valid, decodable image data.
///
/// `null`/empty bytes, or ones suspiciously shorter than any real photo could
/// be, are rejected instead of being handed to [MemoryImage]/[Image.memory].
/// Odoo's `image_1920`/`avatar_128`-style fields return `false` (not simply
/// absent) when unset, and a stale/truncated sync can leave a few garbage
/// bytes behind either way — both read as "non-null" to a bare `!= null`
/// check, but neither decodes as an image. Left unguarded, the native image
/// decoder throws an uncaught "Invalid image data" exception for every frame
/// it's asked to redraw, which is exactly the noisy, repeating
/// `Exception caught by image resource service` log this call is meant to
/// prevent.
Uint8List? safeImageBytes(Uint8List? bytes, {int minBytes = 500}) {
  if (bytes == null || bytes.length < minBytes) return null;
  return bytes;
}

/// [safeImageBytes], wrapped straight into the [ImageProvider] callers
/// actually want (e.g. `CircleAvatar.backgroundImage`).
ImageProvider? safeMemoryImage(Uint8List? bytes, {int minBytes = 500}) {
  final safe = safeImageBytes(bytes, minBytes: minBytes);
  return safe == null ? null : MemoryImage(safe);
}
