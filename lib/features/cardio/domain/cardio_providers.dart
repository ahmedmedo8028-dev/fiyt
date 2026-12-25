import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import 'cardio_models.dart';

final cardioRecentProvider = StreamProvider.autoDispose<List<CardioEntry>>(
    (ref) => ref.watch(cardioRepositoryProvider).watchRecent());

final hiitProtocolsProvider = StreamProvider.autoDispose<List<SavedProtocol>>(
    (ref) => ref.watch(cardioRepositoryProvider).watchProtocols());
