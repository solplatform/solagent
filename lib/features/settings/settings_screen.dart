import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'settings_provider.dart';
import '../../services/llm_models_service.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/theme/locale_provider.dart';
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../data/llm_profile_store.dart';
import '../chat/rag_status_provider.dart';
import '../../models/domain.dart';
import '../../models/llm_profile.dart';
import 'package:sol_agent/l10n/app_localizations.dart';

// ============================================================
// TAB: General
// ============================================================

class _GeneralTab extends ConsumerStatefulWidget {
  const _GeneralTab();

  @override
  ConsumerState<_GeneralTab> createState() => _GeneralTabState();
}

class _GeneralTabState extends ConsumerState<_GeneralTab> {
  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Theme
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.palette, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      l10n.theme,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(value: ThemeMode.system, label: Text(l10n.theme_system)),
                    ButtonSegment(value: ThemeMode.light, label: Text(l10n.theme_light)),
                    ButtonSegment(value: ThemeMode.dark, label: Text(l10n.theme_dark)),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (s) {
                    ref.read(themeModeProvider.notifier).setThemeMode(s.first);
                  },
                  style: ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Language
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.language, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      l10n.language,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'system', label: Text(l10n.locale_system)),
                    ButtonSegment(value: 'en', label: Text(l10n.english)),
                    ButtonSegment(value: 'ru', label: Text(l10n.russian)),
                  ],
                  selected: {locale?.languageCode ?? 'system'},
                  onSelectionChanged: (s) {
                    final code = s.first;
                    if (code == 'system') {
                      ref.read(localeProvider.notifier).resetToSystem();
                    } else {
                      ref.read(localeProvider.notifier).setLocale(Locale(code));
                    }
                  },
                  style: ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// TAB: Domains
// ============================================================

class _DomainsTab extends ConsumerStatefulWidget {
  const _DomainsTab();

  @override
  ConsumerState<_DomainsTab> createState() => _DomainsTabState();
}

class _DomainsTabState extends ConsumerState<_DomainsTab> {
  String? _activeDomainId;
  Future<List<Domain>>? _domainsFuture;

  // Draft controllers for domain dialog (persist between opens during session)
  late TextEditingController _domainNameCtrl;
  late TextEditingController _domainValueCtrl;
  late TextEditingController _domainBackendUrlCtrl;
  String? _selectedProfileId;

  @override
  void initState() {
    super.initState();
    _domainNameCtrl = TextEditingController();
    _domainValueCtrl = TextEditingController();
    _domainBackendUrlCtrl = TextEditingController();
    _selectedProfileId = null;
    _domainsFuture = ref.read(domainStoreProvider).loadAll();
    _loadActiveDomainId();
  }

  void _refreshDomains() {
    if (!mounted) return;
    setState(() {
      _domainsFuture = ref.read(domainStoreProvider).loadAll();
    });
  }

