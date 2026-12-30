import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../app/private_cache.dart';
import '../finance/domain/profile.dart';
import '../finance/domain/work.dart';

class AndroidProfile extends StatefulWidget {
  const AndroidProfile(this.id, {super.key});
  final String id;
  @override
  State<AndroidProfile> createState() => _AndroidProfileState();
}

class _AndroidProfileState extends State<AndroidProfile> {
  late final store = PrivateCache(widget.id, 'identity');
  String? photo;
  String profile = 'auto';
  bool busy = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await store.read();
      if (!mounted) return;
      setState(() {
        photo = data?['photo'];
        profile = data?['profile'] ?? 'auto';
        busy = false;
      });
    } catch (_) {
      error();
    }
  }

  void error() {
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to update these device settings.')),
    );
  }

  Future<void> update(String choice, String? image) async {
    setState(() => busy = true);
    if (!await store.save({'profile': choice, 'photo': ?image})) {
      error();
      return;
    }
    if (mounted) {
      setState(() {
        profile = choice;
        photo = image;
        busy = false;
      });
    }
  }

  Future<void> pick() async {
    setState(() => busy = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Photo',
            mimeTypes: ['image/png', 'image/jpeg'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 5000000) throw const FormatException();
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: 160,
        targetHeight: 160,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (mounted && bytes != null) {
            await update(profile, base64Encode(bytes.buffer.asUint8List()));
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      error();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    leading: CircleAvatar(
      backgroundImage: photo == null ? null : MemoryImage(base64Decode(photo!)),
      child: photo == null ? const Icon(Icons.person_outline) : null,
    ),
    title: const Text('Photo and start profile'),
    subtitle: const Text('Stored on this device only'),
    children: [
      Wrap(
        children: [
          TextButton(
            onPressed: busy ? null : pick,
            child: const Text('Choose photo'),
          ),
          if (photo != null)
            TextButton(
              onPressed: busy ? null : () => update(profile, null),
              child: const Text('Remove photo'),
            ),
        ],
      ),
      DropdownButtonFormField<String>(
        key: ValueKey(profile),
        initialValue: profile,
        decoration: const InputDecoration(labelText: 'Open after sign-in'),
        items: [
          const DropdownMenuItem(value: 'auto', child: Text('Default')),
          for (final p in ProfileType.values)
            DropdownMenuItem(value: p.name, child: Text(p.title)),
        ],
        onChanged: busy
            ? null
            : (v) {
                if (v != null) update(v, photo);
              },
      ),
    ],
  );
}
