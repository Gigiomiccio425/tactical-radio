import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.member,
    this.size = 40,
    this.showCallsign = false,
    this.onTap,
  });

  final Member member;
  final double size;
  final bool showCallsign;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = member.online ? member.status.color : TacColors.dim;
    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TacColors.surface2,
        border: Border.all(color: color.withValues(alpha: 0.75), width: 1.4),
        boxShadow: member.online
            ? [BoxShadow(color: color.withValues(alpha: 0.12), blurRadius: 12)]
            : null,
      ),
      child: Center(
        child: Text(
          initials(member.callsign),
          style: TacType.mono(
            size: size * 0.27,
            weight: FontWeight.w700,
            color: member.online ? TacColors.text : TacColors.muted,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: TacColors.bg, width: 2),
                  ),
                ),
              ),
              if (member.isDispatch)
                Positioned(
                  left: -4,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                    color: member.isCommander ? TacColors.amber : TacColors.blue,
                    child: Text(
                      member.isCommander ? 'CMD' : 'DSP',
                      style: TacType.mono(
                        size: 6,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (showCallsign) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: size + 24,
              child: Text(
                member.callsign,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TacType.mono(
                  size: 8.5,
                  color: member.online ? TacColors.text : TacColors.muted,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
