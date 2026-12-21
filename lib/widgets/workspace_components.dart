import 'package:flutter/material.dart';

import '../theme/clavis_theme.dart';

class WorkspaceHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;

  const WorkspaceHeader(this.title, {super.key, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: ClavisTheme.text1,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class WorkspaceEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final List<Widget> actions;

  const WorkspaceEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 30, color: ClavisTheme.text2),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                textAlign: TextAlign.center,
                style: ClavisTheme.bodyMuted.copyWith(height: 1.45),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class WorkspaceTool extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool selected;

  const WorkspaceTool({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(icon, size: 17),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(32),
        minimumSize: const Size.square(32),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const RoundedRectangleBorder(borderRadius: ClavisTheme.radiusSm),
        foregroundColor: selected ? ClavisTheme.sidebar : ClavisTheme.fg,
        backgroundColor: selected ? ClavisTheme.fg : Colors.transparent,
        hoverColor: ClavisTheme.text3.withValues(alpha: 0.12),
      ),
    );
  }
}
