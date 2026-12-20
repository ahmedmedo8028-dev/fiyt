import '../../../core/calc/calc.dart';

/// Plain-language text for a guardrail warning (shown, never enforced).
String guardrailMessage(GuardrailWarning w) => switch (w.kind) {
      GuardrailKind.belowBmrFraction =>
        'Below 85% of your BMR. This can hurt energy, recovery and muscle.',
      GuardrailKind.belowAbsoluteMinimum =>
        'Below the general minimum of ${w.limit.round()} kcal per day.',
      GuardrailKind.deficitTooLarge =>
        'A ${(w.value * 100).round()}% deficit is steep. Up to '
            '${(w.limit * 100).round()}% is easier to sustain.',
      GuardrailKind.weeklyLossTooFast =>
        'Estimated loss of ${(w.value * 100).toStringAsFixed(1)}% of body '
            'weight per week is fast and may cost muscle.',
    };
