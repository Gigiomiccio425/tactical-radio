import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<RadioController>(
      builder: (context, controller, _) {
        final notice = controller.notice;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: notice == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(notice),
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                  padding: const EdgeInsets.fromLTRB(11, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: TacColors.amber.withValues(alpha: 0.06),
                    border: Border.all(color: TacColors.amber.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 15, color: TacColors.amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          notice,
                          style: TacType.body(size: 11.5, color: TacColors.text),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: controller.clearNotice,
                        icon: const Icon(Icons.close_rounded, size: 15),
                        color: TacColors.muted,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
