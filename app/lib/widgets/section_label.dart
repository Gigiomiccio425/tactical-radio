import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 10, height: 1, color: TacColors.primaryDim),
        const SizedBox(width: 8),
        Text(text.toUpperCase(), style: TacType.label()),
        const SizedBox(width: 10),
        const Expanded(child: Divider(height: 1, color: TacColors.line)),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}
