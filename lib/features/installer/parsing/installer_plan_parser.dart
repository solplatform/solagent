import '../../../domain_ops/parsing/plan_parser.dart';
import '../models/installer_step.dart';

/// Детерминированно строит шаги установщика из `00-plan.md`.
class InstallerPlanParser {
  final PlanParser _planParser;

  InstallerPlanParser([PlanParser? planParser])
      : _planParser = planParser ?? PlanParser();

  List<InstallerStep> parse(String planText) {
    return _planParser
        .parse(planText)
        .map(InstallerStep.fromParsed)
        .toList(growable: false);
  }
}
