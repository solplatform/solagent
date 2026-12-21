import 'installer_step_status.dart';

/// Runtime-состояние выполнения одного шага (логи, ошибки, LLM-fix, retries).
class InstallerStepProgress {
  final InstallerStepStatus status;
  final String outputLog;
  final String? llmFixInfo;
  final String? error;
  final Map<String, int> retryCounts;

  const InstallerStepProgress({
    this.status = InstallerStepStatus.pending,
    this.outputLog = '',
    this.llmFixInfo,
    this.error,
    this.retryCounts = const {},
  });

  InstallerStepProgress copyWith({
    InstallerStepStatus? status,
    String? outputLog,
    String? llmFixInfo,
    bool clearLlmFixInfo = false,
    String? error,
    bool clearError = false,
    Map<String, int>? retryCounts,
  }) {
    return InstallerStepProgress(
      status: status ?? this.status,
      outputLog: outputLog ?? this.outputLog,
      llmFixInfo: clearLlmFixInfo ? null : (llmFixInfo ?? this.llmFixInfo),
      error: clearError ? null : (error ?? this.error),
      retryCounts: retryCounts ?? this.retryCounts,
    );
  }
}
