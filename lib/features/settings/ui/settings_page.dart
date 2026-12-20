import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/calc/calc.dart';
import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../food/domain/meal_slot.dart';
import 'guardrail_text.dart';

/// Profile, daily targets (with guardrail warnings) and the meal list.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const _activityLabels = {
    ActivityLevel.sedentary: 'Sedentary (little or no exercise)',
    ActivityLevel.light: 'Light (1–3 days per week)',
    ActivityLevel.moderate: 'Moderate (3–5 days per week)',
    ActivityLevel.active: 'Active (6–7 days per week)',
    ActivityLevel.veryActive: 'Very active (hard training or physical job)',
  };

  bool _loaded = false;
  Profile? _saved; // what is stored right now

  // profile form
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _bodyFat = TextEditingController();
  DateTime? _birth;
  Sex _sex = Sex.male;
  ActivityLevel _activity = ActivityLevel.moderate;
  Goal _goal = Goal.maintain;

  // targets form
  final _calories = TextEditingController();
  final _water = TextEditingController();
  final _steps = TextEditingController();
  ({int? calories, int? waterMl, int? steps}) _targets = (calories: null, waterMl: null, steps: null);

  // meals form
  final _meals = [for (var i = 1; i <= 8; i++) TextEditingController()];
  int _mealCount = 4;
  int _savedMealCount = 4;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_height, _weight, _bodyFat, _calories, _water, _steps, ..._meals]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _fmt(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toString();

  Future<void> _load() async {
    final profiles = ref.read(profileRepositoryProvider);
    final p = await profiles.getProfile();
    final t = await profiles.currentTargets(DateTime.now());
    final slots =
        await ref.read(foodDiaryRepositoryProvider).watchMealSlots().first;
    if (!mounted) return;
    setState(() {
      _applyProfile(p);
      _targets = t;
      _calories.text = t.calories?.toString() ?? '';
      _water.text = t.waterMl?.toString() ?? '';
      _steps.text = t.steps?.toString() ?? '';
      const fallback = ['Breakfast', 'Lunch', 'Dinner', 'Snack'];
      for (var i = 0; i < 8; i++) {
        final named = slots.where((s) => s.slotNo == i + 1).map((s) => s.name).firstOrNull;
        _meals[i].text = named ?? (i < fallback.length ? fallback[i] : 'Meal ${i + 1}');
      }
      _mealCount = slots.isEmpty ? MealSlotInfo.defaults.length : slots.length;
      _savedMealCount = _mealCount;
      _loaded = true;
    });
  }

  void _applyProfile(Profile? p) {
    _saved = p;
    if (p == null) return;
    _height.text = _fmt(p.heightCm);
    _weight.text = _fmt(p.weightKg);
    _bodyFat.text = p.bodyFatPct == null ? '' : _fmt(p.bodyFatPct!);
    _birth = DateTime.tryParse(p.birthDate);
    _sex = Sex.values.firstWhere((s) => s.name == p.sex, orElse: () => Sex.male);
    _activity = ActivityLevel.values
        .firstWhere((a) => a.dbValue == p.activityLevel, orElse: () => ActivityLevel.moderate);
    _goal = Goal.values.firstWhere((g) => g.name == p.goal, orElse: () => Goal.maintain);
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  // ------------------------------------------------------------ profile

  EnergyProfile? _energyFromForm() {
    final h = double.tryParse(_height.text);
    final w = double.tryParse(_weight.text);
    final birth = _birth;
    if (h == null || w == null || h <= 0 || w <= 0 || birth == null) return null;
    if (ageInYears(birth) <= 0) return null;
    double? bf;
    if (_bodyFat.text.isNotEmpty) {
      bf = double.tryParse(_bodyFat.text);
      if (bf == null || bf <= 0 || bf >= 100) return null;
    }
    return computeEnergyProfile(
      heightCm: h,
      weightKg: w,
      birthDate: birth,
      sex: _sex,
      activity: _activity,
      bodyFatPct: bf,
    );
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
    );
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _saveProfile(EnergyProfile energy) async {
    final w = double.parse(_weight.text);
    final bf = _bodyFat.text.isEmpty ? null : double.parse(_bodyFat.text);
    final profiles = ref.read(profileRepositoryProvider);
    await profiles.saveProfile(
      heightCm: double.parse(_height.text),
      weightKg: w,
      birthDate: _birth!,
      sex: _sex,
      activity: _activity,
      goal: _goal,
      bodyFatPct: bf,
      energy: energy,
    );
    if (_saved?.weightKg != w) await ref.read(weightRepositoryProvider).log(w);
    final fresh = await profiles.getProfile();
    if (!mounted) return;
    setState(() => _saved = fresh);
    _snack('Profile saved');
  }

  // ------------------------------------------------------------ targets

  /// TDEE, BMR, sex and weight of the saved profile (null before onboarding).
  ({double tdee, double bmr, Sex sex, double weightKg})? get _basis {
    final p = _saved;
    if (p == null) return null;
    final sex = Sex.values.firstWhere((s) => s.name == p.sex, orElse: () => Sex.male);
    var bmr = p.bmrKcal?.toDouble();
    var tdee = p.tdeeKcal?.toDouble();
    if (bmr == null || tdee == null) {
      final birth = DateTime.tryParse(p.birthDate);
      if (birth == null) return null;
      final e = computeEnergyProfile(
        heightCm: p.heightCm,
        weightKg: p.weightKg,
        birthDate: birth,
        sex: sex,
        activity: ActivityLevel.values
            .firstWhere((a) => a.dbValue == p.activityLevel, orElse: () => ActivityLevel.moderate),
        bodyFatPct: p.bodyFatPct,
      );
      bmr = e.bmrKcal.toDouble();
      tdee = e.tdeeKcal.toDouble();
    }
    return (tdee: tdee, bmr: bmr, sex: sex, weightKg: p.weightKg);
  }

  CalorieAssessment? _assessment() {
    final b = _basis;
    final kcal = double.tryParse(_calories.text.trim());
    if (b == null || kcal == null || kcal <= 0) return null;
    return assessCalories(
        dailyKcal: [kcal], tdee: b.tdee, bmr: b.bmr, sex: b.sex, weightKg: b.weightKg);
  }

  Future<void> _saveTargets() async {
    final kcal = int.tryParse(_calories.text.trim());
    final water = int.tryParse(_water.text.trim());
    final steps = int.tryParse(_steps.text.trim());
    final check = _assessment();

    if (check != null && check.needsConfirmation) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Continue with this target?'),
          content: const Text(
              'This target is outside the usual guardrails. You can continue, '
              'but a gentler target is easier to sustain.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false), child: const Text('Change target')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Continue anyway'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    final newKcal = kcal != null && kcal > 0 && kcal != _targets.calories ? kcal : null;
    final newWater = water != null && water > 0 && water != _targets.waterMl ? water : null;
    final newSteps = steps != null && steps > 0 && steps != _targets.steps ? steps : null;
    if (newKcal == null && newWater == null && newSteps == null) {
      _snack('No changes to save');
      return;
    }
    await ref
        .read(profileRepositoryProvider)
        .saveTargets(calories: newKcal, waterMl: newWater, steps: newSteps);
    if (!mounted) return;
    setState(() => _targets = (
          calories: newKcal ?? _targets.calories,
          waterMl: newWater ?? _targets.waterMl,
          steps: newSteps ?? _targets.steps,
        ));
    _snack('Targets saved');
  }

  // ------------------------------------------------------------ meals

  Future<void> _saveMeals() async {
    await ref.read(foodDiaryRepositoryProvider).saveMealSlots(
        [for (var i = 0; i < _mealCount; i++) _meals[i].text]);
    if (!mounted) return;
    setState(() => _savedMealCount = _mealCount);
    _snack('Meals saved');
  }

  // ------------------------------------------------------------ UI

  Widget _num(String label, TextEditingController c, {bool decimal = true}) => TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.]' : r'[0-9]')),
        ],
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  _profileCard(text, muted),
                  const SizedBox(height: 16),
                  _targetsCard(text, muted),
                  const SizedBox(height: 16),
                  _mealsCard(text, muted),
                ],
              ),
      ),
    );
  }

  Widget _profileCard(TextTheme text, TextStyle? muted) {
    final energy = _energyFromForm();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Profile', style: text.titleMedium),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _num('Height (cm)', _height)),
          const SizedBox(width: 12),
          Expanded(child: _num('Weight (kg)', _weight)),
        ]),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _pickBirth,
          child: Text(_birth == null
              ? 'Birth date'
              : 'Birth date: ${_birth!.toIso8601String().substring(0, 10)}'),
        ),
        const SizedBox(height: 12),
        SegmentedButton<Sex>(
          segments: const [
            ButtonSegment(value: Sex.male, label: Text('Male')),
            ButtonSegment(value: Sex.female, label: Text('Female')),
          ],
          selected: {_sex},
          onSelectionChanged: (s) => setState(() => _sex = s.first),
        ),
        const SizedBox(height: 12),
        DropdownMenu<ActivityLevel>(
          expandedInsets: EdgeInsets.zero,
          label: const Text('Training days per week'),
          initialSelection: _activity,
          dropdownMenuEntries: [
            for (final e in _activityLabels.entries) DropdownMenuEntry(value: e.key, label: e.value),
          ],
          onSelected: (v) => setState(() => _activity = v ?? _activity),
        ),
        const SizedBox(height: 12),
        SegmentedButton<Goal>(
          segments: const [
            ButtonSegment(value: Goal.cut, label: Text('Cut')),
            ButtonSegment(value: Goal.maintain, label: Text('Maintain')),
            ButtonSegment(value: Goal.bulk, label: Text('Bulk')),
          ],
          selected: {_goal},
          onSelectionChanged: (s) => setState(() => _goal = s.first),
        ),
        const SizedBox(height: 12),
        _num('Body fat % (optional)', _bodyFat),
        if (energy != null) ...[
          const SizedBox(height: 12),
          Text(
              'BMI ${energy.bmi.toStringAsFixed(1)} · BMR ${energy.bmrKcal} kcal · '
              'TDEE ${energy.tdeeKcal} kcal',
              style: muted),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: energy == null ? null : () => _saveProfile(energy),
          child: const Text('Save profile'),
        ),
      ]),
    );
  }

  Widget _targetsCard(TextTheme text, TextStyle? muted) {
    final b = _basis;
    final recommended =
        b == null ? null : calorieTarget(tdee: b.tdee, goal: _saved == null
            ? Goal.maintain
            : Goal.values.firstWhere((g) => g.name == _saved!.goal, orElse: () => Goal.maintain));
    final check = _assessment();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Daily targets', style: text.titleMedium),
        const SizedBox(height: 4),
        Text('Calories are checked against your weekly average, not day by day.', style: muted),
        const SizedBox(height: 12),
        if (recommended != null)
          Row(children: [
            Expanded(child: Text('Recommended for your goal: $recommended kcal', style: muted)),
            TextButton(
              onPressed: () => setState(() => _calories.text = '$recommended'),
              child: const Text('Use'),
            ),
          ]),
        _num('Calories (kcal)', _calories, decimal: false),
        if (check != null)
          for (final w in check.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(guardrailMessage(w),
                  style: text.bodySmall?.copyWith(
                      color: w.severity == GuardrailSeverity.warning
                          ? AppColors.warning
                          : AppColors.muted)),
            ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _num('Water (ml)', _water, decimal: false)),
          const SizedBox(width: 12),
          Expanded(child: _num('Steps', _steps, decimal: false)),
        ]),
        const SizedBox(height: 12),
        FilledButton(onPressed: _saveTargets, child: const Text('Save targets')),
      ]),
    );
  }

  Widget _mealsCard(TextTheme text, TextStyle? muted) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Meals', style: text.titleMedium),
          const SizedBox(height: 4),
          Text('Choose 1 to 8 meals per day and name them.', style: muted),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Meals per day: $_mealCount')),
            IconButton(
              tooltip: 'Fewer meals',
              onPressed: _mealCount > 1 ? () => setState(() => _mealCount--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            IconButton(
              tooltip: 'More meals',
              onPressed: _mealCount < 8 ? () => setState(() => _mealCount++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ]),
          for (var i = 0; i < _mealCount; i++) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _meals[i],
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Meal ${i + 1}'),
            ),
          ],
          if (_mealCount < _savedMealCount) ...[
            const SizedBox(height: 8),
            Text('Food already logged in the removed meals moves into meal $_mealCount.',
                style: text.bodySmall?.copyWith(color: AppColors.warning)),
          ],
          const SizedBox(height: 12),
          FilledButton(onPressed: _saveMeals, child: const Text('Save meals')),
        ]),
      );
}