  @override
  void dispose() {
    _domainNameCtrl.dispose();
    _domainValueCtrl.dispose();
    _domainBackendUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadActiveDomainId() async {
    final store = ref.read(activeDomainStoreProvider);
    final id = await store.getActiveDomainId();
    if (mounted) setState(() => _activeDomainId = id);
  }

  Future<void> _showDomainDialog({Domain? domain}) async {
    final l10n = AppLocalizations.of(context);
    final store = ref.read(domainStoreProvider);
    final llmStore = ref.read(llmProfileStoreProvider);

    final profiles = await llmStore.loadAll();

    // При создании нового — заполняем из черновика (который может быть пустым)
    // При редактировании — перезаписываем черновик значениями домена
    if (domain == null) {
      // New domain — draft persists, use what's already in controllers
    } else {
      // Editing existing domain — overwrite draft
      _domainNameCtrl.text = domain.name;
      _domainValueCtrl.text = domain.value;
      _domainBackendUrlCtrl.text = domain.backendUrl ?? '';
      _selectedProfileId = domain.llmProfileId;
    }

    final title = domain == null ? l10n.domainsAddTitle : l10n.domainsEditTitle;

    // ignore: use_build_context_synchronously
    await showDialog<void>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _domainNameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.domainsNameLabel,
                    hintText: l10n.domainsNameHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _domainValueCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.domainsValueLabel,
                    hintText: l10n.domainsValueHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (domain == null || !domain.isNoRag) ...[
                  TextField(
                    controller: _domainBackendUrlCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.backend_effective_url,
                      hintText: kDebugMode
                          ? 'https://dev.solplatform.pro'
                          : 'https://api.solplatform.pro',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                DropdownButtonFormField<String?>(
                  value: _selectedProfileId,
                  decoration: InputDecoration(
                    labelText: l10n.domainsLlmProfileLabel,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('—'),
                    ),
                    ...profiles.map((p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name),
                    )),
                  ],
                  onChanged: (v) => setState(() => _selectedProfileId = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                stdout.writeln('[Settings] Domain Cancel pressed, draft: name="${_domainNameCtrl.text}", value="${_domainValueCtrl.text}"');
                stderr.writeln('[Settings] Domain Cancel pressed, draft: name="${_domainNameCtrl.text}", value="${_domainValueCtrl.text}"');
                Navigator.pop(ctx);
              },
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () async {
                final name = _domainNameCtrl.text.trim();
                final value = _domainValueCtrl.text.trim();
                final isNoRag = domain?.isNoRag ?? false;
                final backendUrl = !isNoRag && _domainBackendUrlCtrl.text.trim().isNotEmpty
                    ? _domainBackendUrlCtrl.text.trim()
                    : null;
                if (name.isEmpty || value.isEmpty) return;

                stdout.writeln('[Settings] Domain Save pressed: name=$name, value=$value, backendUrl=$backendUrl, profileId=$_selectedProfileId');
                stderr.writeln('[Settings] Domain Save pressed: name=$name, value=$value, backendUrl=$backendUrl, profileId=$_selectedProfileId');

                try {
                  String? createdDomainId;
                  if (domain == null) {
                    final newDomain = Domain(
                      id: const Uuid().v4(),
                      name: name,
                      value: value,
                      llmProfileId: _selectedProfileId,
                      backendUrl: backendUrl,
                      createdAt: DateTime.now(),
                    );
                    stdout.writeln('[Settings] Saving new domain: ${newDomain.toJson()}');
                    stderr.writeln('[Settings] Saving new domain: ${newDomain.toJson()}');
                    await store.save(newDomain);
                    createdDomainId = newDomain.id;
                    stdout.writeln('[Settings] Domain saved successfully');
                    stderr.writeln('[Settings] Domain saved successfully');
                    // Don't reset draft — persist for next creation
                  } else {
                    final isNoRag = domain.isNoRag;
                    stdout.writeln('[Settings] Updating existing domain: ${domain.id}');
                    stderr.writeln('[Settings] Updating existing domain: ${domain.id}');
                    await store.save(domain.copyWith(
                      name: name,
                      value: value,
                      llmProfileId: _selectedProfileId,
                      backendUrl: !isNoRag && _domainBackendUrlCtrl.text.trim().isNotEmpty
                          ? _domainBackendUrlCtrl.text.trim()
                          : null,
                    ));
                    stdout.writeln('[Settings] Domain updated successfully');
                    stderr.writeln('[Settings] Domain updated successfully');
                    // Don't reset draft on edit — user may want to continue editing
                  }

                  // Авто-выбор активного домена, если он ещё не выбран.
                  if (createdDomainId != null) {
                    final currentActive = _activeDomainId ??
                        await ref
                            .read(activeDomainStoreProvider)
                            .getActiveDomainId();
                    if (currentActive == null) {
                      await _setActiveDomain(createdDomainId);
                    } else {
                      await ref.read(ragStatusProvider.notifier).load();
                      ref.read(settingsRevisionProvider.notifier).state++;
                    }
                  } else {
                    await ref.read(ragStatusProvider.notifier).load();
                    ref.read(settingsRevisionProvider.notifier).state++;
                  }
                  _refreshDomains();
                  if (mounted) {
                    // ignore: use_build_context_synchronously
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(ctx).showSnackBar( // ignore: use_build_context_synchronously
                      SnackBar(
                        content: Text(l10n.domainSaved),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e, st) {
                  stdout.writeln('[Settings] ERROR saving domain: $e');
                  stderr.writeln('[Settings] ERROR saving domain: $e');
                  stderr.writeln('[Settings] Stack trace: $st');
                  if (mounted) {
                    // ignore: use_build_context_synchronously
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('Save error: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );

    // Reload
    _loadActiveDomainId();
  }

  Future<void> _deleteDomain(Domain domain) async {
    final l10n = AppLocalizations.of(context);

    // Защищённые домены удалить нельзя
    if (domain.isNoRag) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Этот домен нельзя удалить'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final displayName = domain.isNoRag ? l10n.noRagDomainName : domain.name;
    final confirmed = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.delete),
        content: Text(l10n.domainsDeleteConfirm(displayName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.delete)),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final store = ref.read(domainStoreProvider);
      await store.delete(domain.id);
      if (_activeDomainId == domain.id) {
        final remaining = await store.loadAll();
        if (remaining.isNotEmpty) {
          // Авто-выбор следующего доступного домена (обычный важнее no-rag).
          final preferred = remaining.firstWhere(
            (d) => !d.isNoRag,
            orElse: () => remaining.first,
          );
          await _setActiveDomain(preferred.id);
        } else {
          final activeStore = ref.read(activeDomainStoreProvider);
          await activeStore.setActiveDomainId(null);
          ref.read(activeDomainStateProvider.notifier).state = null;
          await ref.read(ragStatusProvider.notifier).load();
          ref.read(settingsRevisionProvider.notifier).state++;
          if (mounted) setState(() => _activeDomainId = null);
        }
      } else {
        await ref.read(ragStatusProvider.notifier).load();
        ref.read(settingsRevisionProvider.notifier).state++;
      }
      _refreshDomains();
      _loadActiveDomainId();
    }
  }

  Future<void> _setActiveDomain(String domainId) async {
    final store = ref.read(activeDomainStoreProvider);
    await store.setActiveDomainId(domainId);
    // Обновляем reactive state, чтобы ragStatusProvider получил уведомление
    ref.read(activeDomainStateProvider.notifier).state = domainId;
    await ref.read(ragStatusProvider.notifier).load();
    ref.read(settingsRevisionProvider.notifier).state++;
    if (mounted) setState(() => _activeDomainId = domainId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Active domain info
        if (_activeDomainId != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l10n.domainsActiveLabel}: $_activeDomainId',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Domain list with FutureBuilder
        FutureBuilder<List<Domain>>(
          future: _domainsFuture,
          builder: (ctx, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }
            final domains = snapshot.data ?? [];
            if (domains.isEmpty) {
              return Column(
                children: [
                  const Icon(Icons.domain_outlined, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  Text(l10n.domainsNoDomains, style: theme.textTheme.bodyLarge),
                  Text(l10n.domainsNoDomainsHint, style: theme.textTheme.bodySmall),
                ],
              );
            }
            return Column(
              children: domains.map((d) {
                final isActive = _activeDomainId == d.id;
                final displayName = d.isNoRag ? l10n.noRagDomainName : d.name;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(displayName.isNotEmpty ? displayName[0].toUpperCase() : 'D'),
                    ),
                    title: Text(displayName),
                    subtitle: Text('${d.value}${d.llmProfileId != null ? ' → ${d.llmProfileId}' : ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isActive)
                          const Icon(Icons.check_circle, color: Colors.green),
                        PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'edit') _showDomainDialog(domain: d);
                            if (val == 'delete' && !d.isNoRag) _deleteDomain(d);
                            if (val == 'active') _setActiveDomain(d.id);
                          },
                          itemBuilder: (ctx) => [
                            PopupMenuItem(value: 'edit', child: Text(l10n.domainsEdit)),
                            PopupMenuItem(value: 'active', child: Text(l10n.domainsSetActive)),
                            if (!d.isNoRag)
                              PopupMenuItem(value: 'delete', child: Text(l10n.domainsDelete)),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => _showDomainDialog(domain: d),
                  ),
                );
              }).toList(),
            );
          },
        ),

        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _showDomainDialog(),
          icon: const Icon(Icons.add),
          label: Text(l10n.domainsAddButton),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ============================================================
// TAB: LLM Profiles
// ============================================================

class _LlmProfilesTab extends ConsumerStatefulWidget {
  const _LlmProfilesTab();

  @override
  ConsumerState<_LlmProfilesTab> createState() => _LlmProfilesTabState();
}

class _LlmProfilesTabState extends ConsumerState<_LlmProfilesTab> {
  bool _modelsRefreshing = false;

  // Сохраняем контроллеры между открытиями диалога
  late TextEditingController _nameCtrl;
  late TextEditingController _modelCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _clientIdCtrl;
  late TextEditingController _clientSecretCtrl;

  // Сохраняем выбранные значения между открытиями диалога
  String? _selectedProviderId;

  // Видимость секретных полей
  bool _apiKeyVisible = false;
  bool _clientSecretVisible = false;

  // Future для обновления списка после Save
  Future<List<LlmProfile>>? _profilesFuture;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _modelCtrl = TextEditingController();
    _apiKeyCtrl = TextEditingController();
    _clientIdCtrl = TextEditingController();
    _clientSecretCtrl = TextEditingController();
    _profilesFuture = ref.read(llmProfileStoreProvider).loadAll();
  }

  void _refreshProfiles() {
    setState(() {
      _profilesFuture = ref.read(llmProfileStoreProvider).loadAll();
    });
  }

  /// После сохранения LLM-профиля: авто-выбрать активный домен (если не выбран),
  /// привязать профиль к активному домену (если у домена нет профиля) и
  /// уведомить открытые экраны о смене настроек.
  Future<void> _syncProfileWithDomains(String profileId) async {
    try {
      final activeStore = ref.read(activeDomainStoreProvider);
      final domainStore = ref.read(domainStoreProvider);
      final domains = await domainStore.loadAll();
      if (domains.isNotEmpty) {
        var activeId = await activeStore.getActiveDomainId();
        if (activeId == null) {
          final preferred = domains.firstWhere(
            (d) => !d.isNoRag,
            orElse: () => domains.first,
          );
          activeId = preferred.id;
          await activeStore.setActiveDomainId(activeId);
          ref.read(activeDomainStateProvider.notifier).state = activeId;
        }
        final active = domains.firstWhere(
          (d) => d.id == activeId,
          orElse: () => domains.first,
        );
        if (active.llmProfileId == null) {
          await domainStore.save(active.copyWith(llmProfileId: profileId));
        }
      }
      await ref.read(ragStatusProvider.notifier).load();
      ref.read(settingsRevisionProvider.notifier).state++;
    } catch (e) {
      debugPrint('[Settings] profile/domain sync failed: $e');
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    _clientIdCtrl.dispose();
    _clientSecretCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FutureBuilder<List<LlmProfile>>(
          future: _profilesFuture,
          builder: (ctx, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }
            final profiles = snapshot.data ?? [];
            if (profiles.isEmpty) {
              return Column(
                children: [
                  const Icon(Icons.auto_awesome, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  Text(l10n.llmProfilesNoProfiles, style: theme.textTheme.bodyLarge),
                  Text(l10n.llmProfilesNoProfilesHint, style: theme.textTheme.bodySmall),
                ],
              );
            }
            return Column(
              children: profiles.map((p) {
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(p.name.isNotEmpty ? p.name[0].toUpperCase() : 'L'),
                    ),
                    title: Text(p.name),
                    subtitle: Text('${p.providerId} · ${p.model}'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (val) {
                        if (val == 'edit') _showProfileDialog(profile: p);
                        if (val == 'delete') _deleteProfile(p);
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(value: 'edit', child: Text(l10n.llmProfilesEdit)),
                        PopupMenuItem(value: 'delete', child: Text(l10n.llmProfilesDelete)),
                      ],
                    ),
                    onTap: () => _showProfileDialog(profile: p),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _showProfileDialog(),
          icon: const Icon(Icons.add),
          label: Text(l10n.llmProfilesAddButton),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _showProfileDialog({LlmProfile? profile}) async {
    stdout.writeln('[Settings] _showProfileDialog: profile=${profile?.name ?? '(new)'}');
    stderr.writeln('[Settings] _showProfileDialog: profile=${profile?.name ?? '(new)'}');
    final l10n = AppLocalizations.of(context);
    final store = ref.read(llmProfileStoreProvider);

    // При редактировании — перезаписываем черновик значениями профиля
    // При создании — оставляем черновик как есть
    if (profile != null) {
      _nameCtrl.text = profile.name;
      _modelCtrl.text = profile.model;
      _selectedProviderId = profile.providerId;
    }

    String? existingApiKey;
    if (profile != null) {
      existingApiKey = await store.getApiKey(profile.id);
    }
    if (existingApiKey != null && existingApiKey.isNotEmpty) {
      if (_selectedProviderId == 'gigachat') {
        final parts = existingApiKey.split(':');
        if (parts.length >= 2) {
          _clientIdCtrl.text = parts[0];
          _clientSecretCtrl.text = parts.sublist(1).join(':');
        }
      } else {
        _apiKeyCtrl.text = existingApiKey;
      }
    }

    final preset = builtInPresets.firstWhere(
      (p) => p.id == _selectedProviderId,
      orElse: () => builtInPresets.first,
    );
    List<String> availableModels = preset.availableModels ?? [preset.defaultModel];

    final title = profile == null ? l10n.llmProfilesAddTitle : l10n.llmProfilesEditTitle;

    await showDialog<void>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void onProviderChanged(String? val) {
            if (val != null) {
              setDialogState(() {
                _selectedProviderId = val;
                final p = builtInPresets.firstWhere(
                  (e) => e.id == val,
                  orElse: () => builtInPresets.first,
                );
                availableModels = p.availableModels ?? [p.defaultModel];
                _modelCtrl.text = p.defaultModel;
              });
            }
          }

          return AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.llmProfileNameLabel,
                      hintText: l10n.llmProfileNameHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _selectedProviderId,
                    decoration: InputDecoration(
                      labelText: l10n.llmProfileProviderLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: builtInPresets.map((p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.displayName),
                    )).toList(),
                    onChanged: onProviderChanged,
                  ),
                  const SizedBox(height: 12),
                  if (_selectedProviderId == 'gigachat') ...[
                    TextField(
                      controller: _clientIdCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.llmProfileGigaChatClientIdLabel,
                        border: const OutlineInputBorder(),
                        hintText: 'MDE5ZDM4...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _clientSecretCtrl,
                      obscureText: !_clientSecretVisible,
                      decoration: InputDecoration(
                        labelText: l10n.llmProfileGigaChatClientSecretLabel,
                        border: const OutlineInputBorder(),
                        hintText: 'b831087d...',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _clientSecretVisible ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setDialogState(() => _clientSecretVisible = !_clientSecretVisible),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.orange.shade700, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.llmProfileGigaChatModelWarning,
                              style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: _apiKeyCtrl,
                      obscureText: !_apiKeyVisible,
                      decoration: InputDecoration(
                        labelText: l10n.llmProfileApiKeyLabel,
                        hintText: l10n.llmProfileApiKeyHint,
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _apiKeyVisible ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setDialogState(() => _apiKeyVisible = !_apiKeyVisible),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _modelCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.llmProfileModelLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: TextButton(
                        onPressed: () async {
                          // Fetch models before opening dialog
                          if (_modelsRefreshing) return;
                          final effectiveApiKey =
                              _selectedProviderId == 'gigachat'
                                  ? '${_clientIdCtrl.text.trim()}:${_clientSecretCtrl.text.trim()}'
                                  : _apiKeyCtrl.text.trim();
                          if (effectiveApiKey.isEmpty &&
                              _selectedProviderId != 'openrouter') {
                            final l10n = AppLocalizations.of(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.refreshModelsNoKey),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }

                          setState(() => _modelsRefreshing = true);

                          try {
                            final models =
                                await LlmModelsService.fetchModels(
                              providerId: _selectedProviderId!,
                              apiKey: _selectedProviderId == 'openrouter'
                                  ? ''
                                  : effectiveApiKey,
                            );

                            setDialogState(() {
                              availableModels = models;
                              if (models.isNotEmpty &&
                                  !models.contains(_modelCtrl.text)) {
                                _modelCtrl.text = models.first;
                              }
                            });

                            if (mounted) {
                              final l10n = AppLocalizations.of(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '$l10n.refreshModelsLoading '
                                    '${models.length} models found',
                                  ),
                                  backgroundColor: Colors.green.shade700,
                                ),
                              );
                            }
                          } catch (e) {
                            stdout.writeln('[Settings] fetchModels ERROR: $e');
                            stderr.writeln('[Settings] fetchModels ERROR: $e');
                            if (mounted) {
                              final l10n = AppLocalizations.of(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      l10n.refreshModelsError(e.toString())),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          } finally {
                            if (mounted) {
                              setDialogState(
                                  () => _modelsRefreshing = false);
                            }
                          }

                          // Open model selector dialog
                          if (availableModels.isEmpty) return;
                          // ignore: use_build_context_synchronously
                          final selected = await _showModelSelectorDialog(
                            // ignore: use_build_context_synchronously
      context: context,
                            models: availableModels,
                            currentModel: _modelCtrl.text,
                            // ignore: use_build_context_synchronously
                            l10n: AppLocalizations.of(context),
                          );
                          if (selected != null && mounted) {
                            setDialogState(() => _modelCtrl.text = selected);
                          }
                        },
                        child: const Text('Выбрать'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  stdout.writeln('[Settings] LLM Profile Cancel pressed, draft: name="${_nameCtrl.text}", provider=$_selectedProviderId, model="${_modelCtrl.text}"');
                  stderr.writeln('[Settings] LLM Profile Cancel pressed, draft: name="${_nameCtrl.text}", provider=$_selectedProviderId, model="${_modelCtrl.text}"');
                  Navigator.pop(ctx);
                },
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () async {
                  final name = _nameCtrl.text.trim();
                  final model = _modelCtrl.text.trim();
                  if (name.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.llmProfileNameRequired),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                    return;
                  }
                  if (model.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.llmProfileModelRequired),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                    return;
                  }

                  String apiKey;
                  if (_selectedProviderId == 'gigachat') {
                    final clientId = _clientIdCtrl.text.trim();
                    final clientSecret = _clientSecretCtrl.text.trim();
                    if (clientId.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.llmProfileClientIdRequired),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                      return;
                    }
                    if (clientSecret.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.llmProfileClientSecretRequired),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                      return;
                    }
                    apiKey = '$clientId:$clientSecret';
                  } else {
                    apiKey = _apiKeyCtrl.text.trim();
                    if (apiKey.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.llmProfileApiKeyRequired),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                      return;
                    }
                  }

                  try {
                    final newProfile = LlmProfile(
                      id: profile?.id ?? const Uuid().v4(),
                      name: name,
                      providerId: _selectedProviderId!,
                      model: model,
                      createdAt: profile?.createdAt ?? DateTime.now(),
                    );

                    stdout.writeln('[Settings] Saving profile: ${newProfile.toJson()}');
                    stderr.writeln('[Settings] Saving profile: ${newProfile.toJson()}');
                    await store.save(newProfile);
                    stdout.writeln('[Settings] Profile saved, saving API key...');
                    stderr.writeln('[Settings] Profile saved, saving API key...');
                    await store.saveApiKey(newProfile.id, apiKey);
                    await _syncProfileWithDomains(newProfile.id);

                    if (mounted) {
                      // ignore: use_build_context_synchronously
                      Navigator.pop(ctx);
                      // ignore: use_build_context_synchronously
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(l10n.profileSaved),
                          backgroundColor: Colors.green,
                        ),
                      );
                      _refreshProfiles();
                    }
                  } catch (e, st) {
                    stdout.writeln('[Settings] ERROR saving profile: $e');
                    stderr.writeln('[Settings] ERROR saving profile: $e');
                    stderr.writeln('[Settings] Stack trace: $st');
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Save error: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Dialog для выбора модели из списка с поиском
  Future<String?> _showModelSelectorDialog({
    required BuildContext context,
    required List<String> models,
    required String currentModel,
    required AppLocalizations l10n,
  }) async {
    final searchCtrl = TextEditingController();
    String filter = '';

    return showDialog<String>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final filtered = filter.isEmpty
              ? models
              : models
                  .where((m) => m.toLowerCase().contains(filter.toLowerCase()))
                  .toList();

          return AlertDialog(
            title: Text(l10n.llmProfileModelLabel),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Поиск модели...',
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) {
                        filter = v;
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      Text(
                        'Не найдено',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      )
                    else
                    SizedBox(
                      height: 300,
                      child: ListView(
                        children: filtered.map((m) {
                          final isSelected = m == currentModel;
                          return ListTile(
                            title: Text(m),
                            trailing: isSelected
                                ? const Icon(Icons.check, color: Colors.green)
                                : null,
                            selected: isSelected,
                            onTap: () => Navigator.pop(ctx, m),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, currentModel),
                child: const Text('Готово'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteProfile(LlmProfile profile) async {
    final l10n = AppLocalizations.of(context);
    final domainStore = ref.read(domainStoreProvider);
    final allDomains = await domainStore.loadAll();
    final usedBy = allDomains
        .where((d) => d.llmProfileId == profile.id)
        .map((d) => d.name)
        .toList();

    String? confirmText;
    if (usedBy.isNotEmpty) {
      confirmText = l10n.llmProfilesDeleteInUse(usedBy.join(', '));
    }

    // ignore: use_build_context_synchronously
    final confirmed = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.delete),
        content: confirmText != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.llmProfilesDeleteConfirm(profile.name)),
                  const SizedBox(height: 8),
                  Text(confirmText, style: const TextStyle(color: Colors.orange)),
                ],
              )
            : Text(l10n.llmProfilesDeleteConfirm(profile.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.delete)),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final store = ref.read(llmProfileStoreProvider);
      await store.delete(profile.id);
      _refreshProfiles();
      await ref.read(ragStatusProvider.notifier).load();
      ref.read(settingsRevisionProvider.notifier).state++;
    }
  }
}

// ============================================================
// MAIN: SettingsScreen
// ============================================================

/// Экран настроек — три вкладки: General / Domains / LLM Profiles
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.settings),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
          bottom: TabBar(
            labelColor: theme.colorScheme.primary,
            tabs: [
              Tab(text: l10n.settingsTabGeneral),
              Tab(text: l10n.settingsTabDomains),
              Tab(text: l10n.settingsTabLlmProfiles),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _GeneralTab(),
            _DomainsTab(),
            _LlmProfilesTab(),
          ],
        ),
      ),
    );
  }
}
