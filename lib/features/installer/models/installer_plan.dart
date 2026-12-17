import '../../../models/domain.dart';
import 'installer_step.dart';

/// План установки домена: домен, backend URL и шаги.
class InstallerPlan {
  final Domain domain;
  final String backendUrl;
  final List<InstallerStep> steps;

  const InstallerPlan({
    required this.domain,
    required this.backendUrl,
    required this.steps,
  });

  InstallerPlan copyWith({
    Domain? domain,
    String? backendUrl,
    List<InstallerStep>? steps,
  }) {
    return InstallerPlan(
      domain: domain ?? this.domain,
      backendUrl: backendUrl ?? this.backendUrl,
      steps: steps ?? this.steps,
    );
  }

  InstallerStep? findByStep(int step) {
    for (final s in steps) {
      if (s.step == step) return s;
    }
    return null;
  }

  InstallerPlan replaceStep(InstallerStep updated) {
    return copyWith(
      steps: steps
          .map((s) => s.step == updated.step ? updated : s)
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
        'domain': domain.toJson(),
        'backendUrl': backendUrl,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory InstallerPlan.fromJson(Map<String, dynamic> json) {
    final domainJson = json['domain'];
    if (domainJson is! Map<String, dynamic>) {
      throw const FormatException('InstallerPlan: missing domain');
    }
    return InstallerPlan(
      domain: Domain.fromJson(domainJson),
      backendUrl: json['backendUrl'] as String? ?? '',
      steps: (json['steps'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InstallerStep.fromJson)
          .toList(growable: false),
    );
  }
}
