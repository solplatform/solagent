import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:sol_agent/l10n/app_localizations.dart';

import '../../features/update/app_update_dialog.dart';
import '../../services/app_update_service.dart';

/// Help / About screen explaining the app's work modes, RAG, tools, and HITL.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  static const _websiteUrl = 'https://solplatform.github.io/';

  Future<void> _openWebsite() async {
    final uri = Uri.tryParse(_websiteUrl);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint('[HelpScreen] failed to open $_websiteUrl: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.helpTitle),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              elevation: 0,
              color: theme.colorScheme.primaryContainer,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _openWebsite,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.public,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.helpWebsiteTitle,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.helpWebsiteDesc,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _websiteUrl,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.open_in_new,
                        size: 18,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const _UpdateCheckCard(),
            const SizedBox(height: 20),
            _Section(
              theme: theme,
              title: l10n.helpModesTitle,
              children: [
                _Subsection(
                  theme: theme,
                  icon: Icons.chat_bubble_outline,
                  title: l10n.helpModesLlmTitle,
                  body: l10n.helpModesLlmDesc,
                ),
                const SizedBox(height: 12),
                _Subsection(
                  theme: theme,
                  icon: Icons.dns,
                  title: l10n.helpModesServersTitle,
                  body: l10n.helpModesServersDesc,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              theme: theme,
              title: l10n.helpAddServerTitle,
              children: [
                _Subsection(
                  theme: theme,
                  icon: Icons.add_circle_outline,
                  title: '',
                  body: l10n.helpAddServerDesc,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              theme: theme,
              title: l10n.helpRagTitle,
              children: [
                _Subsection(
                  theme: theme,
                  icon: Icons.menu_book,
                  title: '',
                  body: l10n.helpRagDesc('Flexisip'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              theme: theme,
              title: l10n.helpToolsTitle,
              children: [
                _Subsection(
                  theme: theme,
                  icon: Icons.build_outlined,
                  title: '',
                  body: l10n.helpToolsDesc,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              theme: theme,
              title: l10n.helpTroubleshootingTitle,
              children: [
                _Subsection(
                  theme: theme,
                  icon: Icons.bolt_outlined,
                  title: '',
                  body: l10n.helpTroubleshootingLlm,
                ),
                const SizedBox(height: 8),
                _Subsection(
                  theme: theme,
                  icon: Icons.bolt_outlined,
                  title: '',
                  body: l10n.helpTroubleshootingRag,
                ),
                const SizedBox(height: 8),
                _Subsection(
                  theme: theme,
                  icon: Icons.bolt_outlined,
                  title: '',
                  body: l10n.helpTroubleshootingSsh,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Кнопка ручной проверки обновлений (force=true, 12-часовой интервал не учитывается).
class _UpdateCheckCard extends StatefulWidget {
  const _UpdateCheckCard();

  @override
  State<_UpdateCheckCard> createState() => _UpdateCheckCardState();
}

class _UpdateCheckCardState extends State<_UpdateCheckCard> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final result = await AppUpdateService.instance.check(force: true);
    if (!mounted) return;
    setState(() => _checking = false);
    if (result.status == AppUpdateStatus.updateAvailable) {
      await showAppUpdateAvailableDialog(context, result);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final message = switch (result.status) {
      AppUpdateStatus.storeManaged => l10n.appUpdateStoreManaged,
      AppUpdateStatus.upToDate => l10n.appUpdateUpToDate,
      AppUpdateStatus.failed => l10n.appUpdateFailed(result.error ?? ''),
      _ => l10n.appUpdateUpToDate,
    };
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Card(
      elevation: 0,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading:
            Icon(Icons.system_update_alt, color: theme.colorScheme.primary),
        title: Text(
          l10n.appUpdateCheckTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          _checking ? l10n.appUpdateChecking : l10n.appUpdateCheckDesc,
        ),
        trailing: _checking
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.chevron_right),
        onTap: _checking ? null : _check,
      ),
    );
  }
}

/// A collapsible section with a title and child widgets.
class _Section extends StatefulWidget {
  final ThemeData theme;
  final String title;
  final List<Widget> children;

  const _Section({
    required this.theme,
    required this.title,
    required this.children,
  });

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _expanded = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    // _expanded == true => animation must start at 1.0 so content is visible
    _controller.value = 1.0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _toggle,
          borderRadius: BorderRadius.circular(8),
          child: Row(
            children: [
              Icon(
                _expanded
                    ? Icons.keyboard_arrow_down
                    : Icons.keyboard_arrow_right,
                color: widget.theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                widget.title,
                style: widget.theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: widget.theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizeTransition(
          sizeFactor: _animation,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: widget.children,
          ),
        ),
      ],
    );
  }
}

/// A single subsection with an icon, title, and body text.
class _Subsection extends StatelessWidget {
  final ThemeData theme;
  final IconData icon;
  final String title;
  final String body;

  const _Subsection({
    required this.theme,
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty)
                SelectableText(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (title.isNotEmpty) const SizedBox(height: 2),
              SelectableText(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
