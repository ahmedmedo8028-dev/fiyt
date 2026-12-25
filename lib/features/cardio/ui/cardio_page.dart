import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/date_format.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/cardio_repository.dart';
import '../domain/cardio_models.dart';
import '../domain/cardio_providers.dart';

class CardioPage extends ConsumerWidget {
  const CardioPage({super.key});

  Future<void> _log(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _LogCardioSheet(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final recent = ref.watch(cardioRecentProvider);
    return Scaffold(
      body: SafeArea(
        child: recent.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load cardio: $e')),
          data: (entries) {
            final week = CardioRepository.weekOf(entries);
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text('Cardio', style: text.headlineSmall),
              const SizedBox(height: 16),
              AppCard(
                child: Row(children: [
                  _stat(text, '${week.sessions}', 'sessions'),
                  _stat(text, '${week.minutes}', 'minutes'),
                  _stat(text, '${week.hiitSessions}', 'HIIT'),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 14),
                child: Text('Last 7 days', style: muted),
              ),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _log(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Log cardio'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/cardio/hiit'),
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('HIIT timer'),
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              Text('History', style: text.titleSmall),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                Text('Nothing logged in the last 30 days.', style: muted),
              for (final e in entries) ...[
                AppCard(
                  child: Row(children: [
                    Icon(e.isHiit ? Icons.bolt : Icons.directions_run,
                        color: AppColors.accentText),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.activity, style: text.titleSmall),
                        Text(e.summary, style: muted),
                        Text(dayLabel(DateTime.parse(e.day)), style: muted),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => ref.read(cardioRepositoryProvider).deleteLog(e.id),
                    ),
                  ]),
                ),
                const SizedBox(height: 8),
              ],
            ]);
          },
        ),
      ),
    );
  }

  Widget _stat(TextTheme text, String value, String label) => Expanded(
        child: Column(children: [
          Text(value, style: text.headlineSmall),
          Text(label, style: text.bodySmall?.copyWith(color: AppColors.muted)),
        ]),
      );
}

class _LogCardioSheet extends ConsumerStatefulWidget {
  const _LogCardioSheet();

  @override
  ConsumerState<_LogCardioSheet> createState() => _LogCardioSheetState();
}

class _LogCardioSheetState extends ConsumerState<_LogCardioSheet> {
  final _minutes = TextEditingController();
  final _km = TextEditingController();
  String _activity = cardioActivities.first;
  String? _intensity;

  @override
  void dispose() {
    _minutes.dispose();
    _km.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final minutes = int.tryParse(_minutes.text.trim());
    if (minutes == null || minutes < 1) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter how many minutes you trained.')));
      return;
    }
    await ref.read(cardioRepositoryProvider).logCardio(
          activity: _activity,
          minutes: minutes,
          distanceKm: double.tryParse(_km.text.trim()),
          intensity: _intensity,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Log cardio', style: text.titleLarge),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final a in cardioActivities)
            ChoiceChip(
              label: Text(a),
              selected: _activity == a,
              onSelected: (_) => setState(() => _activity = a),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Minutes'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _km,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: const InputDecoration(labelText: 'Distance km (optional)'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final i in cardioIntensities)
            ChoiceChip(
              label: Text(i),
              selected: _intensity == i,
              onSelected: (on) => setState(() => _intensity = on ? i : null),
            ),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ]),
    );
  }
}
