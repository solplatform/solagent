import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_provider.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/theme/locale_provider.dart';
import 'package:sol_agent/l10n/app_localizations.dart';

/// Экран настроек — логичная структура:
/// 1. Статус подключения
/// 2. Настройка API (провайдер, ключ, модель, домен)
/// 3. Настройки приложения (тема, язык)
/// 4. Кнопка перехода в чат
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _domainController;
  late final TextEditingController _modelController;
  late final TextEditingController _gigachatClientIdController;
  late final TextEditingController _gigachatClientSecretController;
  bool _obscureApiKey = true;
  bool _useRetrieval = true;
  bool _isDirty = false;
  bool _isSaving = false;
  bool _isTesting = false;
  String? _previousProviderId;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _apiKeyController = TextEditingController(text: settings.apiKey);
    _domainController = TextEditingController(text: settings.domain);
    _modelController = TextEditingController(text: settings.model);

    // Для GigaChat: plain clientId:clientSecret из хранилища → два поля
    // (backward compat: если base64 — декодируем)
    if (settings.provider.id == 'gigachat') {
      String plainKey = settings.apiKey.trim();
      // Пробуем декодировать из base64 (backward compat)
      try {
        final decoded = utf8.decode(base64Decode(plainKey));
        final parts = decoded.split(':');
        if (parts.length == 2) {
          plainKey = decoded;
        }
      } on Exception {
        // Уже plain — оставляем как есть
      }
      final parts = plainKey.split(':');
      final clientId = parts.isNotEmpty ? parts[0] : '';
      final clientSecret = parts.length > 1 ? parts.sublist(1).join(':') : '';
      _gigachatClientIdController = TextEditingController(text: clientId);
      _gigachatClientSecretController = TextEditingController(text: clientSecret);
    } else {
      _gigachatClientIdController = TextEditingController();
      _gigachatClientSecretController = TextEditingController();
    }
    _useRetrieval = settings.useRetrieval;

    _apiKeyController.addListener(_markDirty);
    _domainController.addListener(_markDirty);
    _modelController.addListener(_markDirty);
    _gigachatClientIdController.addListener(_markDirty);
    _gigachatClientSecretController.addListener(_markDirty);

    // Запоминаем текущий провайдер, чтобы не триггерить fetch при инициализации
    _previousProviderId = settings.provider.id;
  }

  void _markDirty() {
    if (!_isDirty) setState(() => _isDirty = true);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _domainController.dispose();
    _modelController.dispose();
    _gigachatClientIdController.dispose();
    _gigachatClientSecretController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    setState(() => _isSaving = true);
    try {
      final settings = ref.read(settingsProvider);
      String apiKeyToSave;

      if (settings.provider.id == 'gigachat') {
        final clientId = _gigachatClientIdController.text.trim();
        final clientSecret = _gigachatClientSecretController.text.trim();
        if (clientId.isEmpty || clientSecret.isEmpty) {
          throw const FormatException('Введите Client ID и Client Secret');
        }
        // Храним plain clientId:clientSecret — base64 нужен только для OAuth
        apiKeyToSave = '$clientId:$clientSecret';
      } else {
        apiKeyToSave = _apiKeyController.text.trim();
      }

      await ref.read(settingsProvider.notifier).saveSettings(
        apiKey: apiKeyToSave,
        provider: settings.provider,
        model: _modelController.text.trim(),
        domain: _domainController.text.trim(),
        useRetrieval: _useRetrieval,
        themeMode: settings.themeMode,
        locale: ref.read(localeProvider) ?? const Locale('en'),
      );
      setState(() => _isDirty = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t('saved')),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() => _isTesting = true);

    try {
      final notifier = ref.read(settingsProvider.notifier);
      final success = await notifier.testConnection();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? _t('connection_ok') : _t('connection_failed')),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  String _t(String key) {
    return switch (key) {
      'vpn_warning' => 'Possible VPN disconnect. Some providers are unavailable from Russia.',
      'fetching_models' => 'Loading models...',
      'no_models' => 'No models available',
      _ => key,
    };
  }

  String _getApiKeyHint(String providerId) {
    return switch (providerId) {
      'gigachat' =>
        'Вставьте Client ID и Client Secret из developers.sber.ru в отдельные поля ниже',
      'openai' => 'sk-...',
      'deepseek' => 'sk-...',
      'grok' => 'xai-...',
      'openrouter' => 'sk-or-...',
      _ => 'Введите API ключ',
    };
  }

  @override
  Widget build(BuildContext context) {
    // Смотрим только то, что нужно для UI
    final models = ref.watch(settingsProvider.select((s) => s.models));
    final modelsLoading = ref.watch(settingsProvider.select((s) => s.modelsLoading));
    final modelsLoadFailed = ref.watch(settingsProvider.select((s) => s.modelsLoadFailed));
    final oauthError = ref.watch(settingsProvider.select((s) => s.oauthError));
    final currentProvider = ref.watch(settingsProvider.select((s) => s.provider));
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final theme = Theme.of(context);

    final isConfigured = _apiKeyController.text.trim().isNotEmpty &&
        _modelController.text.trim().isNotEmpty;
    final l10n = AppLocalizations.of(context)!;

    // Effective backend URL — read-only display
    final effectiveBackendUrl = kDebugMode
        ? 'https://dev.solplatform.pro'
        : 'https://api.solplatform.pro';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Статус подключения
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isConfigured
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  isConfigured ? Icons.check_circle : Icons.warning_amber_rounded,
                  color: isConfigured
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isConfigured ? l10n.api_configured : l10n.api_not_configured,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isConfigured
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isConfigured
                            ? l10n.ready_to_chat
                            : l10n.configure_first,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isConfigured
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // API Configuration
          Text(
            l10n.api_configuration,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // Провайдер
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outline),
              borderRadius: BorderRadius.circular(12),
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: currentProvider.id,
                isExpanded: true,
                icon: const Icon(Icons.arrow_drop_down),
                items: [
                  ...builtInPresets.map((preset) {
                    final icon = preset.verified
                        ? const Icon(Icons.check_circle, size: 20, color: Colors.green)
                        : const Icon(Icons.warning_amber, size: 20, color: Colors.orange);
                    return DropdownMenuItem(
                      value: preset.id,
                      child: Row(
                        children: [
                          icon,
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(preset.displayName),
                          ),
                        ],
                      ),
                    );
                  }),
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Padding(
                      padding: EdgeInsets.zero,
                      child: Divider(height: 1),
                    ),
                  ),
                  const DropdownMenuItem<String>(
                    value: '__custom__',
                    child: Row(
                      children: [
                        Icon(Icons.add_circle_outline, size: 20, color: Colors.blue),
                        SizedBox(width: 8),
                        Text('Custom', style: TextStyle(color: Colors.blue)),
                      ],
                    ),
                  ),
                ],
                onChanged: (value) async {
                  if (value == null) return;

                  if (value == '__custom__') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Custom provider form - TODO')),
                    );
                    return;
                  }

                  // Не вызываем fetch, если провайдер не изменился
                  if (value == _previousProviderId) return;

                  final notifier = ref.read(settingsProvider.notifier);
                  String apiKey;
                  if (value == 'gigachat') {
                    final clientId = _gigachatClientIdController.text.trim();
                    final clientSecret = _gigachatClientSecretController.text.trim();
                    apiKey = '$clientId:$clientSecret';
                  } else {
                    apiKey = _apiKeyController.text.trim();
                  }

                  final preset = builtInPresets.firstWhere(
                    (p) => p.id == value,
                    orElse: () => builtInPresets[0],
                  );

                  await notifier.fetchAndSetProvider(preset, apiKey: apiKey);
                  _previousProviderId = value;
                },
              ),
            ),
          ),
          const SizedBox(height: 12),

          // API Key — для GigaChat два поля, для остальных одно
          if (currentProvider.id == 'gigachat') ...[
            TextField(
              controller: _gigachatClientIdController,
              decoration: InputDecoration(
                labelText: 'Client ID',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.fingerprint),
                hintText: 'MDE5ZDM4... (из developers.sber.ru)',
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _gigachatClientSecretController,
              obscureText: _obscureApiKey,
              decoration: InputDecoration(
                labelText: 'Client Secret',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key),
                hintText: 'b831087d-... (из developers.sber.ru)',
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(
                    () => _obscureApiKey = !_obscureApiKey,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Каждое значение вводится в своё поле — не склеивайте и не кодируйте',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureApiKey,
              decoration: InputDecoration(
                labelText: l10n.api_key,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key),
                hintText: _getApiKeyHint(currentProvider.id),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(
                    () => _obscureApiKey = !_obscureApiKey,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Model
          TextField(
            controller: _modelController,
            decoration: InputDecoration(
              labelText: l10n.model,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.auto_awesome),
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest,
              suffixIcon: modelsLoading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
            ),
          ),
          if (models.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: models.take(8).map((m) {
                return ActionChip(
                  label: Text(m, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _modelController.text = m;
                    _markDirty();
                  },
                );
              }).toList(),
            ),
          ],
          if (modelsLoadFailed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Не удалось загрузить модели',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                  if (oauthError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        oauthError!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ),

          const SizedBox(height: 12),

          // Domain
          TextField(
            controller: _domainController,
            decoration: InputDecoration(
              labelText: l10n.domain,
              hintText: l10n.domain_hint,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.domain),
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 12),

          // Effective backend URL (read-only)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outline),
              borderRadius: BorderRadius.circular(12),
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_outlined, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.backend_effective_url,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        effectiveBackendUrl,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: kDebugMode
                        ? theme.colorScheme.secondaryContainer
                        : theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    kDebugMode ? l10n.backend_mode_debug : l10n.backend_mode_release,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: kDebugMode
                          ? theme.colorScheme.onSecondaryContainer
                          : theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Retrieval toggle
          Row(
            children: [
              const Icon(Icons.search, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.use_retrieval,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      l10n.use_retrieval_hint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _useRetrieval,
                onChanged: (value) {
                  setState(() => _useRetrieval = value);
                  _markDirty();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Кнопки
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: (_isDirty && !_isSaving) ? _saveSettings : null,
                  icon: _isSaving
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(l10n.save),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isTesting ? null : _testConnection,
                  icon: _isTesting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi),
                  label: Text(l10n.test_connection),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // App Preferences
          Text(
            l10n.app_preferences,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // Тема
          Row(
            children: [
              const Icon(Icons.palette, size: 20),
              const SizedBox(width: 12),
              Text(
                '${l10n.theme}: ${_themeModeLabel(themeMode, l10n)}',
                style: theme.textTheme.bodyMedium,
              ),
              const Spacer(),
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
          const SizedBox(height: 8),

          // Язык — кнопки всегда показывают текущий locale из localeProvider
          Row(
            children: [
              const Icon(Icons.language, size: 20),
              const SizedBox(width: 12),
              Text(
                '${l10n.language}: ${(locale?.languageCode ?? 'system').toUpperCase()}',
                style: theme.textTheme.bodyMedium,
              ),
              const Spacer(),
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
          const SizedBox(height: 24),

          // Кнопка чата
          FilledButton.icon(
            onPressed: isConfigured ? () => context.go('/') : null,
            icon: const Icon(Icons.chat),
            label: Text(isConfigured ? l10n.go_to_chat : l10n.chat_unavailable),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: isConfigured
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _themeModeLabel(ThemeMode mode, AppLocalizations l10n) {
    switch (mode) {
      case ThemeMode.system: return l10n.theme_system;
      case ThemeMode.light: return l10n.theme_light;
      case ThemeMode.dark: return l10n.theme_dark;
    }
  }
}
