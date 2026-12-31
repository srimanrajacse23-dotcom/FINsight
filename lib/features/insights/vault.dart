import 'review_tools.dart';
import '../../shared/widgets/fin_feedback.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../finance/domain/centre.dart';
import '../../finance/domain/profile.dart';
import '../../finance/state/centre.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../personal/plan/policy_image.dart';

class VaultPanel extends ConsumerStatefulWidget {
  const VaultPanel(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<VaultPanel> createState() => _VaultState();
}

class _VaultState extends ConsumerState<VaultPanel> {
  bool busy = false;
  String? error;
  ProfileType get profile => widget.profile;

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? 'Choose a single PNG or JPEG up to 2 MB.'
              : 'Could not complete that request. Refresh before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Document image',
          extensions: ['png', 'jpg', 'jpeg'],
          uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
        ),
      ],
    );
    if (file == null) return;
    if (await file.length() > 2000000) throw const FormatException();
    final image = await file.readAsBytes();
    await validatePolicyImage(image);
    if (!mounted) return;
    String name = '';
    final label = await showDialog<String>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => StatefulBuilder(
        builder: (c, change) => AlertDialog(
          scrollable: true,
          title: const Text('Save document'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.memory(
                image,
                height: 140,
                cacheWidth: 360,
                excludeFromSemantics: true,
              ),
              TextField(
                autofocus: true,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Document title'),
                onChanged: (value) => change(() => name = value.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: name.isEmpty ? null : () => Navigator.pop(c, name),
              child: const Text('Save to vault'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || label == null) return;
    await ref.read(centreRepository).store(profile, label, image);
    if (mounted) ref.invalidate(vaultProvider(profile));
  }

  Future<void> view(VaultItem doc) async {
    final image = await ref.read(centreRepository).load(profile, doc.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(doc.title),
            actions: [
              IconButton(
                tooltip: heading(c, ProfileType.merchant),
                icon: const Icon(Icons.document_scanner_outlined),
                onPressed: () => Navigator.push(
                  c,
                  MaterialPageRoute(
                    builder: (_) => ReviewTools(profile, document: doc.id),
                  ),
                ),
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 6,
              child: Image.memory(image, semanticLabel: doc.title),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> remove(VaultItem doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Delete document?'),
        content: Text(
          '“${doc.title}” will be removed from this vault. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(centreRepository).remove(profile, doc.id);
    if (mounted) ref.invalidate(vaultProvider(profile));
  }

  @override
  Widget build(BuildContext context) {
    final provider = vaultProvider(profile);
    return FinsightSectionCard(
      title: 'Document vault',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text(
            'Private to this profile. Save up to 25 PNG or JPEG images, 2 MB each.',
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(error!, style: const TextStyle(color: AppColors.expense)),
          ref
              .watch(provider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Could not open vault · Retry'),
                ),
                data: (docs) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy || docs.length >= 25
                          ? null
                          : () => run(add),
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Add document'),
                    ),
                    if (docs.isEmpty) const Text('No documents saved here.'),
                    for (final doc in docs)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(doc.title),
                        subtitle: Text(doc.day),
                        onTap: busy ? null : () => run(() => view(doc)),
                        trailing: IconButton(
                          onPressed: busy ? null : () => run(() => remove(doc)),
                          tooltip: 'Delete ${doc.title}',
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
