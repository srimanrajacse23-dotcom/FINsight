import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/landscape_card.dart';
import '../widgets/fin_motion.dart';
import '../../core/models/finsight_profile.dart';
import '../../finance/domain/work.dart';
import '../../mock_data/mock_profiles.dart';

class MobileDock extends StatelessWidget {
  const MobileDock({
    super.key,
    required this.index,
    required this.destinations,
    required this.onSelect,
  });
  final int index;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320);
    final compact = MediaQuery.sizeOf(context).width < 370;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(compact ? 4 : 10, 0, compact ? 4 : 10, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1605372C),
              blurRadius: 20,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(
                      -1 + 2 * index / (destinations.length - 1),
                      0,
                    ),
                    curve: Curves.easeInOutCubicEmphasized,
                    duration: duration,
                    child: FractionallySizedBox(
                      widthFactor: 1 / destinations.length,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer,
                                Color.alphaBlend(
                                  Theme.of(context).colorScheme.primary
                                      .withValues(alpha: .09),
                                  Theme.of(context)
                                      .colorScheme
                                      .secondaryContainer,
                                ),
                              ],
                            ),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: .12),
                            ),
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              NavigationBar(
                height: 70,
                backgroundColor: Colors.transparent,
                indicatorColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                animationDuration: duration,
                selectedIndex: index,
                onDestinationSelected: (value) {
                  if (value != index) HapticFeedback.selectionClick();
                  onSelect(value);
                },
                destinations: destinations,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<ProfileType?> chooseWorkspace(
  BuildContext context,
  ProfileType active,
) => showModalBottomSheet<ProfileType>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Switch profile',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 16),
          for (final (index, item) in MockProfiles.all.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ActionEntrance(
                index,
                child: FinPress(
                  child: LandscapeCard(
                    item.type,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () {
                          if (item.type != active) {
                            HapticFeedback.selectionClick();
                          }
                          Navigator.pop(context, item.type);
                        },
                        child: Semantics(
                          selected: item.type == active,
                          button: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    border: Border.all(color: Colors.white24),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    item.type == active
                                        ? Icons.check_circle_rounded
                                        : item.icon,
                                    color: item.type == active
                                        ? const Color(0xffffdd94)
                                        : Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.type.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        item.tagline,
                                        style: const TextStyle(
                                          color: Color(0xffe3f2ed),
                                          fontSize: 13,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 64),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    ),
  ),
);
